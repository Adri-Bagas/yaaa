package service

import (
	"comms/hub"
	"comms/protocol"
	"comms/storage/sqlcgen"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"time"
)

type notifListReq struct {
	Limit int64 `json:"limit"`
}

type readSyncReq struct {
	NotifID       int64  `json:"notif_id"`
	MarkAllNotifs bool   `json:"mark_all_notifs"`
	ScopeType     string `json:"scope_type"` // channel | thread
	ScopeID       int64  `json:"scope_id"`
	LastReadID    int64  `json:"last_read_id"`
}

type prefsSetReq struct {
	QuietEnabled    bool    `json:"quiet_enabled"`
	QuietStart      string  `json:"quiet_start"`
	QuietEnd        string  `json:"quiet_end"`
	TeachingDND     bool    `json:"teaching_dnd"`
	MutedChannelIDs []int64 `json:"muted_channel_ids"`
}

func (s *Service) listNotifications(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, _ := protocol.DecodeJSON[notifListReq](f)
	limit := req.Limit
	if limit <= 0 || limit > 100 {
		limit = 50
	}

	list, err := s.db.ReadQ.ListNotificationsByUser(ctx, sqlcgen.ListNotificationsByUserParams{
		UserID: c.UserID,
		Limit:  limit,
	})
	if err != nil {
		return protocol.Frame{}, err
	}
	unread, err := s.db.ReadQ.CountUnreadNotifications(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	cursors, err := s.db.ReadQ.ListReadCursorsByUser(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}

	prefs, err := s.db.ReadQ.GetUserNotificationPrefs(ctx, c.UserID)
	if errors.Is(err, sql.ErrNoRows) {
		prefs = sqlcgen.UserNotificationPref{
			UserID:              c.UserID,
			QuietStart:          "16:00",
			QuietEnd:            "06:30",
			MutedChannelIdsJson: "[]",
		}
	} else if err != nil {
		return protocol.Frame{}, err
	}

	return protocol.NewJSONFrame(protocol.OpNotifListRes, protocol.FlagResponse, f.RequestID, map[string]any{
		"notifications": list,
		"unread_count":  unread,
		"read_cursors":  cursors,
		"prefs":         prefs,
	})
}

func (s *Service) updateReadSync(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[readSyncReq](f)
	if err != nil {
		return protocol.Frame{}, errCode("invalid_payload", "invalid read_sync payload")
	}

	now := s.nowISO()
	err = s.db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		if req.MarkAllNotifs {
			if err := q.MarkAllNotificationsRead(ctx, sqlcgen.MarkAllNotificationsReadParams{
				ReadAt: &now,
				UserID: c.UserID,
			}); err != nil {
				return err
			}
		} else if req.NotifID > 0 {
			if err := q.MarkNotificationRead(ctx, sqlcgen.MarkNotificationReadParams{
				ReadAt: &now,
				ID:     req.NotifID,
				UserID: c.UserID,
			}); err != nil {
				return err
			}
		}

		if (req.ScopeType == "channel" || req.ScopeType == "thread") && req.ScopeID > 0 && req.LastReadID > 0 {
			if err := q.UpsertReadCursor(ctx, sqlcgen.UpsertReadCursorParams{
				UserID:     c.UserID,
				ScopeType:  req.ScopeType,
				ScopeID:    req.ScopeID,
				LastReadID: req.LastReadID,
				UpdatedAt:  now,
			}); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return protocol.Frame{}, err
	}

	// Sync read state across all active devices (Desktop + Mobile) of the same user
	if s.hub != nil {
		syncEv, _ := protocol.NewJSONFrame(protocol.OpReadSyncSet, protocol.FlagNone, 0, req)
		s.hub.SendToUser(c.UserID, syncEv)
	}

	return protocol.NewJSONFrame(protocol.OpReadSyncSet, protocol.FlagResponse, f.RequestID, map[string]any{
		"ok": true,
	})
}

func (s *Service) updatePrefs(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[prefsSetReq](f)
	if err != nil {
		return protocol.Frame{}, errCode("invalid_payload", "invalid prefs payload")
	}

	if req.QuietStart == "" {
		req.QuietStart = "16:00"
	}
	if req.QuietEnd == "" {
		req.QuietEnd = "06:30"
	}
	if req.MutedChannelIDs == nil {
		req.MutedChannelIDs = []int64{}
	}
	mutedJSON, _ := json.Marshal(req.MutedChannelIDs)
	now := s.nowISO()

	if err := s.db.WriteQ.UpsertUserNotificationPrefs(ctx, sqlcgen.UpsertUserNotificationPrefsParams{
		UserID:              c.UserID,
		QuietEnabled:        boolToInt(req.QuietEnabled),
		QuietStart:          req.QuietStart,
		QuietEnd:            req.QuietEnd,
		TeachingDnd:         boolToInt(req.TeachingDND),
		MutedChannelIdsJson: string(mutedJSON),
		UpdatedAt:           now,
	}); err != nil {
		return protocol.Frame{}, err
	}

	if s.hub != nil {
		syncEv, _ := protocol.NewJSONFrame(protocol.OpPrefsSet, protocol.FlagNone, 0, req)
		s.hub.SendToUser(c.UserID, syncEv)
	}

	return protocol.NewJSONFrame(protocol.OpPrefsSet, protocol.FlagResponse, f.RequestID, map[string]any{
		"ok": true,
	})
}

func timeDurationHours(h int) time.Duration {
	return time.Duration(h) * time.Hour
}
