package syncer

import (
	"comms/protocol"
	"comms/storage/sqlcgen"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"time"
)

type userActivePayload struct {
	UserID   int64 `json:"user_id"`
	IsActive bool  `json:"is_active"`
}

type deviceResetPayload struct {
	UserID int64 `json:"user_id"`
}

type requestCreatedPayload struct {
	RequestID      int64  `json:"request_id"`
	StudentUserID  int64  `json:"student_user_id"`
	StudentName    string `json:"student_name"`
	StudyGroupID   int64  `json:"study_group_id"`
	AcademicYearID int64  `json:"academic_year_id"`
	Kind           string `json:"kind"`
	StartDate      string `json:"start_date"`
	EndDate        string `json:"end_date"`
	Reason         string `json:"reason"`
}

type requestClosedPayload struct {
	RequestID      int64  `json:"request_id"`
	Outcome        string `json:"outcome"`
	ClosedByUserID *int64 `json:"closed_by_user_id"`
	ClosedByName   string `json:"closed_by_name"`
	Reason         string `json:"reason"`
	Written        int    `json:"written"`
	Kept           int    `json:"kept"`
}

type attendanceCorrectedPayload struct {
	StudentUserID   int64  `json:"student_user_id"`
	ScheduleID      int64  `json:"schedule_id"`
	Date            string `json:"date"`
	FromStatus      string `json:"from_status"`
	ToStatus        string `json:"to_status"`
	Reason          string `json:"reason"`
	CorrectedByID   int64  `json:"corrected_by_user_id"`
	CorrectedByName string `json:"corrected_by_name"`
}

type academicYearActivatedPayload struct {
	AcademicYearID int64 `json:"academic_year_id"`
}

// HandleEvent processes a single internal TCP event pushed by Ruby apps/backend.
func (s *Syncer) HandleEvent(ctx context.Context, event string, payload json.RawMessage) error {
	switch event {
	case "directory.changed":
		return s.PullSnapshot(ctx)

	case "academic_year.activated":
		if err := s.PullSnapshot(ctx); err != nil {
			return err
		}
		var p academicYearActivatedPayload
		_ = json.Unmarshal(payload, &p)
		return s.archiveNonActiveYearThreads(ctx, p.AcademicYearID)

	case "user.active_changed":
		var p userActivePayload
		if err := json.Unmarshal(payload, &p); err != nil || p.UserID <= 0 {
			return fmt.Errorf("invalid user.active_changed payload")
		}
		now := time.Now().UTC().Format(time.RFC3339)
		if err := s.db.WriteQ.SetUserActive(ctx, sqlcgen.SetUserActiveParams{
			IsActive: boolToInt(p.IsActive),
			SyncedAt: now,
			UserID:   p.UserID,
		}); err != nil {
			return err
		}
		if !p.IsActive && s.hub != nil {
			s.hub.DisconnectUser(p.UserID)
		}
		return nil

	case "device.reset":
		var p deviceResetPayload
		if err := json.Unmarshal(payload, &p); err != nil || p.UserID <= 0 {
			return fmt.Errorf("invalid device.reset payload")
		}
		if s.hub != nil {
			s.hub.DisconnectUser(p.UserID)
		}
		return nil

	case "request.created":
		var p requestCreatedPayload
		if err := json.Unmarshal(payload, &p); err != nil || p.RequestID <= 0 {
			return fmt.Errorf("invalid request.created payload")
		}
		return s.handleRequestCreated(ctx, p)

	case "request.closed":
		var p requestClosedPayload
		if err := json.Unmarshal(payload, &p); err != nil || p.RequestID <= 0 {
			return fmt.Errorf("invalid request.closed payload")
		}
		return s.handleRequestClosed(ctx, p)

	case "attendance.corrected":
		var p attendanceCorrectedPayload
		if err := json.Unmarshal(payload, &p); err != nil || p.StudentUserID <= 0 || p.ScheduleID <= 0 {
			return fmt.Errorf("invalid attendance.corrected payload")
		}
		return s.handleAttendanceCorrected(ctx, p)

	default:
		return nil
	}
}

func (s *Syncer) archiveNonActiveYearThreads(ctx context.Context, activeYearID int64) error {
	now := time.Now().UTC().Format(time.RFC3339)
	if activeYearID <= 0 {
		if ay, err := s.db.ReadQ.GetActiveAcademicYear(ctx); err == nil {
			activeYearID = ay.ID
		}
	}
	var years []int64
	rows, err := s.db.Read.QueryContext(ctx, `SELECT id FROM dir_academic_years WHERE id != ?`, activeYearID)
	if err != nil {
		return err
	}
	defer func() { _ = rows.Close() }()
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			return err
		}
		years = append(years, id)
	}
	if err := rows.Err(); err != nil {
		return err
	}

	for _, yrID := range years {
		openThreads, err := s.db.ReadQ.ListOpenThreadsByYear(ctx, yrID)
		if err != nil {
			return err
		}
		if err := s.db.WriteQ.ArchiveOpenThreadsForYear(ctx, sqlcgen.ArchiveOpenThreadsForYearParams{
			LockedAt:       &now,
			AcademicYearID: yrID,
		}); err != nil {
			return err
		}
		for _, th := range openThreads {
			s.pushThreadState(th.ID, "archived", th.StudentUserID)
		}
	}
	return nil
}

func (s *Syncer) handleRequestCreated(ctx context.Context, p requestCreatedPayload) error {
	now := time.Now().UTC().Format(time.RFC3339)
	reqID := p.RequestID

	var th sqlcgen.Thread
	var reviewerUserIDs []int64

	err := s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		existing, err := q.GetThreadByLeaveRequestID(ctx, &reqID)
		if err == nil {
			th = existing
		} else if !errors.Is(err, sql.ErrNoRows) {
			return err
		} else {
			yearID := p.AcademicYearID
			if yearID <= 0 {
				if ay, ayErr := q.GetActiveAcademicYear(ctx); ayErr == nil {
					yearID = ay.ID
				}
			}
			th, err = q.CreateLeaveRequestThread(ctx, sqlcgen.CreateLeaveRequestThreadParams{
				AcademicYearID: yearID,
				StudentUserID:  p.StudentUserID,
				StudyGroupID:   p.StudyGroupID,
				RefRequestID:   &reqID,
				CreatedAt:      now,
			})
			if err != nil {
				return err
			}
			summary := fmt.Sprintf("Pengajuan %s (%s s.d. %s): %s", p.Kind, p.StartDate, p.EndDate, p.Reason)
			if _, err := q.InsertThreadMessage(ctx, sqlcgen.InsertThreadMessageParams{
				ThreadID:      th.ID,
				SenderUserID:  p.StudentUserID,
				IsSystemEvent: 1,
				Body:          summary,
				CreatedAt:     now,
			}); err != nil {
				return err
			}
		}

		// Collect subject teachers + homeroom teacher for Tier-1 alerts
		teacherIDs, err := q.ListTeacherUserIDsByGroup(ctx, p.StudyGroupID)
		if err != nil {
			return err
		}
		seen := make(map[int64]bool, len(teacherIDs)+1)
		for _, uid := range teacherIDs {
			if !seen[uid] {
				seen[uid] = true
				reviewerUserIDs = append(reviewerUserIDs, uid)
			}
		}
		if grp, err := q.GetStudyGroupByID(ctx, p.StudyGroupID); err == nil && grp.HomeroomTeacherID != nil {
			var hrUID int64
			if err := s.db.Read.QueryRowContext(ctx, `SELECT user_id FROM dir_users WHERE teacher_id = ? AND is_active = 1 LIMIT 1`, *grp.HomeroomTeacherID).Scan(&hrUID); err == nil && !seen[hrUID] {
				seen[hrUID] = true
				reviewerUserIDs = append(reviewerUserIDs, hrUID)
			}
		}

		label := "Pengajuan izin baru"
		if p.Kind == "sick" {
			label = "Pengajuan sakit baru"
		}
		for _, uid := range reviewerUserIDs {
			n, err := q.InsertNotification(ctx, sqlcgen.InsertNotificationParams{
				UserID:      uid,
				Tier:        1,
				Kind:        "leave_request_created",
				RefType:     "thread",
				RefID:       th.ID,
				Title:       label,
				SafePreview: "Ada pengajuan izin/sakit baru yang perlu ditinjau",
				CreatedAt:   now,
			})
			if err != nil {
				return err
			}
			s.pushNotification(n)
		}
		return nil
	})
	return err
}

func (s *Syncer) handleRequestClosed(ctx context.Context, p requestClosedPayload) error {
	now := time.Now().UTC().Format(time.RFC3339)
	reqID := p.RequestID

	var th sqlcgen.Thread
	var notif *sqlcgen.Notification

	err := s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		found, err := q.GetThreadByLeaveRequestID(ctx, &reqID)
		if errors.Is(err, sql.ErrNoRows) {
			return nil
		}
		if err != nil {
			return err
		}
		th = found

		senderID := th.StudentUserID
		if p.ClosedByUserID != nil && *p.ClosedByUserID > 0 {
			senderID = *p.ClosedByUserID
		}

		var body, preview string
		switch p.Outcome {
		case "accepted":
			body = fmt.Sprintf("Pengajuan disetujui oleh %s (%d pelajaran diperbarui, %d dipertahankan).", p.ClosedByName, p.Written, p.Kept)
			preview = "Ada pembaruan: pengajuan izinmu disetujui"
		case "rejected":
			body = fmt.Sprintf("Pengajuan ditolak oleh %s. Alasan: %s", p.ClosedByName, p.Reason)
			preview = "Ada pembaruan pada pengajuan izinmu"
		default:
			body = "Pengajuan dibatalkan oleh siswa."
			preview = ""
		}

		if _, err := q.InsertThreadMessage(ctx, sqlcgen.InsertThreadMessageParams{
			ThreadID:      th.ID,
			SenderUserID:  senderID,
			IsSystemEvent: 1,
			Body:          body,
			CreatedAt:     now,
		}); err != nil {
			return err
		}

		if err := q.LockThread(ctx, sqlcgen.LockThreadParams{
			Status:         p.Outcome,
			ClosedByUserID: p.ClosedByUserID,
			LockedAt:       &now,
			ID:             th.ID,
		}); err != nil {
			return err
		}

		if err := q.MarkNotificationsReadByRef(ctx, sqlcgen.MarkNotificationsReadByRefParams{
			ReadAt:  &now,
			RefType: "thread",
			RefID:   th.ID,
		}); err != nil {
			return err
		}

		if p.Outcome == "accepted" || p.Outcome == "rejected" {
			n, err := q.InsertNotification(ctx, sqlcgen.InsertNotificationParams{
				UserID:      th.StudentUserID,
				Tier:        1,
				Kind:        "leave_request_closed",
				RefType:     "thread",
				RefID:       th.ID,
				Title:       "Status pengajuan diperbarui",
				SafePreview: preview,
				CreatedAt:   now,
			})
			if err != nil {
				return err
			}
			notif = &n
		}
		return nil
	})
	if err != nil {
		return err
	}

	if th.ID > 0 {
		s.pushThreadState(th.ID, p.Outcome, th.StudentUserID)
	}
	if notif != nil {
		s.pushNotification(*notif)
	}
	return nil
}

func (s *Syncer) handleAttendanceCorrected(ctx context.Context, p attendanceCorrectedPayload) error {
	now := time.Now().UTC().Format(time.RFC3339)
	schedID := p.ScheduleID
	lessonDate := p.Date

	var th sqlcgen.Thread
	var notif *sqlcgen.Notification

	err := s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		found, err := q.GetLessonInquiryBySlot(ctx, sqlcgen.GetLessonInquiryBySlotParams{
			StudentUserID: p.StudentUserID,
			RefScheduleID: &schedID,
			LessonDate:    &lessonDate,
		})
		if errors.Is(err, sql.ErrNoRows) {
			return nil
		}
		if err != nil {
			return err
		}
		if found.Status != "open" && found.Status != "needs_clarification" {
			return nil
		}
		th = found

		fromLabel := p.FromStatus
		if fromLabel == "" {
			fromLabel = "belum absen"
		}
		body := fmt.Sprintf("Status kehadiran diubah oleh %s: %s -> %s (%s). Diskusi ditutup.", p.CorrectedByName, fromLabel, p.ToStatus, p.Reason)
		if _, err := q.InsertThreadMessage(ctx, sqlcgen.InsertThreadMessageParams{
			ThreadID:      th.ID,
			SenderUserID:  p.CorrectedByID,
			IsSystemEvent: 1,
			Body:          body,
			CreatedAt:     now,
		}); err != nil {
			return err
		}

		closedBy := p.CorrectedByID
		if err := q.LockThread(ctx, sqlcgen.LockThreadParams{
			Status:         "resolved_changed",
			ClosedByUserID: &closedBy,
			LockedAt:       &now,
			ID:             th.ID,
		}); err != nil {
			return err
		}

		if err := q.MarkNotificationsReadByRef(ctx, sqlcgen.MarkNotificationsReadByRefParams{
			ReadAt:  &now,
			RefType: "thread",
			RefID:   th.ID,
		}); err != nil {
			return err
		}

		n, err := q.InsertNotification(ctx, sqlcgen.InsertNotificationParams{
			UserID:      th.StudentUserID,
			Tier:        1,
			Kind:        "lesson_inquiry_resolved",
			RefType:     "thread",
			RefID:       th.ID,
			Title:       "Sanggah kehadiran diselesaikan",
			SafePreview: fmt.Sprintf("Status kehadiranmu pada %s telah diperbarui", p.Date),
			CreatedAt:   now,
		})
		if err != nil {
			return err
		}
		notif = &n
		return nil
	})
	if err != nil {
		return err
	}

	if th.ID > 0 {
		s.pushThreadState(th.ID, "resolved_changed", th.StudentUserID)
	}
	if notif != nil {
		s.pushNotification(*notif)
	}
	return nil
}

func (s *Syncer) pushThreadState(threadID int64, status string, userID int64) {
	if s.hub == nil || userID <= 0 {
		return
	}
	f, err := protocol.NewJSONFrame(protocol.OpThreadStateEvent, protocol.FlagNone, 0, map[string]any{
		"thread_id": threadID,
		"status":    status,
		"locked":    true,
	})
	if err == nil {
		s.hub.SendToUser(userID, f)
	}
}

func (s *Syncer) pushNotification(n sqlcgen.Notification) {
	if s.hub == nil {
		return
	}
	f, err := protocol.NewJSONFrame(protocol.OpNotifPush, protocol.FlagNone, 0, map[string]any{
		"notif_id":     n.ID,
		"tier":         n.Tier,
		"kind":         n.Kind,
		"ref_type":     n.RefType,
		"ref_id":       n.RefID,
		"title":        n.Title,
		"safe_preview": n.SafePreview,
		"created_at":   n.CreatedAt,
	})
	if err == nil {
		s.hub.SendToUser(n.UserID, f)
	}
}
