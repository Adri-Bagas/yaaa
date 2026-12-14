-- HadirKu Comms SQLite Schema (v1)

CREATE TABLE IF NOT EXISTS schema_migrations (
  version INTEGER PRIMARY KEY,
  applied_at TEXT NOT NULL
);

-- =====================================================================
-- 1. Directory Projections (synced read-only from apps/backend Ruby)
-- =====================================================================

CREATE TABLE IF NOT EXISTS dir_academic_years (
  id INTEGER PRIMARY KEY,
  year_label TEXT NOT NULL,
  is_active INTEGER NOT NULL DEFAULT 0,
  synced_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS dir_users (
  user_id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  roles_json TEXT NOT NULL DEFAULT '[]',
  student_id INTEGER,
  teacher_id INTEGER,
  is_active INTEGER NOT NULL DEFAULT 1,
  synced_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS dir_study_groups (
  id INTEGER PRIMARY KEY,
  academic_year_id INTEGER NOT NULL,
  name TEXT NOT NULL,
  grade_level INTEGER NOT NULL,
  homeroom_teacher_id INTEGER,
  is_deleted INTEGER NOT NULL DEFAULT 0,
  synced_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_dir_study_groups_year ON dir_study_groups (academic_year_id, is_deleted);
CREATE INDEX IF NOT EXISTS idx_dir_study_groups_homeroom ON dir_study_groups (homeroom_teacher_id);

CREATE TABLE IF NOT EXISTS dir_enrollments (
  id INTEGER PRIMARY KEY,
  student_id INTEGER NOT NULL,
  study_group_id INTEGER NOT NULL,
  academic_year_id INTEGER NOT NULL,
  status TEXT NOT NULL,
  synced_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_dir_enrollments_group ON dir_enrollments (study_group_id, academic_year_id, status);
CREATE INDEX IF NOT EXISTS idx_dir_enrollments_student ON dir_enrollments (student_id, academic_year_id, status);

CREATE TABLE IF NOT EXISTS dir_schedules (
  id INTEGER PRIMARY KEY,
  study_group_id INTEGER NOT NULL,
  subject_id INTEGER NOT NULL,
  subject_name TEXT NOT NULL,
  teacher_id INTEGER NOT NULL,
  day_of_week INTEGER NOT NULL,
  start_time TEXT NOT NULL,
  end_time TEXT NOT NULL,
  is_deleted INTEGER NOT NULL DEFAULT 0,
  synced_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_dir_schedules_group_subj ON dir_schedules (study_group_id, subject_id, is_deleted);
CREATE INDEX IF NOT EXISTS idx_dir_schedules_teacher ON dir_schedules (teacher_id, is_deleted);

-- =====================================================================
-- 2. Attachments (UUID-identified local file store)
-- =====================================================================

CREATE TABLE IF NOT EXISTS attachments (
  id TEXT PRIMARY KEY,
  uploader_user_id INTEGER NOT NULL,
  scope_kind TEXT NOT NULL CHECK (scope_kind IN ('leave_request', 'lesson_inquiry', 'channel')),
  scope_id INTEGER NOT NULL,
  original_name TEXT NOT NULL,
  stored_name TEXT NOT NULL,
  mime_type TEXT NOT NULL,
  byte_size INTEGER NOT NULL,
  sha256 TEXT NOT NULL,
  is_quarantined INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_attachments_scope ON attachments (scope_kind, scope_id);

-- =====================================================================
-- 3. Pillar 2: School Noticeboard, Homeroom & Subject Channels
-- =====================================================================

CREATE TABLE IF NOT EXISTS channels (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL CHECK (kind IN ('school_announcement', 'homeroom', 'subject')),
  academic_year_id INTEGER NOT NULL,
  study_group_id INTEGER,
  subject_id INTEGER,
  title TEXT NOT NULL,
  is_locked INTEGER NOT NULL DEFAULT 0,
  is_archived INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_channels_school
  ON channels (kind, academic_year_id) WHERE kind = 'school_announcement';
CREATE UNIQUE INDEX IF NOT EXISTS uq_channels_homeroom
  ON channels (kind, academic_year_id, study_group_id) WHERE kind = 'homeroom';
CREATE UNIQUE INDEX IF NOT EXISTS uq_channels_subject
  ON channels (kind, academic_year_id, study_group_id, subject_id) WHERE kind = 'subject';

CREATE TABLE IF NOT EXISTS channel_messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  channel_id INTEGER NOT NULL REFERENCES channels(id) ON DELETE CASCADE,
  sender_user_id INTEGER NOT NULL,
  reply_to_id INTEGER REFERENCES channel_messages(id),
  body TEXT NOT NULL,
  attachment_id TEXT REFERENCES attachments(id),
  target_audience TEXT,
  is_pinned INTEGER NOT NULL DEFAULT 0,
  is_today_banner INTEGER NOT NULL DEFAULT 0,
  banner_date TEXT,
  is_hidden_by_mod INTEGER NOT NULL DEFAULT 0,
  original_body TEXT,
  hidden_by_user_id INTEGER,
  edited_at TEXT,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_channel_messages_chan_id ON channel_messages (channel_id, id DESC);
CREATE INDEX IF NOT EXISTS idx_channel_messages_banner ON channel_messages (channel_id, is_today_banner, banner_date);

CREATE TABLE IF NOT EXISTS message_acks (
  message_id INTEGER NOT NULL REFERENCES channel_messages(id) ON DELETE CASCADE,
  user_id INTEGER NOT NULL,
  acked_at TEXT NOT NULL,
  PRIMARY KEY (message_id, user_id)
);

CREATE TABLE IF NOT EXISTS channel_mutes (
  channel_id INTEGER NOT NULL REFERENCES channels(id) ON DELETE CASCADE,
  student_user_id INTEGER NOT NULL,
  muted_by_user_id INTEGER NOT NULL,
  expires_at TEXT,
  created_at TEXT NOT NULL,
  PRIMARY KEY (channel_id, student_user_id)
);

-- =====================================================================
-- 4. Pillar 1: Contextual Attendance Threads (Leave & Lesson Inquiry)
-- =====================================================================

CREATE TABLE IF NOT EXISTS threads (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL CHECK (kind IN ('leave_request', 'lesson_inquiry')),
  academic_year_id INTEGER NOT NULL,
  student_user_id INTEGER NOT NULL,
  study_group_id INTEGER NOT NULL,
  ref_request_id INTEGER,
  ref_schedule_id INTEGER,
  lesson_date TEXT,
  reason_category TEXT,
  status TEXT NOT NULL CHECK (status IN ('open', 'needs_clarification', 'resolved_changed', 'resolved_unchanged', 'accepted', 'rejected', 'cancelled', 'archived')),
  closed_by_user_id INTEGER,
  locked_at TEXT,
  created_at TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_threads_leave_request
  ON threads (ref_request_id) WHERE kind = 'leave_request' AND ref_request_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_threads_lesson_inquiry
  ON threads (student_user_id, ref_schedule_id, lesson_date) WHERE kind = 'lesson_inquiry';
CREATE INDEX IF NOT EXISTS idx_threads_group_status ON threads (study_group_id, status);

CREATE TABLE IF NOT EXISTS thread_messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  thread_id INTEGER NOT NULL REFERENCES threads(id) ON DELETE CASCADE,
  sender_user_id INTEGER NOT NULL,
  is_system_event INTEGER NOT NULL DEFAULT 0,
  body TEXT NOT NULL,
  attachment_id TEXT REFERENCES attachments(id),
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_thread_messages_tid ON thread_messages (thread_id, id ASC);

-- =====================================================================
-- 5. Safeguarding & Safety Reports
-- =====================================================================

CREATE TABLE IF NOT EXISTS safety_reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  target_kind TEXT NOT NULL CHECK (target_kind IN ('channel_message', 'thread_message')),
  target_message_id INTEGER NOT NULL,
  reporter_user_id INTEGER NOT NULL,
  reported_user_id INTEGER NOT NULL,
  category TEXT NOT NULL,
  note TEXT,
  snapshot_json TEXT NOT NULL,
  route_scope TEXT NOT NULL CHECK (route_scope IN ('homeroom_staff', 'admin_only')),
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'action_taken', 'dismissed')),
  resolved_by_user_id INTEGER,
  resolution_note TEXT,
  resolved_at TEXT,
  created_at TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_safety_reports_once
  ON safety_reports (target_kind, target_message_id, reporter_user_id);
CREATE INDEX IF NOT EXISTS idx_safety_reports_route_status
  ON safety_reports (route_scope, status, created_at DESC);

-- =====================================================================
-- 6. Notifications, Read Cursors & Preferences
-- =====================================================================

CREATE TABLE IF NOT EXISTS notifications (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  tier INTEGER NOT NULL CHECK (tier IN (1, 2, 3)),
  kind TEXT NOT NULL,
  ref_type TEXT NOT NULL,
  ref_id INTEGER NOT NULL,
  title TEXT NOT NULL,
  safe_preview TEXT NOT NULL,
  is_read INTEGER NOT NULL DEFAULT 0,
  read_at TEXT,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_notifications_user_unread ON notifications (user_id, is_read, id DESC);

CREATE TABLE IF NOT EXISTS read_cursors (
  user_id INTEGER NOT NULL,
  scope_type TEXT NOT NULL CHECK (scope_type IN ('channel', 'thread')),
  scope_id INTEGER NOT NULL,
  last_read_id INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, scope_type, scope_id)
);

CREATE TABLE IF NOT EXISTS user_notification_prefs (
  user_id INTEGER PRIMARY KEY,
  quiet_enabled INTEGER NOT NULL DEFAULT 0,
  quiet_start TEXT NOT NULL DEFAULT '16:00',
  quiet_end TEXT NOT NULL DEFAULT '06:30',
  teaching_dnd INTEGER NOT NULL DEFAULT 0,
  muted_channel_ids_json TEXT NOT NULL DEFAULT '[]',
  updated_at TEXT NOT NULL
);
