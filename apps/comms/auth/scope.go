package auth

import (
	"comms/storage/sqlcgen"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"slices"
	"strings"
)

var (
	ErrUserNotFound = errors.New("auth: user not found in directory")
	ErrUserInactive = errors.New("auth: user account is inactive")
)

var roleOrder = []string{"admin", "teacher", "homeroom", "student", "staff"}

// Scope mirrors Ruby's Helpers::AccessScope using local SQLite dir_* projections.
type Scope struct {
	UserID               int64
	Name                 string
	IsActive             bool
	Roles                []string
	ActiveAcademicYearID int64
	StudentID            *int64
	StudentGroupID       *int64
	TeacherID            *int64
	HomeroomGroupIDs     []int64
	TaughtGroupIDs       []int64
}

// LoadScope resolves a user's roles, active student enrollment, homeroom groups, and taught groups.
func LoadScope(ctx context.Context, q sqlcgen.Querier, userID int64) (*Scope, error) {
	u, err := q.GetUserByID(ctx, userID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrUserNotFound
		}
		return nil, err
	}
	if u.IsActive == 0 {
		return nil, ErrUserInactive
	}

	var rawRoles []string
	if err := json.Unmarshal([]byte(u.RolesJson), &rawRoles); err != nil {
		rawRoles = nil
	}

	var activeYearID int64
	if yr, err := q.GetActiveAcademicYear(ctx); err == nil {
		activeYearID = yr.ID
	} else if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}

	sc := &Scope{
		UserID:               u.UserID,
		Name:                 u.Name,
		IsActive:             true,
		ActiveAcademicYearID: activeYearID,
		StudentID:            u.StudentID,
		TeacherID:            u.TeacherID,
	}

	if u.StudentID != nil && activeYearID > 0 {
		enr, err := q.GetActiveEnrollmentByStudent(ctx, sqlcgen.GetActiveEnrollmentByStudentParams{
			StudentID:      *u.StudentID,
			AcademicYearID: activeYearID,
		})
		if err == nil {
			gid := enr.StudyGroupID
			sc.StudentGroupID = &gid
		} else if !errors.Is(err, sql.ErrNoRows) {
			return nil, err
		}
	}

	if u.TeacherID != nil && activeYearID > 0 {
		hrIDs, err := q.ListHomeroomGroupIDsByTeacher(ctx, sqlcgen.ListHomeroomGroupIDsByTeacherParams{
			AcademicYearID:    activeYearID,
			HomeroomTeacherID: u.TeacherID,
		})
		if err != nil {
			return nil, err
		}
		sc.HomeroomGroupIDs = hrIDs

		taughtIDs, err := q.ListTaughtGroupIDsByTeacher(ctx, sqlcgen.ListTaughtGroupIDsByTeacherParams{
			TeacherID:      *u.TeacherID,
			AcademicYearID: activeYearID,
		})
		if err != nil {
			return nil, err
		}
		sc.TaughtGroupIDs = taughtIDs
	}

	sc.Roles = normalizeRoles(rawRoles, len(sc.HomeroomGroupIDs) > 0)
	return sc, nil
}

func normalizeRoles(raw []string, isHomeroom bool) []string {
	set := make(map[string]bool, len(raw)+1)
	for _, r := range raw {
		if norm := strings.ToLower(strings.TrimSpace(r)); norm != "" {
			set[norm] = true
		}
	}
	if isHomeroom {
		set["homeroom"] = true
	}
	out := make([]string, 0, len(roleOrder))
	for _, r := range roleOrder {
		if set[r] {
			out = append(out, r)
		}
	}
	return out
}

func (s *Scope) IsAdmin() bool        { return slices.Contains(s.Roles, "admin") }
func (s *Scope) IsStaff() bool        { return slices.Contains(s.Roles, "staff") }
func (s *Scope) IsAdminOrStaff() bool { return s.IsAdmin() || s.IsStaff() }
func (s *Scope) IsTeacher() bool      { return slices.Contains(s.Roles, "teacher") }
func (s *Scope) IsHomeroom() bool     { return len(s.HomeroomGroupIDs) > 0 }
func (s *Scope) IsStudent() bool      { return slices.Contains(s.Roles, "student") }

func (s *Scope) HomeroomOf(groupID int64) bool {
	return slices.Contains(s.HomeroomGroupIDs, groupID)
}

func (s *Scope) TeachesGroup(groupID int64) bool {
	return slices.Contains(s.TaughtGroupIDs, groupID)
}

// ReviewsGroup mirrors Helpers::AccessScope#reviews_group?.
func (s *Scope) ReviewsGroup(groupID int64) bool {
	return s.HomeroomOf(groupID) || s.TeachesGroup(groupID)
}

// VisibleGroupIDs returns unique taught + homeroom group IDs.
func (s *Scope) VisibleGroupIDs() []int64 {
	seen := make(map[int64]bool, len(s.TaughtGroupIDs)+len(s.HomeroomGroupIDs))
	out := make([]int64, 0, len(s.TaughtGroupIDs)+len(s.HomeroomGroupIDs))
	for _, id := range s.TaughtGroupIDs {
		if !seen[id] {
			seen[id] = true
			out = append(out, id)
		}
	}
	for _, id := range s.HomeroomGroupIDs {
		if !seen[id] {
			seen[id] = true
			out = append(out, id)
		}
	}
	return out
}

// ManagesSchedule mirrors Helpers::AccessScope#manages_schedule?.
func (s *Scope) ManagesSchedule(ctx context.Context, q sqlcgen.Querier, scheduleID int64) (bool, error) {
	if s.TeacherID == nil {
		return false, nil
	}
	sched, err := q.GetScheduleByID(ctx, scheduleID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return false, nil
		}
		return false, err
	}
	if sched.IsDeleted != 0 {
		return false, nil
	}
	return sched.TeacherID == *s.TeacherID || s.HomeroomOf(sched.StudyGroupID), nil
}

// CanReadChannel checks whether the user may view a channel.
func (s *Scope) CanReadChannel(ch sqlcgen.Channel) bool {
	if s.IsAdminOrStaff() {
		return true
	}
	switch ch.Kind {
	case "school_announcement":
		return true
	case "homeroom", "subject":
		if ch.StudyGroupID == nil {
			return false
		}
		gid := *ch.StudyGroupID
		if s.StudentGroupID != nil && *s.StudentGroupID == gid {
			return true
		}
		return s.ReviewsGroup(gid)
	default:
		return false
	}
}

// CanPostChannel checks whether the user may send messages in a channel (ignoring lock/mute).
func (s *Scope) CanPostChannel(ctx context.Context, q sqlcgen.Querier, ch sqlcgen.Channel) (bool, error) {
	if ch.IsArchived != 0 {
		return false, nil
	}
	switch ch.Kind {
	case "school_announcement":
		return s.IsAdminOrStaff(), nil
	case "homeroom":
		if ch.StudyGroupID == nil {
			return false, nil
		}
		gid := *ch.StudyGroupID
		if s.HomeroomOf(gid) {
			return true, nil
		}
		return s.StudentGroupID != nil && *s.StudentGroupID == gid, nil
	case "subject":
		if ch.StudyGroupID == nil || ch.SubjectID == nil {
			return false, nil
		}
		gid := *ch.StudyGroupID
		if s.StudentGroupID != nil && *s.StudentGroupID == gid {
			return true, nil
		}
		if s.HomeroomOf(gid) {
			return true, nil
		}
		return s.teachesSubjectInGroup(ctx, q, gid, *ch.SubjectID)
	default:
		return false, nil
	}
}

// CanModerateChannel checks whether the user may pin, lock, mute, or hide messages in a channel.
func (s *Scope) CanModerateChannel(ctx context.Context, q sqlcgen.Querier, ch sqlcgen.Channel) (bool, error) {
	switch ch.Kind {
	case "school_announcement":
		return s.IsAdminOrStaff(), nil
	case "homeroom":
		return ch.StudyGroupID != nil && s.HomeroomOf(*ch.StudyGroupID), nil
	case "subject":
		if ch.StudyGroupID == nil || ch.SubjectID == nil {
			return false, nil
		}
		if s.HomeroomOf(*ch.StudyGroupID) {
			return true, nil
		}
		return s.teachesSubjectInGroup(ctx, q, *ch.StudyGroupID, *ch.SubjectID)
	default:
		return false, nil
	}
}

func (s *Scope) teachesSubjectInGroup(ctx context.Context, q sqlcgen.Querier, groupID, subjectID int64) (bool, error) {
	if s.TeacherID == nil {
		return false, nil
	}
	scheds, err := q.ListActiveSchedulesByGroup(ctx, groupID)
	if err != nil {
		return false, err
	}
	for _, sc := range scheds {
		if sc.SubjectID == subjectID && sc.TeacherID == *s.TeacherID {
			return true, nil
		}
	}
	return false, nil
}
