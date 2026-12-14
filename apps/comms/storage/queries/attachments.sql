-- name: InsertAttachment :one
INSERT INTO attachments (
  id, uploader_user_id, scope_kind, scope_id,
  original_name, stored_name, mime_type, byte_size, sha256, is_quarantined, created_at
)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?)
RETURNING *;

-- name: GetAttachmentByID :one
SELECT * FROM attachments WHERE id = ?;

-- name: ListAttachmentsByScope :many
SELECT * FROM attachments
WHERE scope_kind = ? AND scope_id = ?
ORDER BY created_at ASC;

-- name: SetAttachmentQuarantined :exec
UPDATE attachments SET is_quarantined = ? WHERE id = ?;
