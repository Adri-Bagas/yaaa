package service

import (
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

const maxChannelMsgLen = 2000

type channelHistoryReq struct {
	ChannelID int64 `json:"channel_id"`
	BeforeID  int64 `json:"before_id"`
	Limit     int64 `json:"limit"`
}

type sendChannelMsgReq struct {
	ChannelID      int64   `json:"channel_id"`
	Body           string  `json:"body"`
	ReplyToID      *int64  `json:"reply_to_id"`
	AttachmentID   *string `json:"attachment_id"`
	TargetAudience *string `json:"target_audience"`
	IsPinned       bool    `json:"is_pinned"`
	IsTodayBanner  bool    `json:"is_today_banner"`
}

type setChannelPinReq struct {
	ChannelID     int64 `json:"channel_id"`
	MessageID     int64 `json:"message_id"`
	IsPinned      bool  `json:"is_pinned"`
	IsTodayBanner bool  `json:"is_today_banner"`
}

type ackChannelMsgReq struct {
	ChannelID int64 `json:"channel_id"`
	MessageID int64 `json:"message_id"`
}

type moderateChannelReq struct {
	ChannelID     int64  `json:"channel_id"`
	Action        string `json:"action"` // lock | unlock | mute_student | unmute_student | hide_message
	StudentUserID int64  `json:"student_user_id"`
	MessageID     int64  `json:"message_id"`
	DurationHours int    `json:"duration_hours"`
}

func (s *Service) listChannels(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}

	readable := make([]sqlcgen.Channel, 0)
	groupSet := make(map[int64]bool)

	if scope.ActiveAcademicYearID > 0 {
		allCh, err := s.db.ReadQ.ListChannelsByYear(ctx, scope.ActiveAcademicYearID)
		if err != nil {
			return protocol.Frame{}, err
		}
		for _, ch := range allCh {
			if scope.CanReadChannel(ch) {
				readable = append(readable, ch)
				if ch.StudyGroupID != nil {
					groupSet[*ch.StudyGroupID] = true
				}
			}
		}
	}

	today := s.nowFn().In(wibLocation()).Format("2006-01-02")
	banners := make([]sqlcgen.ChannelMessage, 0)
	for gid := range groupSet {
		bList, err := s.db.ReadQ.ListTodayBannersByGroup(ctx, sqlcgen.ListTodayBannersByGroupParams{
			StudyGroupID: &gid,
			BannerDate:   &today,
		})
		if err != nil {
			return protocol.Frame{}, err
		}
		banners = append(banners, bList...)
	}

	cursors, err := s.db.ReadQ.ListReadCursorsByUser(ctx, scope.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}

	return protocol.NewJSONFrame(protocol.OpChannelListRes, protocol.FlagResponse, f.RequestID, map[string]any{
		"channels":      readable,
		"today_banners": banners,
		"read_cursors":  cursors,
	})
}

func (s *Service) listChannelHistory(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[channelHistoryReq](f)
	if err != nil || req.ChannelID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "channel_id is required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	ch, err := s.db.ReadQ.GetChannelByID(ctx, req.ChannelID)
	if errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, errCode("channel_not_found", "channel not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}
	if !scope.CanReadChannel(ch) {
		return protocol.Frame{}, errCode("forbidden", "cannot access this channel")
	}

	limit := req.Limit
	if limit <= 0 || limit > 100 {
		limit = 30
	}

	var msgs []sqlcgen.ChannelMessage
	if req.BeforeID > 0 {
		msgs, err = s.db.ReadQ.ListChannelMessagesBefore(ctx, sqlcgen.ListChannelMessagesBeforeParams{
			ChannelID: ch.ID,
			ID:        req.BeforeID,
			Limit:     limit,
		})
	} else {
		msgs, err = s.db.ReadQ.ListLatestChannelMessages(ctx, sqlcgen.ListLatestChannelMessagesParams{
			ChannelID: ch.ID,
			Limit:     limit,
		})
	}
	if err != nil {
		return protocol.Frame{}, err
	}

	canMod, err := scope.CanModerateChannel(ctx, s.db.ReadQ, ch)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !canMod && !scope.IsAdminOrStaff() {
		for i := range msgs {
			msgs[i].OriginalBody = nil
			msgs[i].HiddenByUserID = nil
		}
	}

	return protocol.NewJSONFrame(protocol.OpChannelHistoryRes, protocol.FlagResponse, f.RequestID, map[string]any{
		"channel":  ch,
		"messages": msgs,
	})
}

func (s *Service) sendChannelMessage(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[sendChannelMsgReq](f)
	if err != nil || req.ChannelID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "channel_id is required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}

	ch, err := s.db.ReadQ.GetChannelByID(ctx, req.ChannelID)
	if errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, errCode("channel_not_found", "channel not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}
	if ch.IsArchived != 0 {
		return protocol.Frame{}, errCode("channel_archived", "channel is archived")
	}

	canPost, err := scope.CanPostChannel(ctx, s.db.ReadQ, ch)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !canPost {
		return protocol.Frame{}, errCode("forbidden", "cannot post in this channel")
	}

	canMod, err := scope.CanModerateChannel(ctx, s.db.ReadQ, ch)
	if err != nil {
		return protocol.Frame{}, err
	}

	if ch.IsLocked != 0 && !canMod {
		return protocol.Frame{}, errCode("channel_locked", "channel chat is locked by teacher")
	}

	// Check temporary student mute
	if scope.IsStudent() && !canMod {
		mute, err := s.db.ReadQ.GetChannelMute(ctx, sqlcgen.GetChannelMuteParams{
			ChannelID:     ch.ID,
			StudentUserID: scope.UserID,
		})
		if err == nil {
			if mute.ExpiresAt == nil || *mute.ExpiresAt > s.nowISO() {
				return protocol.Frame{}, errCode("student_muted", "you are temporarily muted in this channel")
			}
		} else if !errors.Is(err, sql.ErrNoRows) {
			return protocol.Frame{}, err
		}
	}

	// Students are text-only in free-flowing channels; moderators/TU may attach files.
	if req.AttachmentID != nil && strings.TrimSpace(*req.AttachmentID) != "" {
		if !canMod {
			return protocol.Frame{}, errCode("student_attachment_forbidden", "students cannot upload attachments in class channels")
		}
		att, err := s.db.ReadQ.GetAttachmentByID(ctx, strings.TrimSpace(*req.AttachmentID))
		if err != nil {
			return protocol.Frame{}, errCode("attachment_not_found", "attachment not found")
		}
		if att.UploaderUserID != scope.UserID || att.ScopeKind != "channel" || att.ScopeID != ch.ID || att.IsQuarantined != 0 {
			return protocol.Frame{}, errCode("invalid_attachment", "invalid channel attachment")
		}
	}

	body := strings.TrimSpace(req.Body)
	if body == "" && (req.AttachmentID == nil || strings.TrimSpace(*req.AttachmentID) == "") {
		return protocol.Frame{}, errCode("message_required", "message body cannot be empty")
	}
	if len(body) > maxChannelMsgLen {
		return protocol.Frame{}, errCode("message_too_long", "message exceeds 2000 characters")
	}

	if (req.IsPinned || req.IsTodayBanner) && !canMod {
		return protocol.Frame{}, errCode("forbidden", "only moderators may pin announcements")
	}

	var replySenderID int64
	if req.ReplyToID != nil {
		parent, err := s.db.ReadQ.GetChannelMessageByID(ctx, *req.ReplyToID)
		if err != nil || parent.ChannelID != ch.ID {
			return protocol.Frame{}, errCode("reply_target_not_found", "reply target not found in this channel")
		}
		replySenderID = parent.SenderUserID
	}

	var bannerDate *string
	if req.IsTodayBanner {
		today := s.nowFn().In(wibLocation()).Format("2006-01-02")
		bannerDate = &today
	}

	now := s.nowISO()
	var msg sqlcgen.ChannelMessage
	var pushedNotifs []sqlcgen.Notification

	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		msg, err = q.InsertChannelMessage(ctx, sqlcgen.InsertChannelMessageParams{
			ChannelID:      ch.ID,
			SenderUserID:   scope.UserID,
			ReplyToID:      req.ReplyToID,
			Body:           body,
			AttachmentID:   req.AttachmentID,
			TargetAudience: req.TargetAudience,
			IsPinned:       boolToInt(req.IsPinned),
			IsTodayBanner:  boolToInt(req.IsTodayBanner),
			BannerDate:     bannerDate,
			CreatedAt:      now,
		})
		if err != nil {
			return err
		}

		// Determine Tier-1 direct alerts (school announcement, pinned/today banner, or direct quote-reply)
		if ch.Kind == "school_announcement" || req.IsPinned || req.IsTodayBanner {
			targets, err := s.channelMemberUserIDs(ctx, q, ch, scope.UserID)
			if err != nil {
				return err
			}
			title := fmt.Sprintf("Pengumuman di %s", ch.Title)
			if req.IsTodayBanner {
				title = fmt.Sprintf("Info Hari Ini: %s", ch.Title)
			}
			notifs, err := s.notifyUsers(ctx, q, targets, 1, "channel_announcement", "channel", ch.ID, title, title, ch.ID)
			if err != nil {
				return err
			}
			pushedNotifs = append(pushedNotifs, notifs...)
		} else if replySenderID > 0 && replySenderID != scope.UserID {
			notifs, err := s.notifyUsers(
				ctx, q, []int64{replySenderID}, 1, "channel_reply", "channel", ch.ID,
				fmt.Sprintf("Balasan di %s", ch.Title),
				fmt.Sprintf("%s membalas pesanmu", scope.Name),
				ch.ID,
			)
			if err != nil {
				return err
			}
			pushedNotifs = append(pushedNotifs, notifs...)
		}
		return nil
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	// Fan-out real-time message event to subscribed sessions in Hub
	if s.hub != nil {
		ev, _ := protocol.NewJSONFrame(protocol.OpChannelMsgEvent, protocol.FlagNone, 0, map[string]any{
			"channel_id":  ch.ID,
			"sender_name": scope.Name,
			"message":     msg,
		})
		s.hub.BroadcastChannel(ch.ID, ev, "")
		for _, n := range pushedNotifs {
			s.pushNotif(n)
		}
	}

	return protocol.NewJSONFrame(protocol.OpChannelMsgSend, protocol.FlagResponse, f.RequestID, map[string]any{
		"message": msg,
	})
}

func (s *Service) setChannelPin(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[setChannelPinReq](f)
	if err != nil || req.ChannelID <= 0 || req.MessageID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "channel_id and message_id are required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	ch, err := s.db.ReadQ.GetChannelByID(ctx, req.ChannelID)
	if err != nil {
		return protocol.Frame{}, errCode("channel_not_found", "channel not found")
	}
	canMod, err := scope.CanModerateChannel(ctx, s.db.ReadQ, ch)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !canMod {
		return protocol.Frame{}, errCode("forbidden", "only moderators may pin messages")
	}

	msg, err := s.db.ReadQ.GetChannelMessageByID(ctx, req.MessageID)
	if err != nil || msg.ChannelID != ch.ID {
		return protocol.Frame{}, errCode("message_not_found", "message not found in channel")
	}

	var bannerDate *string
	if req.IsTodayBanner {
		today := s.nowFn().In(wibLocation()).Format("2006-01-02")
		bannerDate = &today
	}

	var pushedNotifs []sqlcgen.Notification
	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.SetChannelMessagePin(ctx, sqlcgen.SetChannelMessagePinParams{
			IsPinned:      boolToInt(req.IsPinned),
			IsTodayBanner: boolToInt(req.IsTodayBanner),
			BannerDate:    bannerDate,
			ID:            msg.ID,
		}); err != nil {
			return err
		}
		if req.IsPinned || req.IsTodayBanner {
			targets, err := s.channelMemberUserIDs(ctx, q, ch, scope.UserID)
			if err != nil {
				return err
			}
			title := fmt.Sprintf("Pesan disematkan di %s", ch.Title)
			if req.IsTodayBanner {
				title = fmt.Sprintf("Info Hari Ini: %s", ch.Title)
			}
			pushedNotifs, err = s.notifyUsers(ctx, q, targets, 1, "channel_pin", "channel", ch.ID, title, title, ch.ID)
			return err
		}
		return nil
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	if s.hub != nil {
		ev, _ := protocol.NewJSONFrame(protocol.OpChannelMsgEvent, protocol.FlagNone, 0, map[string]any{
			"event":           "pin_updated",
			"channel_id":      ch.ID,
			"message_id":      msg.ID,
			"is_pinned":       req.IsPinned,
			"is_today_banner": req.IsTodayBanner,
			"banner_date":     bannerDate,
		})
		s.hub.BroadcastChannel(ch.ID, ev, "")
		for _, n := range pushedNotifs {
			s.pushNotif(n)
		}
	}

	return protocol.NewJSONFrame(protocol.OpChannelPinSet, protocol.FlagResponse, f.RequestID, map[string]any{
		"ok": true,
	})
}

func (s *Service) ackChannelMessage(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[ackChannelMsgReq](f)
	if err != nil || req.MessageID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "message_id is required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	msg, err := s.db.ReadQ.GetChannelMessageByID(ctx, req.MessageID)
	if err != nil {
		return protocol.Frame{}, errCode("message_not_found", "message not found")
	}
	ch, err := s.db.ReadQ.GetChannelByID(ctx, msg.ChannelID)
	if err != nil {
		return protocol.Frame{}, errCode("channel_not_found", "channel not found")
	}
	if !scope.CanReadChannel(ch) {
		return protocol.Frame{}, errCode("forbidden", "cannot access channel")
	}

	var ackCount int64
	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.UpsertMessageAck(ctx, sqlcgen.UpsertMessageAckParams{
			MessageID: msg.ID,
			UserID:    scope.UserID,
			AckedAt:   s.nowISO(),
		}); err != nil {
			return err
		}
		ackCount, err = q.CountMessageAcks(ctx, msg.ID)
		return err
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	return protocol.NewJSONFrame(protocol.OpChannelAckSend, protocol.FlagResponse, f.RequestID, map[string]any{
		"message_id": msg.ID,
		"ack_count":  ackCount,
	})
}

func (s *Service) moderateChannel(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[moderateChannelReq](f)
	if err != nil || req.ChannelID <= 0 {
		return protocol.Frame{}, errCode("invalid_payload", "channel_id and action are required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	ch, err := s.db.ReadQ.GetChannelByID(ctx, req.ChannelID)
	if err != nil {
		return protocol.Frame{}, errCode("channel_not_found", "channel not found")
	}
	canMod, err := scope.CanModerateChannel(ctx, s.db.ReadQ, ch)
	if err != nil {
		return protocol.Frame{}, err
	}
	if !canMod {
		return protocol.Frame{}, errCode("forbidden", "only moderators may perform moderation actions")
	}

	now := s.nowISO()
	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		switch req.Action {
		case "lock":
			return q.SetChannelLocked(ctx, sqlcgen.SetChannelLockedParams{IsLocked: 1, ID: ch.ID})
		case "unlock":
			return q.SetChannelLocked(ctx, sqlcgen.SetChannelLockedParams{IsLocked: 0, ID: ch.ID})
		case "mute_student":
			if req.StudentUserID <= 0 {
				return errCode("invalid_payload", "student_user_id is required")
			}
			var expiresAt *string
			if req.DurationHours > 0 {
				exp := s.nowUTC().Add(time.Duration(req.DurationHours) * time.Hour).Format(time.RFC3339)
				expiresAt = &exp
			}
			return q.UpsertChannelMute(ctx, sqlcgen.UpsertChannelMuteParams{
				ChannelID:     ch.ID,
				StudentUserID: req.StudentUserID,
				MutedByUserID: scope.UserID,
				ExpiresAt:     expiresAt,
				CreatedAt:     now,
			})
		case "unmute_student":
			if req.StudentUserID <= 0 {
				return errCode("invalid_payload", "student_user_id is required")
			}
			return q.DeleteChannelMute(ctx, sqlcgen.DeleteChannelMuteParams{
				ChannelID:     ch.ID,
				StudentUserID: req.StudentUserID,
			})
		case "hide_message":
			if req.MessageID <= 0 {
				return errCode("invalid_payload", "message_id is required")
			}
			msg, err := q.GetChannelMessageByID(ctx, req.MessageID)
			if err != nil || msg.ChannelID != ch.ID {
				return errCode("message_not_found", "message not found in channel")
			}
			modID := scope.UserID
			return q.HideChannelMessageByMod(ctx, sqlcgen.HideChannelMessageByModParams{
				HiddenByUserID: &modID,
				ID:             msg.ID,
			})
		default:
			return errCode("invalid_action", "unsupported moderation action")
		}
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	if s.hub != nil {
		ev, _ := protocol.NewJSONFrame(protocol.OpChannelMsgEvent, protocol.FlagNone, 0, map[string]any{
			"event":           "moderation",
			"channel_id":      ch.ID,
			"action":          req.Action,
			"message_id":      req.MessageID,
			"student_user_id": req.StudentUserID,
		})
		s.hub.BroadcastChannel(ch.ID, ev, "")
	}

	return protocol.NewJSONFrame(protocol.OpChannelModAction, protocol.FlagResponse, f.RequestID, map[string]any{
		"ok": true,
	})
}

func (s *Service) channelMemberUserIDs(ctx context.Context, q *sqlcgen.Queries, ch sqlcgen.Channel, excludeUserID int64) ([]int64, error) {
	var out []int64
	if ch.Kind == "school_announcement" {
		rows, err := s.db.Read.QueryContext(ctx, `SELECT user_id FROM dir_users WHERE is_active = 1 AND user_id != ?`, excludeUserID)
		if err != nil {
			return nil, err
		}
		defer func() { _ = rows.Close() }()
		for rows.Next() {
			var uid int64
			if err := rows.Scan(&uid); err != nil {
				return nil, err
			}
			out = append(out, uid)
		}
		return out, rows.Err()
	}

	if ch.StudyGroupID == nil {
		return nil, nil
	}
	students, err := q.ListActiveStudentUserIDsByGroup(ctx, sqlcgen.ListActiveStudentUserIDsByGroupParams{
		StudyGroupID:   *ch.StudyGroupID,
		AcademicYearID: ch.AcademicYearID,
	})
	if err != nil {
		return nil, err
	}
	for _, uid := range students {
		if uid != excludeUserID {
			out = append(out, uid)
		}
	}
	if grp, err := q.GetStudyGroupByID(ctx, *ch.StudyGroupID); err == nil && grp.HomeroomTeacherID != nil {
		var hrUID int64
		if err := s.db.Read.QueryRowContext(ctx, `SELECT user_id FROM dir_users WHERE teacher_id = ? AND is_active = 1 LIMIT 1`, *grp.HomeroomTeacherID).Scan(&hrUID); err == nil && hrUID != excludeUserID {
			out = append(out, hrUID)
		}
	}
	return out, nil
}

func boolToInt(b bool) int64 {
	if b {
		return 1
	}
	return 0
}

func wibLocation() *time.Location {
	return time.FixedZone("WIB", 7*3600)
}
