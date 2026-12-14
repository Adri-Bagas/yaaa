-- name: CreateLeaveRequestThread :one
INSERT INTO threads (
  kind, academic_year_id, student_user_id, study_group_id, ref_request_id, status, created_at
)
VALUES ('leave_request', ?, ?, ?, ?, 'open', ?)
RETURNING *;

-- name: CreateLessonInquiryThread :one
INSERT INTO threads (
  kind, academic_year_id, student_user_id, study_group_id,
  ref_schedule_id, lesson_date, reason_category, status, created_at
)
VALUES ('lesson_inquiry', ?, ?, ?, ?, ?, ?, 'open', ?)
RETURNING *;

-- name: GetThreadByID :one
SELECT * FROM threads WHERE id = ?;

-- name: GetThreadByLeaveRequestID :one
SELECT * FROM threads
WHERE kind = 'leave_request' AND ref_request_id = ?
LIMIT 1;

-- name: GetLessonInquiryBySlot :one
SELECT * FROM threads
WHERE kind = 'lesson_inquiry' AND student_user_id = ? AND ref_schedule_id = ? AND lesson_date = ?
LIMIT 1;

-- name: ListThreadsByStudent :many
SELECT * FROM threads
WHERE student_user_id = ? AND academic_year_id = ?
ORDER BY id DESC
LIMIT ?;

-- name: ListThreadsByGroup :many
SELECT * FROM threads
WHERE study_group_id = ? AND academic_year_id = ?
ORDER BY id DESC
LIMIT ?;

-- name: ListOpenThreadsByYear :many
SELECT * FROM threads
WHERE academic_year_id = ? AND status IN ('open', 'needs_clarification')
ORDER BY id ASC;

-- name: UpdateThreadStatus :exec
UPDATE threads SET status = ? WHERE id = ?;

-- name: LockThread :exec
UPDATE threads
SET status = ?, closed_by_user_id = ?, locked_at = ?
WHERE id = ?;

-- name: ArchiveOpenThreadsForYear :exec
UPDATE threads
SET status = 'archived', locked_at = ?
WHERE academic_year_id = ? AND status IN ('open', 'needs_clarification');

-- name: InsertThreadMessage :one
INSERT INTO thread_messages (thread_id, sender_user_id, is_system_event, body, attachment_id, created_at)
VALUES (?, ?, ?, ?, ?, ?)
RETURNING *;

-- name: GetThreadMessageByID :one
SELECT * FROM thread_messages WHERE id = ?;

-- name: ListThreadMessages :many
SELECT * FROM thread_messages
WHERE thread_id = ?
ORDER BY id ASC;
