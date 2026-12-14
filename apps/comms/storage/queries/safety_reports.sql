-- name: CreateSafetyReport :one
INSERT INTO safety_reports (
  target_kind, target_message_id, reporter_user_id, reported_user_id,
  category, note, snapshot_json, route_scope, status, created_at
)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'open', ?)
RETURNING *;

-- name: GetSafetyReportByID :one
SELECT * FROM safety_reports WHERE id = ?;

-- name: ListOpenSafetyReportsByRoute :many
SELECT * FROM safety_reports
WHERE route_scope = ? AND status = 'open'
ORDER BY created_at DESC
LIMIT ?;

-- name: ListAllOpenSafetyReports :many
SELECT * FROM safety_reports
WHERE status = 'open'
ORDER BY created_at DESC
LIMIT ?;

-- name: ResolveSafetyReport :exec
UPDATE safety_reports
SET status = ?, resolved_by_user_id = ?, resolution_note = ?, resolved_at = ?
WHERE id = ?;
