-- name: CreateSchoolChannel :one
INSERT INTO channels (kind, academic_year_id, study_group_id, subject_id, title, is_locked, is_archived, created_at)
VALUES ('school_announcement', ?, NULL, NULL, ?, 0, 0, ?)
RETURNING *;

-- name: CreateHomeroomChannel :one
INSERT INTO channels (kind, academic_year_id, study_group_id, subject_id, title, is_locked, is_archived, created_at)
VALUES ('homeroom', ?, ?, NULL, ?, 0, 0, ?)
RETURNING *;

-- name: CreateSubjectChannel :one
INSERT INTO channels (kind, academic_year_id, study_group_id, subject_id, title, is_locked, is_archived, created_at)
VALUES ('subject', ?, ?, ?, ?, 0, 0, ?)
RETURNING *;

-- name: GetChannelByID :one
SELECT * FROM channels WHERE id = ?;

-- name: GetSchoolChannelByYear :one
SELECT * FROM channels
WHERE kind = 'school_announcement' AND academic_year_id = ?
LIMIT 1;

-- name: GetHomeroomChannel :one
SELECT * FROM channels
WHERE kind = 'homeroom' AND academic_year_id = ? AND study_group_id = ?
LIMIT 1;

-- name: GetSubjectChannel :one
SELECT * FROM channels
WHERE kind = 'subject' AND academic_year_id = ? AND study_group_id = ? AND subject_id = ?
LIMIT 1;

-- name: ListChannelsByYear :many
SELECT * FROM channels
WHERE academic_year_id = ?
ORDER BY kind ASC, title ASC;

-- name: ListActiveChannelsForGroup :many
SELECT * FROM channels
WHERE academic_year_id = ? AND study_group_id = ? AND is_archived = 0
ORDER BY kind ASC, title ASC;

-- name: ArchiveChannelsExceptYear :exec
UPDATE channels
SET is_archived = 1
WHERE academic_year_id != ? AND is_archived = 0;

-- name: SetChannelLocked :exec
UPDATE channels SET is_locked = ? WHERE id = ?;

-- name: SetChannelArchived :exec
UPDATE channels SET is_archived = ? WHERE id = ?;

-- name: InsertChannelMessage :one
INSERT INTO channel_messages (
  channel_id, sender_user_id, reply_to_id, body, attachment_id,
  target_audience, is_pinned, is_today_banner, banner_date, created_at
)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
RETURNING *;

-- name: GetChannelMessageByID :one
SELECT * FROM channel_messages WHERE id = ?;

-- name: ListChannelMessagesBefore :many
SELECT * FROM channel_messages
WHERE channel_id = ? AND id < ?
ORDER BY id DESC
LIMIT ?;

-- name: ListLatestChannelMessages :many
SELECT * FROM channel_messages
WHERE channel_id = ?
ORDER BY id DESC
LIMIT ?;

-- name: SetChannelMessagePin :exec
UPDATE channel_messages
SET is_pinned = ?, is_today_banner = ?, banner_date = ?
WHERE id = ?;

-- name: ListTodayBannersByGroup :many
SELECT cm.*
FROM channel_messages cm
JOIN channels c ON c.id = cm.channel_id
WHERE c.study_group_id = ?
  AND c.is_archived = 0
  AND cm.is_today_banner = 1
  AND cm.banner_date = ?
  AND cm.is_hidden_by_mod = 0
ORDER BY cm.id DESC;

-- name: HideChannelMessageByMod :exec
UPDATE channel_messages
SET is_hidden_by_mod = 1,
    original_body = COALESCE(original_body, body),
    body = '[Pesan dihapus oleh Guru]',
    hidden_by_user_id = ?
WHERE id = ?;

-- name: UpsertMessageAck :exec
INSERT INTO message_acks (message_id, user_id, acked_at)
VALUES (?, ?, ?)
ON CONFLICT(message_id, user_id) DO NOTHING;

-- name: CountMessageAcks :one
SELECT COUNT(*) FROM message_acks WHERE message_id = ?;

-- name: ListMessageAckUserIDs :many
SELECT user_id FROM message_acks WHERE message_id = ? ORDER BY acked_at ASC;

-- name: UpsertChannelMute :exec
INSERT INTO channel_mutes (channel_id, student_user_id, muted_by_user_id, expires_at, created_at)
VALUES (?, ?, ?, ?, ?)
ON CONFLICT(channel_id, student_user_id) DO UPDATE SET
  muted_by_user_id = excluded.muted_by_user_id,
  expires_at = excluded.expires_at,
  created_at = excluded.created_at;

-- name: GetChannelMute :one
SELECT * FROM channel_mutes WHERE channel_id = ? AND student_user_id = ?;

-- name: DeleteChannelMute :exec
DELETE FROM channel_mutes WHERE channel_id = ? AND student_user_id = ?;
