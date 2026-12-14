package service

import (
	"comms/auth"
	"comms/hub"
	"comms/protocol"
	"comms/storage/sqlcgen"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"strings"
	"time"
)

var validReportCategories = map[string]bool{
	"inappropriate_content": true,
	"bullying_harassment":   true,
	"spam":                  true,
	"unsafe_behavior":       true,
	"other":                 true,
}

type createReportReq struct {
	TargetKind      string `json:"target_kind"` // channel_message | thread_message
	TargetMessageID int64  `json:"target_message_id"`
	Category        string `json:"category"`
	Note            string `json:"note"`
}

type resolveReportReq struct {
	ReportID             int64  `json:"report_id"`
	Outcome              string `json:"outcome"` // action_taken | dismissed
	ResolutionNote       string `json:"resolution_note"`
	HideMessage          bool   `json:"hide_message"`
	QuarantineAttachment bool   `json:"quarantine_attachment"`
	MuteStudentHours     int    `json:"mute_student_hours"`
}

type reportSnapshot struct {
	TargetKind      string  `json:"target_kind"`
	TargetMessageID int64   `json:"target_message_id"`
	ChannelID       int64   `json:"channel_id,omitempty"`
	ThreadID        int64   `json:"thread_id,omitempty"`
	StudyGroupID    int64   `json:"study_group_id,omitempty"`
	SenderUserID    int64   `json:"sender_user_id"`
	Body            string  `json:"body"`
	AttachmentID    *string `json:"attachment_id,omitempty"`
	CreatedAt       string  `json:"created_at"`
}

func (s *Service) createReport(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[createReportReq](f)
	if err != nil || req.TargetMessageID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "target_kind and target_message_id are required")
	}

	cat := strings.TrimSpace(req.Category)
	if !validReportCategories[cat] {
		return protocol.Frame{}, errCode("invalid_category", "invalid report category")
	}
	note := strings.TrimSpace(req.Note)
	if len(note) > maxCloseReasonLen {
		return protocol.Frame{}, errCode("note_too_long", "note exceeds 500 characters")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}

	var snap reportSnapshot
	var reportedUserID int64
	var channelID int64
	var studyGroupID int64

	switch req.TargetKind {
	case "channel_message":
		msg, err := s.db.ReadQ.GetChannelMessageByID(ctx, req.TargetMessageID)
		if errors.Is(err, sql.ErrNoRows) {
			return protocol.Frame{}, errCode("message_not_found", "target message not found")
		}
		if err != nil {
			return protocol.Frame{}, err
		}
		ch, err := s.db.ReadQ.GetChannelByID(ctx, msg.ChannelID)
		if err != nil || !scope.CanReadChannel(ch) {
			return protocol.Frame{}, errCode("forbidden", "cannot access target message")
		}
		reportedUserID = msg.SenderUserID
		channelID = ch.ID
		if ch.StudyGroupID != nil {
			studyGroupID = *ch.StudyGroupID
		}
		snap = reportSnapshot{
			TargetKind:      "channel_message",
			TargetMessageID: msg.ID,
			ChannelID:       ch.ID,
			StudyGroupID:    studyGroupID,
			SenderUserID:    msg.SenderUserID,
			Body:            msg.Body,
			AttachmentID:    msg.AttachmentID,
			CreatedAt:       msg.CreatedAt,
		}

	case "thread_message":
		msg, err := s.db.ReadQ.GetThreadMessageByID(ctx, req.TargetMessageID)
		if errors.Is(err, sql.ErrNoRows) {
			return protocol.Frame{}, errCode("message_not_found", "target message not found")
		}
		if err != nil {
			return protocol.Frame{}, err
		}
		th, err := s.db.ReadQ.GetThreadByID(ctx, msg.ThreadID)
		if err != nil {
			return protocol.Frame{}, err
		}
		canRead, _, err := s.checkThreadAccess(ctx, s.db.ReadQ, scope, th)
		if err != nil {
			return protocol.Frame{}, err
		}
		if !canRead {
			return protocol.Frame{}, errCode("forbidden", "cannot access target message")
		}
		reportedUserID = msg.SenderUserID
		studyGroupID = th.StudyGroupID
		snap = reportSnapshot{
			TargetKind:      "thread_message",
			TargetMessageID: msg.ID,
			ThreadID:        th.ID,
			StudyGroupID:    th.StudyGroupID,
			SenderUserID:    msg.SenderUserID,
			Body:            msg.Body,
			AttachmentID:    msg.AttachmentID,
			CreatedAt:       msg.CreatedAt,
		}

	default:
		return protocol.Frame{}, errCode("invalid_target_kind", "target_kind must be channel_message or thread_message")
	}

	if reportedUserID == scope.UserID {
		return protocol.Frame{}, errCode("cannot_report_self", "cannot report your own message")
	}

	// Conflict-of-interest-free routing:
	// - Reports against Teacher/Wali/Staff/Admin go strictly to Admin TU (admin_only).
	// - Reports against Students go to Wali Kelas (+ subject teacher if applicable) + Admin TU (homeroom_staff).
	routeScope := "homeroom_staff"
	reportedScope, err := auth.LoadScope(ctx, s.db.ReadQ, reportedUserID)
	if err == nil && (reportedScope.IsTeacher() || reportedScope.IsHomeroom() || reportedScope.IsAdminOrStaff()) {
		routeScope = "admin_only"
	}

	snapJSON, _ := json.Marshal(snap)
	var notePtr *string
	if note != "" {
		notePtr = &note
	}

	now := s.nowISO()
	var rep sqlcgen.SafetyReport
	var pushedNotifs []sqlcgen.Notification

	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		rep, err = q.CreateSafetyReport(ctx, sqlcgen.CreateSafetyReportParams{
			TargetKind:      req.TargetKind,
			TargetMessageID: req.TargetMessageID,
			ReporterUserID:  scope.UserID,
			ReportedUserID:  reportedUserID,
			Category:        cat,
			Note:            notePtr,
			SnapshotJson:    string(snapJSON),
			RouteScope:      routeScope,
			CreatedAt:       now,
		})
		if err != nil {
			if isUniqueConstraintErr(err) {
				return errCode("already_reported", "you have already reported this message")
			}
			return err
		}

		reviewers, err := s.safetyReportReviewerIDs(ctx, q, routeScope, studyGroupID, channelID, reportedUserID)
		if err != nil {
			return err
		}
		pushedNotifs, err = s.notifyUsers(
			ctx, q, reviewers, 1, "safety_report", "safety_report", rep.ID,
			"Laporan keamanan baru",
			"Ada laporan keamanan baru yang perlu ditinjau",
			0,
		)
		return err
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	if s.hub != nil {
		alertEv, _ := protocol.NewJSONFrame(protocol.OpReportAlertEvent, protocol.FlagNone, 0, map[string]any{
			"report_id":   rep.ID,
			"route_scope": rep.RouteScope,
			"category":    rep.Category,
		})
		for _, n := range pushedNotifs {
			s.pushNotif(n)
			s.hub.SendToUser(n.UserID, alertEv)
		}
	}

	return protocol.NewJSONFrame(protocol.OpReportCreate, protocol.FlagResponse, f.RequestID, map[string]any{
		"report": rep,
	})
}

func (s *Service) listReports(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}

	if scope.IsAdminOrStaff() {
		list, err := s.db.ReadQ.ListAllOpenSafetyReports(ctx, 100)
		if err != nil {
			return protocol.Frame{}, err
		}
		return protocol.NewJSONFrame(protocol.OpReportListRes, protocol.FlagResponse, f.RequestID, map[string]any{
			"reports": list,
		})
	}

	if !scope.IsTeacher() && !scope.IsHomeroom() {
		return protocol.Frame{}, errCode("forbidden", "students cannot view the safety report queue")
	}

	allHomeroom, err := s.db.ReadQ.ListOpenSafetyReportsByRoute(ctx, sqlcgen.ListOpenSafetyReportsByRouteParams{
		RouteScope: "homeroom_staff",
		Limit:      100,
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	filtered := make([]sqlcgen.SafetyReport, 0)
	for _, rep := range allHomeroom {
		var snap reportSnapshot
		if err := json.Unmarshal([]byte(rep.SnapshotJson), &snap); err != nil {
			continue
		}
		if snap.StudyGroupID > 0 && scope.ReviewsGroup(snap.StudyGroupID) {
			filtered = append(filtered, rep)
		}
	}

	return protocol.NewJSONFrame(protocol.OpReportListRes, protocol.FlagResponse, f.RequestID, map[string]any{
		"reports": filtered,
	})
}

func (s *Service) resolveReport(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[resolveReportReq](f)
	if err != nil || req.ReportID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "report_id, outcome, and resolution_note are required")
	}
	if req.Outcome != "action_taken" && req.Outcome != "dismissed" {
		return protocol.Frame{}, errCode("invalid_outcome", "outcome must be action_taken or dismissed")
	}
	resNote := strings.TrimSpace(req.ResolutionNote)
	if resNote == "" {
		return protocol.Frame{}, errCode("reason_required", "resolution_note is required")
	}
	if len(resNote) > maxCloseReasonLen {
		return protocol.Frame{}, errCode("reason_too_long", "resolution_note exceeds 500 characters")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	rep, err := s.db.ReadQ.GetSafetyReportByID(ctx, req.ReportID)
	if errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, errCode("report_not_found", "safety report not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}
	if rep.Status != "open" {
		return protocol.Frame{}, errCode("report_already_resolved", "safety report already resolved")
	}

	var snap reportSnapshot
	_ = json.Unmarshal([]byte(rep.SnapshotJson), &snap)

	if rep.RouteScope == "admin_only" {
		if !scope.IsAdminOrStaff() {
			return protocol.Frame{}, errCode("forbidden", "only Admin/Staff TU may resolve adult safety reports")
		}
	} else {
		if !scope.IsAdminOrStaff() && !(snap.StudyGroupID > 0 && scope.ReviewsGroup(snap.StudyGroupID)) {
			return protocol.Frame{}, errCode("forbidden", "cannot resolve report outside your groups")
		}
	}

	now := s.nowISO()
	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		resolverID := scope.UserID
		if err := q.ResolveSafetyReport(ctx, sqlcgen.ResolveSafetyReportParams{
			Status:           req.Outcome,
			ResolvedByUserID: &resolverID,
			ResolutionNote:   &resNote,
			ResolvedAt:       &now,
			ID:               rep.ID,
		}); err != nil {
			return err
		}

		if req.Outcome == "action_taken" {
			if req.HideMessage && rep.TargetKind == "channel_message" {
				if err := q.HideChannelMessageByMod(ctx, sqlcgen.HideChannelMessageByModParams{
					HiddenByUserID: &resolverID,
					ID:             rep.TargetMessageID,
				}); err != nil {
					return err
				}
			}
			if req.QuarantineAttachment && snap.AttachmentID != nil && *snap.AttachmentID != "" {
				if err := q.SetAttachmentQuarantined(ctx, sqlcgen.SetAttachmentQuarantinedParams{
					IsQuarantined: 1,
					ID:            *snap.AttachmentID,
				}); err != nil {
					return err
				}
			}
			if req.MuteStudentHours > 0 && snap.ChannelID > 0 && rep.RouteScope == "homeroom_staff" {
				exp := s.nowUTC().Add(timeDurationHours(req.MuteStudentHours)).Format(time.RFC3339)
				if err := q.UpsertChannelMute(ctx, sqlcgen.UpsertChannelMuteParams{
					ChannelID:     snap.ChannelID,
					StudentUserID: rep.ReportedUserID,
					MutedByUserID: scope.UserID,
					ExpiresAt:     &exp,
					CreatedAt:     now,
				}); err != nil {
					return err
				}
			}
		}

		return q.MarkNotificationsReadByRef(ctx, sqlcgen.MarkNotificationsReadByRefParams{
			ReadAt:  &now,
			RefType: "safety_report",
			RefID:   rep.ID,
		})
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	return protocol.NewJSONFrame(protocol.OpReportResolve, protocol.FlagResponse, f.RequestID, map[string]any{
		"ok":        true,
		"report_id": rep.ID,
		"status":    req.Outcome,
	})
}

func (s *Service) safetyReportReviewerIDs(
	ctx context.Context,
	q *sqlcgen.Queries,
	routeScope string,
	studyGroupID, channelID, excludeUserID int64,
) ([]int64, error) {
	seen := make(map[int64]bool)
	var out []int64
	add := func(uid int64) {
		if uid > 0 && uid != excludeUserID && !seen[uid] {
			seen[uid] = true
			out = append(out, uid)
		}
	}

	admins, err := q.ListAdminUserIDs(ctx)
	if err != nil {
		return nil, err
	}
	for _, uid := range admins {
		add(uid)
	}

	if routeScope == "admin_only" || studyGroupID <= 0 {
		return out, nil
	}

	if grp, err := q.GetStudyGroupByID(ctx, studyGroupID); err == nil && grp.HomeroomTeacherID != nil {
		var hrUID int64
		if err := s.db.Read.QueryRowContext(ctx, `SELECT user_id FROM dir_users WHERE teacher_id = ? AND is_active = 1 LIMIT 1`, *grp.HomeroomTeacherID).Scan(&hrUID); err == nil {
			add(hrUID)
		}
	}

	if channelID > 0 {
		if ch, err := q.GetChannelByID(ctx, channelID); err == nil && ch.Kind == "subject" && ch.SubjectID != nil {
			scheds, err := q.ListActiveSchedulesByGroup(ctx, studyGroupID)
			if err == nil {
				for _, sc := range scheds {
					if sc.SubjectID == *ch.SubjectID {
						var tUID int64
						if err := s.db.Read.QueryRowContext(ctx, `SELECT user_id FROM dir_users WHERE teacher_id = ? AND is_active = 1 LIMIT 1`, sc.TeacherID).Scan(&tUID); err == nil {
							add(tUID)
						}
					}
				}
			}
		}
	}

	return out, nil
}
