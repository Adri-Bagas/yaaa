-- name: InsertNotification :one
INSERT INTO notifications (
  user_id, tier, kind, ref_type, ref_id, title, safe_preview, is_read, created_at
)
VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)
RETURNING *;

-- name: ListNotificationsByUser :many
SELECT * FROM notifications
WHERE user_id = ?
ORDER BY id DESC
LIMIT ?;

-- name: CountUnreadNotifications :one
SELECT COUNT(*) FROM notifications
WHERE user_id = ? AND is_read = 0;

-- name: MarkNotificationRead :exec
UPDATE notifications
SET is_read = 1, read_at = ?
WHERE id = ? AND user_id = ?;

-- name: MarkAllNotificationsRead :exec
UPDATE notifications
SET is_read = 1, read_at = ?
WHERE user_id = ? AND is_read = 0;

-- name: MarkNotificationsReadByRef :exec
UPDATE notifications
SET is_read = 1, read_at = ?
WHERE ref_type = ? AND ref_id = ? AND is_read = 0;

-- name: UpsertReadCursor :exec
INSERT INTO read_cursors (user_id, scope_type, scope_id, last_read_id, updated_at)
VALUES (?, ?, ?, ?, ?)
ON CONFLICT(user_id, scope_type, scope_id) DO UPDATE SET
  last_read_id = MAX(read_cursors.last_read_id, excluded.last_read_id),
  updated_at = excluded.updated_at;

-- name: ListReadCursorsByUser :many
SELECT * FROM read_cursors WHERE user_id = ?;

-- name: UpsertUserNotificationPrefs :exec
INSERT INTO user_notification_prefs (
  user_id, quiet_enabled, quiet_start, quiet_end, teaching_dnd, muted_channel_ids_json, updated_at
)
VALUES (?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(user_id) DO UPDATE SET
  quiet_enabled = excluded.quiet_enabled,
  quiet_start = excluded.quiet_start,
  quiet_end = excluded.quiet_end,
  teaching_dnd = excluded.teaching_dnd,
  muted_channel_ids_json = excluded.muted_channel_ids_json,
  updated_at = excluded.updated_at;

-- name: GetUserNotificationPrefs :one
SELECT * FROM user_notification_prefs WHERE user_id = ?;
