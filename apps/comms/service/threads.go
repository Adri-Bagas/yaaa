package service

import (
	"comms/auth"
	"comms/hub"
	"comms/protocol"
	"comms/storage/sqlcgen"
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"
	"time"
)

const (
	maxInquiryNoteLen   = 300
	maxThreadMsgLen     = 1000
	maxCloseReasonLen   = 500
	inquiryWindowDays   = 7
)

var validInquiryCategories = map[string]bool{
	"gps_error":           true,
	"device_issue":        true,
	"missed_window":       true,
	"school_dispensation": true,
	"other":               true,
}

type openInquiryReq struct {
	ScheduleID     int64   `json:"schedule_id"`
	LessonDate     string  `json:"lesson_date"`
	ReasonCategory string  `json:"reason_category"`
	Note           string  `json:"note"`
	AttachmentID   *string `json:"attachment_id"`
}

type threadHistoryReq struct {
	ThreadID int64 `json:"thread_id"`
}

type sendThreadMsgReq struct {
	ThreadID     int64   `json:"thread_id"`
	Body         string  `json:"body"`
	AttachmentID *string `json:"attachment_id"`
}

type flagClarifyReq struct {
	ThreadID int64  `json:"thread_id"`
	Note     string `json:"note"`
}

type closeInquiryReq struct {
	ThreadID int64  `json:"thread_id"`
	Reason   string `json:"reason"`
}

func (s *Service) checkThreadAccess(ctx context.Context, q sqlcgen.Querier, scope *auth.Scope, th sqlcgen.Thread) (canRead bool, canWrite bool, err error) {
	if scope.IsAdminOrStaff() {
		return true, false, nil // Read-only audit for Admin/Staff TU
	}
	if th.StudentUserID == scope.UserID {
		return true, true, nil
	}
	switch th.Kind {
	case "leave_request":
		if scope.ReviewsGroup(th.StudyGroupID) {
			return true, true, nil
		}
		return false, false, nil
	case "lesson_inquiry":
		if th.RefScheduleID == nil {
			return false, false, nil
		}
		ok, err := scope.ManagesSchedule(ctx, q, *th.RefScheduleID)
		if err != nil {
			return false, false, err
		}
		return ok, ok, nil
	default:
		return false, false, nil
	}
}

func (s *Service) listThreads(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	if scope.ActiveAcademicYearID <= 0 {
		return protocol.NewJSONFrame(protocol.OpThreadListRes, protocol.FlagResponse, f.RequestID, map[string]any{
			"threads": []sqlcgen.Thread{},
		})
	}

	var out []sqlcgen.Thread
	switch {
	case scope.IsAdminOrStaff():
		out, err = s.db.ReadQ.ListOpenThreadsByYear(ctx, scope.ActiveAcademicYearID)
		if err != nil {
			return protocol.Frame{}, err
		}
	case scope.IsTeacher() || scope.IsHomeroom():
		seen := make(map[int64]bool)
		for _, gid := range scope.VisibleGroupIDs() {
			list, err := s.db.ReadQ.ListThreadsByGroup(ctx, sqlcgen.ListThreadsByGroupParams{
				StudyGroupID:   gid,
				AcademicYearID: scope.ActiveAcademicYearID,
				Limit:          100,
			})
			if err != nil {
				return protocol.Frame{}, err
			}
			for _, th := range list {
				if seen[th.ID] {
					continue
				}
				canRead, _, err := s.checkThreadAccess(ctx, s.db.ReadQ, scope, th)
				if err != nil {
					return protocol.Frame{}, err
				}
				if canRead {
					seen[th.ID] = true
					out = append(out, th)
				}
			}
		}
	case scope.IsStudent():
		out, err = s.db.ReadQ.ListThreadsByStudent(ctx, sqlcgen.ListThreadsByStudentParams{
			StudentUserID:  scope.UserID,
			AcademicYearID: scope.ActiveAcademicYearID,
			Limit:          100,
		})
		if err != nil {
			return protocol.Frame{}, err
		}
	}

	if out == nil {
		out = []sqlcgen.Thread{}
	}
	return protocol.NewJSONFrame(protocol.OpThreadListRes, protocol.FlagResponse, f.RequestID, map[string]any{
		"threads": out,
	})
}

func (s *Service) openLessonInquiry(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[openInquiryReq](f)
	if err != nil || req.ScheduleID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "schedule_id and lesson_date are required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !scope.IsStudent() || scope.StudentGroupID == nil || scope.ActiveAcademicYearID <= 0 {
		return protocol.Frame{}, errCode("forbidden", "only actively enrolled students may open a lesson inquiry")
	}

	cat := strings.TrimSpace(req.ReasonCategory)
	if !validInquiryCategories[cat] {
		return protocol.Frame{}, errCode("invalid_category", "invalid reason_category")
	}
	note := strings.TrimSpace(req.Note)
	if len(note) > maxInquiryNoteLen {
		return protocol.Frame{}, errCode("note_too_long", "note exceeds 300 characters")
	}
	if cat == "other" && note == "" {
		return protocol.Frame{}, errCode("note_required", "note is required when category is other")
	}

	lessonDateStr := strings.TrimSpace(req.LessonDate)
	lessonDate, err := time.ParseInLocation("2006-01-02", lessonDateStr, wibLocation())
	if err != nil {
		return protocol.Frame{}, errCode("invalid_date", "lesson_date must be YYYY-MM-DD")
	}

	todayWIB := s.nowFn().In(wibLocation())
	todayStart := time.Date(todayWIB.Year(), todayWIB.Month(), todayWIB.Day(), 0, 0, 0, 0, wibLocation())
	if lessonDate.After(todayStart) {
		return protocol.Frame{}, errCode("future_date", "cannot open inquiry for a future date")
	}
	daysAgo := int(todayStart.Sub(lessonDate).Hours() / 24)
	if daysAgo > inquiryWindowDays {
		return protocol.Frame{}, errCode("inquiry_window_expired", "lesson inquiry can only be opened within 7 calendar days")
	}

	sched, err := s.db.ReadQ.GetScheduleByID(ctx, req.ScheduleID)
	if errors.Is(err, sql.ErrNoRows) || sched.IsDeleted != 0 {
		return protocol.Frame{}, errCode("schedule_not_found", "schedule not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}
	if sched.StudyGroupID != *scope.StudentGroupID {
		return protocol.Frame{}, errCode("forbidden", "schedule does not belong to your class")
	}

	// Validate optional student-only image attachment
	var attID *string
	if req.AttachmentID != nil && strings.TrimSpace(*req.AttachmentID) != "" {
		id := strings.TrimSpace(*req.AttachmentID)
		att, err := s.db.ReadQ.GetAttachmentByID(ctx, id)
		if err != nil {
			return protocol.Frame{}, errCode("attachment_not_found", "attachment not found")
		}
		if att.UploaderUserID != scope.UserID || att.ScopeKind != "lesson_inquiry" || att.IsQuarantined != 0 {
			return protocol.Frame{}, errCode("invalid_attachment", "invalid inquiry attachment")
		}
		if att.MimeType != "image/jpeg" && att.MimeType != "image/png" {
			return protocol.Frame{}, errCode("invalid_attachment_type", "only JPG or PNG images are allowed in lesson inquiries")
		}
		attID = &id
	}

	// Enforce 1 inquiry per (student, schedule, lesson_date)
	schedID := sched.ID
	if _, err := s.db.ReadQ.GetLessonInquiryBySlot(ctx, sqlcgen.GetLessonInquiryBySlotParams{
		StudentUserID: scope.UserID,
		RefScheduleID: &schedID,
		LessonDate:    &lessonDateStr,
	}); err == nil {
		return protocol.Frame{}, errCode("inquiry_already_exists", "an inquiry already exists for this lesson and date")
	} else if !errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, err
	}

	now := s.nowISO()
	var th sqlcgen.Thread
	var firstMsg sqlcgen.ThreadMessage
	var pushedNotifs []sqlcgen.Notification

	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		th, err = q.CreateLessonInquiryThread(ctx, sqlcgen.CreateLessonInquiryThreadParams{
			AcademicYearID: scope.ActiveAcademicYearID,
			StudentUserID:  scope.UserID,
			StudyGroupID:   sched.StudyGroupID,
			RefScheduleID:  &schedID,
			LessonDate:     &lessonDateStr,
			ReasonCategory: &cat,
			CreatedAt:      now,
		})
		if err != nil {
			if isUniqueConstraintErr(err) {
				return errCode("inquiry_already_exists", "an inquiry already exists for this lesson and date")
			}
			return err
		}

		body := fmt.Sprintf("[%s]", cat)
		if note != "" {
			body = body + " " + note
		}
		firstMsg, err = q.InsertThreadMessage(ctx, sqlcgen.InsertThreadMessageParams{
			ThreadID:      th.ID,
			SenderUserID:  scope.UserID,
			IsSystemEvent: 0,
			Body:          body,
			AttachmentID:  attID,
			CreatedAt:     now,
		})
		if err != nil {
			return err
		}

		// Notify ONLY that lesson's subject teacher + student's homeroom teacher
		targets, err := s.lessonInquiryReviewerUserIDs(ctx, q, sched)
		if err != nil {
			return err
		}
		title := fmt.Sprintf("Sanggah kehadiran %s (%s)", sched.SubjectName, lessonDateStr)
		preview := fmt.Sprintf("%s mengajukan sanggah kehadiran", scope.Name)
		pushedNotifs, err = s.notifyUsers(ctx, q, targets, 1, "lesson_inquiry_opened", "thread", th.ID, title, preview, 0)
		return err
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	for _, n := range pushedNotifs {
		s.pushNotif(n)
	}

	return protocol.NewJSONFrame(protocol.OpInquiryOpenReq, protocol.FlagResponse, f.RequestID, map[string]any{
		"thread":  th,
		"message": firstMsg,
	})
}

func (s *Service) listThreadHistory(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[threadHistoryReq](f)
	if err != nil || req.ThreadID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "thread_id is required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	th, err := s.db.ReadQ.GetThreadByID(ctx, req.ThreadID)
	if errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, errCode("thread_not_found", "thread not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}

	canRead, canWrite, err := s.checkThreadAccess(ctx, s.db.ReadQ, scope, th)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !canRead {
		return protocol.Frame{}, errCode("forbidden", "cannot access this thread")
	}

	msgs, err := s.db.ReadQ.ListThreadMessages(ctx, th.ID)
	if err != nil {
		return protocol.Frame{}, err
	}
	atts, err := s.db.ReadQ.ListAttachmentsByScope(ctx, sqlcgen.ListAttachmentsByScopeParams{
		ScopeKind: th.Kind,
		ScopeID:   th.ID,
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	return protocol.NewJSONFrame(protocol.OpThreadHistoryRes, protocol.FlagResponse, f.RequestID, map[string]any{
		"thread":      th,
		"can_write":   canWrite && (th.Status == "open" || th.Status == "needs_clarification") && th.LockedAt == nil,
		"messages":    msgs,
		"attachments": atts,
	})
}

func (s *Service) sendThreadMessage(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[sendThreadMsgReq](f)
	if err != nil || req.ThreadID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "thread_id is required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	th, err := s.db.ReadQ.GetThreadByID(ctx, req.ThreadID)
	if errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, errCode("thread_not_found", "thread not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}

	_, canWrite, err := s.checkThreadAccess(ctx, s.db.ReadQ, scope, th)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !canWrite {
		return protocol.Frame{}, errCode("forbidden", "read-only or unauthorized")
	}
	if th.LockedAt != nil || (th.Status != "open" && th.Status != "needs_clarification") {
		return protocol.Frame{}, errCode("thread_locked", "thread is closed and read-only")
	}

	// Attachments in threads are strictly student-only
	var attID *string
	if req.AttachmentID != nil && strings.TrimSpace(*req.AttachmentID) != "" {
		if scope.UserID != th.StudentUserID {
			return protocol.Frame{}, errCode("teacher_attachment_forbidden", "only the student may upload proof attachments in threads")
		}
		id := strings.TrimSpace(*req.AttachmentID)
		att, err := s.db.ReadQ.GetAttachmentByID(ctx, id)
		if err != nil {
			return protocol.Frame{}, errCode("attachment_not_found", "attachment not found")
		}
		if att.UploaderUserID != scope.UserID || att.ScopeKind != th.Kind || att.IsQuarantined != 0 {
			return protocol.Frame{}, errCode("invalid_attachment", "invalid thread attachment")
		}
		if th.Kind == "lesson_inquiry" && att.MimeType != "image/jpeg" && att.MimeType != "image/png" {
			return protocol.Frame{}, errCode("invalid_attachment_type", "only JPG or PNG images are allowed in lesson inquiries")
		}
		attID = &id
	}

	body := strings.TrimSpace(req.Body)
	if body == "" && attID == nil {
		return protocol.Frame{}, errCode("message_required", "message body cannot be empty")
	}
	if len(body) > maxThreadMsgLen {
		return protocol.Frame{}, errCode("message_too_long", "message exceeds 1000 characters")
	}

	now := s.nowISO()
	var msg sqlcgen.ThreadMessage
	var recipients []int64
	var pushedNotifs []sqlcgen.Notification

	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		msg, err = q.InsertThreadMessage(ctx, sqlcgen.InsertThreadMessageParams{
			ThreadID:      th.ID,
			SenderUserID:  scope.UserID,
			IsSystemEvent: 0,
			Body:          body,
			AttachmentID:  attID,
			CreatedAt:     now,
		})
		if err != nil {
			return err
		}

		// If student replies to a leave request flagged needs_clarification, return it to open
		if th.Kind == "leave_request" && th.Status == "needs_clarification" && scope.UserID == th.StudentUserID {
			if err := q.UpdateThreadStatus(ctx, sqlcgen.UpdateThreadStatusParams{
				Status: "open",
				ID:     th.ID,
			}); err != nil {
				return err
			}
		}

		recipients, err = s.threadParticipantUserIDs(ctx, q, th, scope.UserID)
		if err != nil {
			return err
		}
		title := "Pesan baru pada diskusi kehadiran"
		preview := "Ada balasan baru pada diskusi kehadiran"
		pushedNotifs, err = s.notifyUsers(ctx, q, recipients, 1, "thread_reply", "thread", th.ID, title, preview, 0)
		return err
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	if s.hub != nil {
		ev, _ := protocol.NewJSONFrame(protocol.OpThreadMsgEvent, protocol.FlagNone, 0, map[string]any{
			"thread_id":   th.ID,
			"sender_name": scope.Name,
			"message":     msg,
		})
		for _, uid := range recipients {
			s.hub.SendToUser(uid, ev)
		}
		s.hub.SendToUser(scope.UserID, ev)
		for _, n := range pushedNotifs {
			s.pushNotif(n)
		}
	}

	return protocol.NewJSONFrame(protocol.OpThreadMsgSend, protocol.FlagResponse, f.RequestID, map[string]any{
		"message": msg,
	})
}

func (s *Service) flagThreadClarification(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[flagClarifyReq](f)
	if err != nil || req.ThreadID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "thread_id is required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !scope.IsTeacher() && !scope.IsHomeroom() {
		return protocol.Frame{}, errCode("forbidden", "only teachers may request clarification")
	}

	th, err := s.db.ReadQ.GetThreadByID(ctx, req.ThreadID)
	if errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, errCode("thread_not_found", "thread not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}
	if th.Kind != "leave_request" {
		return protocol.Frame{}, errCode("invalid_thread_kind", "clarification flag applies only to leave requests")
	}
	if !scope.ReviewsGroup(th.StudyGroupID) {
		return protocol.Frame{}, errCode("forbidden", "cannot review this student group")
	}
	if th.LockedAt != nil || (th.Status != "open" && th.Status != "needs_clarification") {
		return protocol.Frame{}, errCode("thread_locked", "thread is already closed")
	}

	note := strings.TrimSpace(req.Note)
	if note == "" {
		note = "Guru meminta klarifikasi atau bukti tambahan."
	}
	if len(note) > maxCloseReasonLen {
		return protocol.Frame{}, errCode("note_too_long", "note exceeds 500 characters")
	}

	now := s.nowISO()
	var notifs []sqlcgen.Notification
	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.UpdateThreadStatus(ctx, sqlcgen.UpdateThreadStatusParams{
			Status: "needs_clarification",
			ID:     th.ID,
		}); err != nil {
			return err
		}
		if _, err := q.InsertThreadMessage(ctx, sqlcgen.InsertThreadMessageParams{
			ThreadID:      th.ID,
			SenderUserID:  scope.UserID,
			IsSystemEvent: 1,
			Body:          fmt.Sprintf("%s meminta klarifikasi: %s", scope.Name, note),
			CreatedAt:     now,
		}); err != nil {
			return err
		}
		notifs, err = s.notifyUsers(
			ctx, q, []int64{th.StudentUserID}, 1, "leave_request_clarification", "thread", th.ID,
			"Pengajuan perlu klarifikasi",
			"Ada pembaruan pada pengajuan izinmu",
			0,
		)
		return err
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	if s.hub != nil {
		stateEv, _ := protocol.NewJSONFrame(protocol.OpThreadStateEvent, protocol.FlagNone, 0, map[string]any{
			"thread_id": th.ID,
			"status":    "needs_clarification",
			"locked":    false,
		})
		s.hub.SendToUser(th.StudentUserID, stateEv)
		for _, n := range notifs {
			s.pushNotif(n)
		}
	}

	return protocol.NewJSONFrame(protocol.OpThreadFlagClarify, protocol.FlagResponse, f.RequestID, map[string]any{
		"ok":     true,
		"status": "needs_clarification",
	})
}

func (s *Service) closeInquiryNoChange(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[closeInquiryReq](f)
	if err != nil || req.ThreadID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "thread_id and reason are required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	th, err := s.db.ReadQ.GetThreadByID(ctx, req.ThreadID)
	if errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, errCode("thread_not_found", "thread not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}
	if th.Kind != "lesson_inquiry" || th.RefScheduleID == nil {
		return protocol.Frame{}, errCode("invalid_thread_kind", "only lesson inquiries can be closed without change")
	}

	manages, err := scope.ManagesSchedule(ctx, s.db.ReadQ, *th.RefScheduleID)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !manages {
		return protocol.Frame{}, errCode("forbidden", "only the lesson teacher or homeroom teacher may close this inquiry")
	}
	if th.LockedAt != nil || (th.Status != "open" && th.Status != "needs_clarification") {
		return protocol.Frame{}, errCode("thread_locked", "thread is already closed")
	}

	reason := strings.TrimSpace(req.Reason)
	if reason == "" {
		return protocol.Frame{}, errCode("reason_required", "reason is required")
	}
	if len(reason) > maxCloseReasonLen {
		return protocol.Frame{}, errCode("reason_too_long", "reason exceeds 500 characters")
	}

	now := s.nowISO()
	var notifs []sqlcgen.Notification
	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		if _, err := q.InsertThreadMessage(ctx, sqlcgen.InsertThreadMessageParams{
			ThreadID:      th.ID,
			SenderUserID:  scope.UserID,
			IsSystemEvent: 1,
			Body:          fmt.Sprintf("Sanggah ditutup tanpa perubahan oleh %s: %s", scope.Name, reason),
			CreatedAt:     now,
		}); err != nil {
			return err
		}
		closedBy := scope.UserID
		if err := q.LockThread(ctx, sqlcgen.LockThreadParams{
			Status:         "resolved_unchanged",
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
		notifs, err = s.notifyUsers(
			ctx, q, []int64{th.StudentUserID}, 1, "lesson_inquiry_closed", "thread", th.ID,
			"Sanggah kehadiran ditutup",
			"Sanggah kehadiranmu telah ditinjau oleh guru",
			0,
		)
		return err
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	if s.hub != nil {
		stateEv, _ := protocol.NewJSONFrame(protocol.OpThreadStateEvent, protocol.FlagNone, 0, map[string]any{
			"thread_id": th.ID,
			"status":    "resolved_unchanged",
			"locked":    true,
		})
		s.hub.SendToUser(th.StudentUserID, stateEv)
		for _, n := range notifs {
			s.pushNotif(n)
		}
	}

	return protocol.NewJSONFrame(protocol.OpThreadCloseNoChange, protocol.FlagResponse, f.RequestID, map[string]any{
		"ok":     true,
		"status": "resolved_unchanged",
	})
}

func (s *Service) lessonInquiryReviewerUserIDs(ctx context.Context, q *sqlcgen.Queries, sched sqlcgen.DirSchedule) ([]int64, error) {
	seen := make(map[int64]bool)
	var out []int64

	var subjTeacherUID int64
	if err := s.db.Read.QueryRowContext(ctx, `SELECT user_id FROM dir_users WHERE teacher_id = ? AND is_active = 1 LIMIT 1`, sched.TeacherID).Scan(&subjTeacherUID); err == nil {
		seen[subjTeacherUID] = true
		out = append(out, subjTeacherUID)
	}
	if grp, err := q.GetStudyGroupByID(ctx, sched.StudyGroupID); err == nil && grp.HomeroomTeacherID != nil {
		var hrUID int64
		if err := s.db.Read.QueryRowContext(ctx, `SELECT user_id FROM dir_users WHERE teacher_id = ? AND is_active = 1 LIMIT 1`, *grp.HomeroomTeacherID).Scan(&hrUID); err == nil && !seen[hrUID] {
			out = append(out, hrUID)
		}
	}
	return out, nil
}

func (s *Service) threadParticipantUserIDs(ctx context.Context, q *sqlcgen.Queries, th sqlcgen.Thread, excludeUserID int64) ([]int64, error) {
	seen := make(map[int64]bool)
	var out []int64
	add := func(uid int64) {
		if uid > 0 && uid != excludeUserID && !seen[uid] {
			seen[uid] = true
			out = append(out, uid)
		}
	}

	add(th.StudentUserID)

	if th.Kind == "lesson_inquiry" && th.RefScheduleID != nil {
		if sched, err := q.GetScheduleByID(ctx, *th.RefScheduleID); err == nil {
			reviewers, err := s.lessonInquiryReviewerUserIDs(ctx, q, sched)
			if err != nil {
				return nil, err
			}
			for _, uid := range reviewers {
				add(uid)
			}
		}
		return out, nil
	}

	// leave_request: homeroom + all subject teachers of study_group_id
	teachers, err := q.ListTeacherUserIDsByGroup(ctx, th.StudyGroupID)
	if err != nil {
		return nil, err
	}
	for _, uid := range teachers {
		add(uid)
	}
	if grp, err := q.GetStudyGroupByID(ctx, th.StudyGroupID); err == nil && grp.HomeroomTeacherID != nil {
		var hrUID int64
		if err := s.db.Read.QueryRowContext(ctx, `SELECT user_id FROM dir_users WHERE teacher_id = ? AND is_active = 1 LIMIT 1`, *grp.HomeroomTeacherID).Scan(&hrUID); err == nil {
			add(hrUID)
		}
	}
	return out, nil
}

// ThreadTypingRecipients returns active participant user IDs for a thread excluding senderUserID,
// returning nil if senderUserID does not have write access to the thread.
func (s *Service) ThreadTypingRecipients(ctx context.Context, threadID, senderUserID int64) []int64 {
	if s.db == nil || threadID <= 0 || senderUserID <= 0 {
		return nil
	}
	th, err := s.db.ReadQ.GetThreadByID(ctx, threadID)
	if err != nil {
		return nil
	}
	scope, err := s.loadActiveScope(ctx, senderUserID)
	if err != nil {
		return nil
	}
	_, canWrite, err := s.checkThreadAccess(ctx, s.db.ReadQ, scope, th)
	if err != nil || !canWrite {
		return nil
	}
	ids, err := s.threadParticipantUserIDs(ctx, s.db.ReadQ, th, senderUserID)
	if err != nil {
		return nil
	}
	return ids
}
