package service

import (
	"comms/auth"
	"comms/config"
	"comms/hub"
	"comms/protocol"
	"comms/storage"
	"comms/storage/sqlcgen"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"time"
)

// ServiceError carries a machine-readable snake_case error code and message for OpError frames.
type ServiceError struct {
	Code    string
	Message string
}

func (e *ServiceError) Error() string {
	return e.Code + ": " + e.Message
}

func errCode(code, msg string) error {
	return &ServiceError{Code: code, Message: msg}
}

// Service implements all Phase 3 HadirKu Comms business rules over SQLite (sqlcgen) and Hub.
type Service struct {
	cfg     config.Config
	db      *storage.DB
	hub     *hub.Hub
	uploads *uploadRegistry
	nowFn   func() time.Time
}

// New constructs a Service instance.
func New(cfg config.Config, db *storage.DB, h *hub.Hub) *Service {
	return &Service{
		cfg:     cfg,
		db:      db,
		hub:     h,
		uploads: newUploadRegistry(),
		nowFn:   time.Now,
	}
}

// SubscribeUserChannels joins an authenticated session to all readable active-year channels in Hub.
func (s *Service) SubscribeUserChannels(ctx context.Context, sessionID string, userID int64) {
	if s.db == nil || s.hub == nil {
		return
	}
	scope, err := auth.LoadScope(ctx, s.db.ReadQ, userID)
	if err != nil || scope.ActiveAcademicYearID <= 0 {
		return
	}
	channels, err := s.db.ReadQ.ListChannelsByYear(ctx, scope.ActiveAcademicYearID)
	if err != nil {
		return
	}
	for _, ch := range channels {
		if scope.CanReadChannel(ch) {
			s.hub.JoinChannel(sessionID, ch.ID)
		}
	}
}

// CleanupSession removes any unfinished file upload temp files owned by sessionID.
func (s *Service) CleanupSession(sessionID string) {
	if s.uploads != nil {
		s.uploads.cleanupSession(sessionID)
	}
}

// Dispatch routes an authenticated HKC1 frame (0x01xx - 0x05xx) to the appropriate handler.
func (s *Service) Dispatch(
	ctx context.Context,
	c *hub.Client,
	f protocol.Frame,
	sendFrame func(protocol.Frame) error,
) (protocol.Frame, bool, error) {
	switch f.Opcode {
	// Pillar 2: Channels
	case protocol.OpChannelListReq:
		resp, err := s.listChannels(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpChannelHistoryReq:
		resp, err := s.listChannelHistory(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpChannelMsgSend:
		resp, err := s.sendChannelMessage(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpChannelPinSet:
		resp, err := s.setChannelPin(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpChannelAckSend:
		resp, err := s.ackChannelMessage(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpChannelModAction:
		resp, err := s.moderateChannel(ctx, c, f)
		return resp, err == nil, err

	// Pillar 1: Contextual Threads
	case protocol.OpThreadListReq:
		resp, err := s.listThreads(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpInquiryOpenReq:
		resp, err := s.openLessonInquiry(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpThreadHistoryReq:
		resp, err := s.listThreadHistory(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpThreadMsgSend:
		resp, err := s.sendThreadMessage(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpThreadFlagClarify:
		resp, err := s.flagThreadClarification(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpThreadCloseNoChange:
		resp, err := s.closeInquiryNoChange(ctx, c, f)
		return resp, err == nil, err

	// Chunked File Transfer
	case protocol.OpFileUploadInit:
		resp, err := s.initUpload(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpFileUploadChunk:
		resp, err := s.handleUploadChunk(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpFileUploadDone:
		resp, err := s.finalizeUpload(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpFileDownloadReq:
		resp, err := s.downloadFile(ctx, c, f, sendFrame)
		return resp, err == nil, err

	// Safety Reports
	case protocol.OpReportCreate:
		resp, err := s.createReport(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpReportListReq:
		resp, err := s.listReports(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpReportResolve:
		resp, err := s.resolveReport(ctx, c, f)
		return resp, err == nil, err

	// Notifications & Read-Sync
	case protocol.OpNotifListReq:
		resp, err := s.listNotifications(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpReadSyncSet:
		resp, err := s.updateReadSync(ctx, c, f)
		return resp, err == nil, err
	case protocol.OpPrefsSet:
		resp, err := s.updatePrefs(ctx, c, f)
		return resp, err == nil, err

	default:
		return protocol.Frame{}, false, errCode("unknown_opcode", fmt.Sprintf("unsupported opcode 0x%04X", f.Opcode))
	}
}

func (s *Service) loadActiveScope(ctx context.Context, userID int64) (*auth.Scope, error) {
	scope, err := auth.LoadScope(ctx, s.db.ReadQ, userID)
	if err != nil {
		if errors.Is(err, auth.ErrUserInactive) {
			return nil, errCode("account_inactive", "account is inactive")
		}
		if errors.Is(err, auth.ErrUserNotFound) {
			return nil, errCode("user_not_found", "user not found")
		}
		return nil, err
	}
	return scope, nil
}

func (s *Service) nowUTC() time.Time {
	return s.nowFn().UTC()
}

func (s *Service) nowISO() string {
	return s.nowUTC().Format(time.RFC3339)
}

func (s *Service) pushNotif(n sqlcgen.Notification) {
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

func (s *Service) isChannelMutedInPrefs(ctx context.Context, q *sqlcgen.Queries, userID, channelID int64) bool {
	if channelID <= 0 {
		return false
	}
	prefs, err := q.GetUserNotificationPrefs(ctx, userID)
	if err != nil {
		return false
	}
	var muted []int64
	if err := json.Unmarshal([]byte(prefs.MutedChannelIdsJson), &muted); err != nil {
		return false
	}
	return slices.Contains(muted, channelID)
}

func (s *Service) notifyUsers(
	ctx context.Context,
	q *sqlcgen.Queries,
	userIDs []int64,
	tier int64,
	kind, refType string,
	refID int64,
	title, safePreview string,
	channelIDForMuteCheck int64,
) ([]sqlcgen.Notification, error) {
	now := s.nowISO()
	seen := make(map[int64]bool, len(userIDs))
	out := make([]sqlcgen.Notification, 0, len(userIDs))

	for _, uid := range userIDs {
		if uid <= 0 || seen[uid] {
			continue
		}
		seen[uid] = true
		if tier == 2 && channelIDForMuteCheck > 0 && s.isChannelMutedInPrefs(ctx, q, uid, channelIDForMuteCheck) {
			continue
		}
		n, err := q.InsertNotification(ctx, sqlcgen.InsertNotificationParams{
			UserID:      uid,
			Tier:        tier,
			Kind:        kind,
			RefType:     refType,
			RefID:       refID,
			Title:       title,
			SafePreview: safePreview,
			CreatedAt:   now,
		})
		if err != nil {
			return nil, err
		}
		out = append(out, n)
	}
	return out, nil
}

func isUniqueConstraintErr(err error) bool {
	if err == nil {
		return false
	}
	return errors.Is(err, sql.ErrNoRows) == false && (containsAny(err.Error(), "UNIQUE constraint failed", "constraint failed"))
}

func containsAny(s string, subs ...string) bool {
	for _, sub := range subs {
		if len(sub) > 0 && len(s) >= len(sub) {
			for i := 0; i <= len(s)-len(sub); i++ {
				if s[i:i+len(sub)] == sub {
					return true
				}
			}
		}
	}
	return false
}
