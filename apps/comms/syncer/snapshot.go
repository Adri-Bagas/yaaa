package syncer

import (
	"comms/config"
	"comms/hub"
	"comms/storage"
	"comms/storage/sqlcgen"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"net/http"
	"sync"
	"time"
)

// Snapshot mirrors the JSON payload returned by Ruby GET /api/internal/comms/snapshot.
type Snapshot struct {
	AcademicYears []AcademicYearDTO `json:"academic_years"`
	Users         []UserDTO         `json:"users"`
	StudyGroups   []StudyGroupDTO   `json:"study_groups"`
	Enrollments   []EnrollmentDTO   `json:"enrollments"`
	Schedules     []ScheduleDTO     `json:"schedules"`
	OpenRequests  []OpenRequestDTO  `json:"open_requests"`
}

type AcademicYearDTO struct {
	ID        int64  `json:"id"`
	YearLabel string `json:"year_label"`
	IsActive  bool   `json:"is_active"`
}

type UserDTO struct {
	UserID    int64    `json:"user_id"`
	Name      string   `json:"name"`
	Roles     []string `json:"roles"`
	StudentID *int64   `json:"student_id"`
	TeacherID *int64   `json:"teacher_id"`
	IsActive  bool     `json:"is_active"`
}

type StudyGroupDTO struct {
	ID                int64  `json:"id"`
	AcademicYearID    int64  `json:"academic_year_id"`
	Name              string `json:"name"`
	GradeLevel        int64  `json:"grade_level"`
	HomeroomTeacherID *int64 `json:"homeroom_teacher_id"`
	IsDeleted         bool   `json:"is_deleted"`
}

type EnrollmentDTO struct {
	ID             int64  `json:"id"`
	StudentID      int64  `json:"student_id"`
	StudyGroupID   int64  `json:"study_group_id"`
	AcademicYearID int64  `json:"academic_year_id"`
	Status         string `json:"status"`
}

type ScheduleDTO struct {
	ID           int64  `json:"id"`
	StudyGroupID int64  `json:"study_group_id"`
	SubjectID    int64  `json:"subject_id"`
	SubjectName  string `json:"subject_name"`
	TeacherID    int64  `json:"teacher_id"`
	DayOfWeek    int64  `json:"day_of_week"`
	StartTime    string `json:"start_time"`
	EndTime      string `json:"end_time"`
	IsDeleted    bool   `json:"is_deleted"`
}

type OpenRequestDTO struct {
	RequestID      int64  `json:"request_id"`
	StudentUserID  int64  `json:"student_user_id"`
	StudyGroupID   int64  `json:"study_group_id"`
	AcademicYearID int64  `json:"academic_year_id"`
	Kind           string `json:"kind"`
	StartDate      string `json:"start_date"`
	EndDate        string `json:"end_date"`
	Reason         string `json:"reason"`
	CreatedAt      string `json:"created_at"`
}

// Syncer synchronizes directory projections and domain lifecycle events from Ruby into SQLite + Hub.
type Syncer struct {
	cfg        config.Config
	db         *storage.DB
	hub        *hub.Hub
	httpClient *http.Client
	pullMu     sync.Mutex
}

// New creates a Syncer wired to config, SQLite DB, and Hub.
func New(cfg config.Config, db *storage.DB, h *hub.Hub) *Syncer {
	return &Syncer{
		cfg: cfg,
		db:  db,
		hub: h,
		httpClient: &http.Client{
			Timeout: 5 * time.Second,
		},
	}
}

// PullSnapshot fetches the latest directory snapshot from Ruby and applies it atomically.
func (s *Syncer) PullSnapshot(ctx context.Context) error {
	s.pullMu.Lock()
	defer s.pullMu.Unlock()

	if s.cfg.RubyInternalURL == "" {
		return nil
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, s.cfg.RubyInternalURL, nil)
	if err != nil {
		return fmt.Errorf("syncer: build request: %w", err)
	}
	req.Header.Set("X-Internal-Secret", s.cfg.InternalSyncSecret)

	resp, err := s.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("syncer: fetch snapshot: %w", err)
	}
	defer func() { _ = resp.Body.Close() }()

	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("syncer: snapshot HTTP %d", resp.StatusCode)
	}

	var snap Snapshot
	if err := json.NewDecoder(resp.Body).Decode(&snap); err != nil {
		return fmt.Errorf("syncer: decode snapshot: %w", err)
	}

	return s.ApplySnapshot(ctx, snap)
}

// StartPeriodicPull performs an initial non-fatal pull and refreshes periodically until ctx is cancelled.
func (s *Syncer) StartPeriodicPull(ctx context.Context, interval time.Duration) {
	go func() {
		if err := s.PullSnapshot(ctx); err != nil {
			log.Printf("[syncer] initial snapshot pull skipped/failed (will retry): %v", err)
		} else {
			log.Println("[syncer] initial Ruby snapshot applied")
		}

		ticker := time.NewTicker(interval)
		defer ticker.Stop()

		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				if err := s.PullSnapshot(ctx); err != nil && ctx.Err() == nil {
					log.Printf("[syncer] periodic snapshot pull failed: %v", err)
				}
			}
		}
	}()
}

// ApplySnapshot upserts all directory projections, reconciles channels, and ensures open leave-request threads.
func (s *Syncer) ApplySnapshot(ctx context.Context, snap Snapshot) error {
	now := time.Now().UTC().Format(time.RFC3339)

	return s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		var activeYearID int64
		for _, ay := range snap.AcademicYears {
			if err := q.UpsertAcademicYear(ctx, sqlcgen.UpsertAcademicYearParams{
				ID:        ay.ID,
				YearLabel: ay.YearLabel,
				IsActive:  boolToInt(ay.IsActive),
				SyncedAt:  now,
			}); err != nil {
				return err
			}
			if ay.IsActive {
				activeYearID = ay.ID
			}
		}
		if activeYearID > 0 {
			if err := q.DeactivateOtherAcademicYears(ctx, activeYearID); err != nil {
				return err
			}
		}

		for _, u := range snap.Users {
			rolesBytes, _ := json.Marshal(u.Roles)
			if err := q.UpsertUser(ctx, sqlcgen.UpsertUserParams{
				UserID:    u.UserID,
				Name:      u.Name,
				RolesJson: string(rolesBytes),
				StudentID: u.StudentID,
				TeacherID: u.TeacherID,
				IsActive:  boolToInt(u.IsActive),
				SyncedAt:  now,
			}); err != nil {
				return err
			}
		}

		for _, g := range snap.StudyGroups {
			if err := q.UpsertStudyGroup(ctx, sqlcgen.UpsertStudyGroupParams{
				ID:                g.ID,
				AcademicYearID:    g.AcademicYearID,
				Name:              g.Name,
				GradeLevel:        g.GradeLevel,
				HomeroomTeacherID: g.HomeroomTeacherID,
				IsDeleted:         boolToInt(g.IsDeleted),
				SyncedAt:          now,
			}); err != nil {
				return err
			}
		}

		for _, e := range snap.Enrollments {
			if err := q.UpsertEnrollment(ctx, sqlcgen.UpsertEnrollmentParams{
				ID:             e.ID,
				StudentID:      e.StudentID,
				StudyGroupID:   e.StudyGroupID,
				AcademicYearID: e.AcademicYearID,
				Status:         e.Status,
				SyncedAt:       now,
			}); err != nil {
				return err
			}
		}

		for _, sc := range snap.Schedules {
			if err := q.UpsertSchedule(ctx, sqlcgen.UpsertScheduleParams{
				ID:           sc.ID,
				StudyGroupID: sc.StudyGroupID,
				SubjectID:    sc.SubjectID,
				SubjectName:  sc.SubjectName,
				TeacherID:    sc.TeacherID,
				DayOfWeek:    sc.DayOfWeek,
				StartTime:    sc.StartTime,
				EndTime:      sc.EndTime,
				IsDeleted:    boolToInt(sc.IsDeleted),
				SyncedAt:     now,
			}); err != nil {
				return err
			}
		}

		if activeYearID > 0 {
			if err := ReconcileChannelsTx(ctx, q, activeYearID, now); err != nil {
				return err
			}
		}

		for _, req := range snap.OpenRequests {
			if req.StudyGroupID <= 0 || req.StudentUserID <= 0 {
				continue
			}
			reqID := req.RequestID
			_, err := q.GetThreadByLeaveRequestID(ctx, &reqID)
			if err == nil {
				continue
			}
			if !errors.Is(err, sql.ErrNoRows) {
				return err
			}
			createdAt := req.CreatedAt
			if createdAt == "" {
				createdAt = now
			}
			yearID := req.AcademicYearID
			if yearID <= 0 {
				yearID = activeYearID
			}
			th, err := q.CreateLeaveRequestThread(ctx, sqlcgen.CreateLeaveRequestThreadParams{
				AcademicYearID: yearID,
				StudentUserID:  req.StudentUserID,
				StudyGroupID:   req.StudyGroupID,
				RefRequestID:   &reqID,
				CreatedAt:      createdAt,
			})
			if err != nil {
				return err
			}
			summary := fmt.Sprintf("Pengajuan %s (%s s.d. %s): %s", req.Kind, req.StartDate, req.EndDate, req.Reason)
			if _, err := q.InsertThreadMessage(ctx, sqlcgen.InsertThreadMessageParams{
				ThreadID:      th.ID,
				SenderUserID:  req.StudentUserID,
				IsSystemEvent: 1,
				Body:          summary,
				CreatedAt:     createdAt,
			}); err != nil {
				return err
			}
		}

		return nil
	})
}

// ReconcileChannelsTx automatically creates/unarchives active-year channels and archives stale ones.
func ReconcileChannelsTx(ctx context.Context, q *sqlcgen.Queries, activeYearID int64, now string) error {
	if err := q.ArchiveChannelsExceptYear(ctx, activeYearID); err != nil {
		return err
	}

	// 1. School-wide announcement noticeboard
	if ch, err := q.GetSchoolChannelByYear(ctx, activeYearID); errors.Is(err, sql.ErrNoRows) {
		if _, err := q.CreateSchoolChannel(ctx, sqlcgen.CreateSchoolChannelParams{
			AcademicYearID: activeYearID,
			Title:          "Pengumuman Sekolah",
			CreatedAt:      now,
		}); err != nil {
			return err
		}
	} else if err != nil {
		return err
	} else if ch.IsArchived != 0 {
		if err := q.SetChannelArchived(ctx, sqlcgen.SetChannelArchivedParams{IsArchived: 0, ID: ch.ID}); err != nil {
			return err
		}
	}

	// 2. Homeroom channels per active StudyGroup
	groups, err := q.ListActiveStudyGroupsByYear(ctx, activeYearID)
	if err != nil {
		return err
	}
	activeGroupIDs := make(map[int64]bool, len(groups))
	for _, g := range groups {
		activeGroupIDs[g.ID] = true
		gid := g.ID
		ch, err := q.GetHomeroomChannel(ctx, sqlcgen.GetHomeroomChannelParams{
			AcademicYearID: activeYearID,
			StudyGroupID:   &gid,
		})
		if errors.Is(err, sql.ErrNoRows) {
			if _, err := q.CreateHomeroomChannel(ctx, sqlcgen.CreateHomeroomChannelParams{
				AcademicYearID: activeYearID,
				StudyGroupID:   &gid,
				Title:          fmt.Sprintf("Kelas %s", g.Name),
				CreatedAt:      now,
			}); err != nil {
				return err
			}
		} else if err != nil {
			return err
		} else if ch.IsArchived != 0 {
			if err := q.SetChannelArchived(ctx, sqlcgen.SetChannelArchivedParams{IsArchived: 0, ID: ch.ID}); err != nil {
				return err
			}
		}
	}

	// 3. Subject channels per unique active (StudyGroup + Subject) pair
	pairs, err := q.ListActiveGroupSubjectPairsByYear(ctx, activeYearID)
	if err != nil {
		return err
	}
	type pairKey struct {
		groupID   int64
		subjectID int64
	}
	activePairs := make(map[pairKey]bool, len(pairs))
	for _, p := range pairs {
		activePairs[pairKey{groupID: p.StudyGroupID, subjectID: p.SubjectID}] = true
		gid := p.StudyGroupID
		sid := p.SubjectID
		ch, err := q.GetSubjectChannel(ctx, sqlcgen.GetSubjectChannelParams{
			AcademicYearID: activeYearID,
			StudyGroupID:   &gid,
			SubjectID:      &sid,
		})
		if errors.Is(err, sql.ErrNoRows) {
			if _, err := q.CreateSubjectChannel(ctx, sqlcgen.CreateSubjectChannelParams{
				AcademicYearID: activeYearID,
				StudyGroupID:   &gid,
				SubjectID:      &sid,
				Title:          fmt.Sprintf("%s · %s", p.StudyGroupName, p.SubjectName),
				CreatedAt:      now,
			}); err != nil {
				return err
			}
		} else if err != nil {
			return err
		} else if ch.IsArchived != 0 {
			if err := q.SetChannelArchived(ctx, sqlcgen.SetChannelArchivedParams{IsArchived: 0, ID: ch.ID}); err != nil {
				return err
			}
		}
	}

	// 4. Archive any active-year homeroom or subject channel whose group/schedule was deleted
	existing, err := q.ListChannelsByYear(ctx, activeYearID)
	if err != nil {
		return err
	}
	for _, ch := range existing {
		if ch.IsArchived != 0 {
			continue
		}
		switch ch.Kind {
		case "homeroom":
			if ch.StudyGroupID == nil || !activeGroupIDs[*ch.StudyGroupID] {
				if err := q.SetChannelArchived(ctx, sqlcgen.SetChannelArchivedParams{IsArchived: 1, ID: ch.ID}); err != nil {
					return err
				}
			}
		case "subject":
			if ch.StudyGroupID == nil || ch.SubjectID == nil || !activePairs[pairKey{groupID: *ch.StudyGroupID, subjectID: *ch.SubjectID}] {
				if err := q.SetChannelArchived(ctx, sqlcgen.SetChannelArchivedParams{IsArchived: 1, ID: ch.ID}); err != nil {
					return err
				}
			}
		}
	}

	return nil
}

func boolToInt(b bool) int64 {
	if b {
		return 1
	}
	return 0
}
