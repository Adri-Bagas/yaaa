-- name: UpsertAcademicYear :exec
INSERT INTO dir_academic_years (id, year_label, is_active, synced_at)
VALUES (?, ?, ?, ?)
ON CONFLICT(id) DO UPDATE SET
  year_label = excluded.year_label,
  is_active = excluded.is_active,
  synced_at = excluded.synced_at;

-- name: GetActiveAcademicYear :one
SELECT id, year_label, is_active, synced_at
FROM dir_academic_years
WHERE is_active = 1
LIMIT 1;

-- name: DeactivateOtherAcademicYears :exec
UPDATE dir_academic_years
SET is_active = 0
WHERE id != ?;

-- name: UpsertUser :exec
INSERT INTO dir_users (user_id, name, roles_json, student_id, teacher_id, is_active, synced_at)
VALUES (?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(user_id) DO UPDATE SET
  name = excluded.name,
  roles_json = excluded.roles_json,
  student_id = excluded.student_id,
  teacher_id = excluded.teacher_id,
  is_active = excluded.is_active,
  synced_at = excluded.synced_at;

-- name: GetUserByID :one
SELECT user_id, name, roles_json, student_id, teacher_id, is_active, synced_at
FROM dir_users
WHERE user_id = ?;

-- name: SetUserActive :exec
UPDATE dir_users
SET is_active = ?, synced_at = ?
WHERE user_id = ?;

-- name: ListAdminUserIDs :many
SELECT user_id
FROM dir_users
WHERE is_active = 1
  AND (roles_json LIKE '%"admin"%' OR roles_json LIKE '%"staff"%');

-- name: UpsertStudyGroup :exec
INSERT INTO dir_study_groups (id, academic_year_id, name, grade_level, homeroom_teacher_id, is_deleted, synced_at)
VALUES (?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(id) DO UPDATE SET
  academic_year_id = excluded.academic_year_id,
  name = excluded.name,
  grade_level = excluded.grade_level,
  homeroom_teacher_id = excluded.homeroom_teacher_id,
  is_deleted = excluded.is_deleted,
  synced_at = excluded.synced_at;

-- name: GetStudyGroupByID :one
SELECT id, academic_year_id, name, grade_level, homeroom_teacher_id, is_deleted, synced_at
FROM dir_study_groups
WHERE id = ?;

-- name: ListActiveStudyGroupsByYear :many
SELECT id, academic_year_id, name, grade_level, homeroom_teacher_id, is_deleted, synced_at
FROM dir_study_groups
WHERE academic_year_id = ? AND is_deleted = 0
ORDER BY grade_level ASC, name ASC;

-- name: ListHomeroomGroupIDsByTeacher :many
SELECT id
FROM dir_study_groups
WHERE academic_year_id = ? AND homeroom_teacher_id = ? AND is_deleted = 0;

-- name: UpsertEnrollment :exec
INSERT INTO dir_enrollments (id, student_id, study_group_id, academic_year_id, status, synced_at)
VALUES (?, ?, ?, ?, ?, ?)
ON CONFLICT(id) DO UPDATE SET
  student_id = excluded.student_id,
  study_group_id = excluded.study_group_id,
  academic_year_id = excluded.academic_year_id,
  status = excluded.status,
  synced_at = excluded.synced_at;

-- name: GetActiveEnrollmentByStudent :one
SELECT id, student_id, study_group_id, academic_year_id, status, synced_at
FROM dir_enrollments
WHERE student_id = ? AND academic_year_id = ? AND status = 'active'
LIMIT 1;

-- name: ListActiveStudentUserIDsByGroup :many
SELECT u.user_id
FROM dir_enrollments e
JOIN dir_users u ON u.student_id = e.student_id
WHERE e.study_group_id = ? AND e.academic_year_id = ? AND e.status = 'active' AND u.is_active = 1;

-- name: UpsertSchedule :exec
INSERT INTO dir_schedules (id, study_group_id, subject_id, subject_name, teacher_id, day_of_week, start_time, end_time, is_deleted, synced_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(id) DO UPDATE SET
  study_group_id = excluded.study_group_id,
  subject_id = excluded.subject_id,
  subject_name = excluded.subject_name,
  teacher_id = excluded.teacher_id,
  day_of_week = excluded.day_of_week,
  start_time = excluded.start_time,
  end_time = excluded.end_time,
  is_deleted = excluded.is_deleted,
  synced_at = excluded.synced_at;

-- name: GetScheduleByID :one
SELECT id, study_group_id, subject_id, subject_name, teacher_id, day_of_week, start_time, end_time, is_deleted, synced_at
FROM dir_schedules
WHERE id = ?;

-- name: ListActiveSchedulesByGroup :many
SELECT id, study_group_id, subject_id, subject_name, teacher_id, day_of_week, start_time, end_time, is_deleted, synced_at
FROM dir_schedules
WHERE study_group_id = ? AND is_deleted = 0
ORDER BY day_of_week ASC, start_time ASC;

-- name: ListTaughtGroupIDsByTeacher :many
SELECT DISTINCT s.study_group_id
FROM dir_schedules s
JOIN dir_study_groups g ON g.id = s.study_group_id
WHERE s.teacher_id = ? AND s.is_deleted = 0 AND g.academic_year_id = ? AND g.is_deleted = 0;

-- name: ListTeacherUserIDsByGroup :many
SELECT DISTINCT u.user_id
FROM dir_schedules s
JOIN dir_users u ON u.teacher_id = s.teacher_id
WHERE s.study_group_id = ? AND s.is_deleted = 0 AND u.is_active = 1;

-- name: ListActiveGroupSubjectPairsByYear :many
SELECT DISTINCT s.study_group_id, s.subject_id, s.subject_name, g.name AS study_group_name
FROM dir_schedules s
JOIN dir_study_groups g ON g.id = s.study_group_id
WHERE g.academic_year_id = ? AND g.is_deleted = 0 AND s.is_deleted = 0
ORDER BY g.name ASC, s.subject_name ASC;
