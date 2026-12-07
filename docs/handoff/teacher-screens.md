# Handoff prompt: HadirKu teacher, homeroom and admin screens

Give this whole file to the coding agent as its task. It is written to be self-contained.

---

You are continuing work on **HadirKu**, a per-lesson school attendance app for Indonesian schools (SD to SMA/SMK). Repository: https://github.com/Adri-Bagas/yaaa (fork: https://github.com/HapisHanipudin/yaaa). This is a university OOP final project (UPNVJ), so the Ruby backend's class design matters.

## Start here

1. `git fetch && git checkout feat/teacher-screens`. It branches from `feat/redesign-jadwal` and contains the finished student app.
2. Read these before writing anything:
   - `PRODUCT.md`: users, product rules, principles and accessibility bar.
   - `DESIGN.md` and `.impeccable/design.json`: the visual system called **Papan Jadwal Pelajaran**. Treat them as law for every new screen.
   - `.impeccable/surfaces/apps-frontend-src-routes.md`: the direction contract the student screens were built and reviewed against.
   - `docs/design-directions.md`: why this direction was chosen.
   - `apps/backend/README.md` and `apps/frontend/README.md`.
3. Look at the shipped student screens in `apps/frontend/src/routes/**` and the shared UI in `apps/frontend/src/lib/ui/` before designing. Reuse their components instead of making new ones.

## Stack and conventions

- **Backend:** Ruby 3.4, Roda + Sequel on PostgreSQL, JWT auth (`lib/middleware/authenticate.rb` puts the user id in `env['yaaa.user_id']`). Zeitwerk autoloads `app/controllers`, `app/models`, `app/serializers`, `app/services`, `lib/middleware`, `routes` (`config/loader.rb`). Follow the existing pattern:
  - a route class in `routes/`, mounted in `app.rb` behind `Authenticate`;
  - a controller extending `Controller`;
  - a service object for anything with rules, returning a `Result` struct;
  - Blueprinter serializers.
  Tests are plain Minitest in `apps/backend/test/*_test.rb`, run with `ruby test/<file>`; CI runs every file. Pure logic gets a test; DB-bound services subclass `PostgresTest` (`test/test_helper.rb`) so each test runs in a rolled-back transaction — see `test/attendance_request_test.rb`.
- **Frontend:** SvelteKit SPA (Svelte 5 runes, `ssr = false`) inside Tauri, Tailwind v4. Tokens live in `src/app.css`.
  - API client: `src/lib/api.ts`.
  - Auth helpers: `src/lib/auth.ts` (`requireLogin`, `handleError`, `logout`).
  - Time helpers (Indonesian `07.00` format, `subjectTone`): `src/lib/time.ts`.
  - Status labels and tones: `src/lib/attendance.ts`.
  - UI components: `src/lib/ui/` (`WindowStrip`, `SlideCheckIn`, `StatusMark`, `Segmented`, `TabHeader`, `Icon`), plus `src/lib/PageHeader.svelte` and `src/lib/BottomNav.svelte`.
  - Check with `bun run check`. Run unit tests with `bun test`.
- **Database schema:** `apps/backend/db/migrations/`. Users have roles through `user_roles`; `students`, `teachers` and `staffs` link to `users.user_id`. Study groups (kelas) belong to an academic year. `student_enrollments` holds a status. `schedules` holds study_group, room, subject, teacher, day_of_week, start_time and end_time. `attendances` has a unique (student, schedule, date) and an `attendance_status` enum: present, late, excused, sick, absent. `request_attendances` holds excused/sick requests with status on_review, accepted, rejected or cancelled, plus `closed_by` and `reject_reason`.
- **Attendance rule** (`app/services/attendance_window.rb`, tested): present from T-10 to T; late until T+15; closed until E; late from E to E+10; absent after that, set by `rake attendance:mark_absent`.
- Commit messages use Conventional Commits. UI copy is Bahasa Indonesia: sentence case, no exclamation marks, and short strings without a trailing period.

## The job: design and build four teacher-side areas

Keep the same visual world as the student app:
- the green band header with a text-only bottom nav;
- the timetable column with period numbers (`ke-N`) and 1px rules;
- status shown by shape as well as colour (`StatusMark`), flat surfaces, Lexend, both light and dark themes.

Teachers also work on a laptop in the staff room. The student layout is a single 430px column; for teacher screens at widths of 1024px and up, design a real desktop layout. For example: the timetable column on the left with the selected lesson's roster on the right, or a full-width table. Do not just stretch or center the phone column. Still meet 44px touch targets on phones.

### 1. Subject teacher on a phone, while teaching (guru mapel)
- **Hari ini:** the teacher's own lessons today as a timetable. Each row shows live counts (hadir / terlambat / izin-sakit / belum absen) and the lesson's `WindowStrip`.
- **Lesson roster:** every enrolled student with NIS, name and today's status mark, live while the window is open; "belum absen" is a state of its own. Add a filter by status (`Segmented`).
- **Correct a status:** choose a new status, and a reason is required. Every correction is logged with who, when, from, to and why (PRODUCT.md principle 4). Add a migration for an `attendance_corrections` table, or another append-only log, and show the correction trail on the student row.

### 2. Approving excused/sick requests (on a laptop in the staff room, also usable on a phone)
- A list of `on_review` requests from students in the groups the teacher teaches (or homerooms): student, kelas, kind, date range, reason, and whether proof is attached.
- A detail view that shows the proof file. Add an authorised endpoint that streams the file from `UPLOAD_DIR`, only to teachers of that student's group.
- Approve, or reject with a required reason. Approving writes `excused`/`sick` attendances for that student's lessons on those dates; use upsert, so it never overwrites a present/late record. Set `closed_by` and `closed_at`. `MarkAbsentService` must not mark absent a student who has an accepted request covering the date.
- The student sees the result in Riwayat. Also add a small "Pengajuanmu" list on the student side if it fits the existing screens.

### 3. Homeroom teacher (wali kelas)
- A recap for their own kelas across all subjects: per-student attendance %, alpa count, and who falls under 75%.
- Per-subject and per-date drill-down. Export the recap as CSV for a date range.
- The schema has no homeroom relation yet. Add one (for example `study_groups.homeroom_teacher_id`) through a migration.

### 4. Admin / TU (tata usaha)
- Manage academic years (set the active one), kelas, student enrollment into kelas, subjects, rooms, teachers and weekly schedules; create user accounts and reset passwords.
- These are desktop-first forms and tables, so follow DESIGN.md's list rows and inputs.

## Backend you will need (suggested, adjust as the design requires)
- Expose roles on `GET /api/users/me` (student / teacher / homeroom / admin), and route after login by role (`/beranda` for students; for example `/guru` for teachers).
- `/api/teacher/today`, `/api/teacher/schedules/:id/roster?date=`, `PUT /api/teacher/attendances` (correction with reason), `/api/teacher/requests` with approve and reject, `/api/teacher/requests/:id/file`.
- Homeroom recap and CSV, plus admin CRUD endpoints. Every query is scoped by the teacher's or admin's own rights; return 403 otherwise.
- Service objects with tests for at least: correcting a status (reason required, log written), approving a request (upsert rules, no overwrite of present/late), and authorisation scoping.

## Process
1. **Design first.** Write a short plan per area: screens, what each shows first, states (loading, empty, error, overlong names), and the desktop and phone layout. Keep it to the existing world; do not invent a new look.
2. Build backend services with tests, then the screens.
3. **Verify.**
   - `bun run check` gives 0 errors; all Ruby tests pass; `ruby -c` passes on new files.
   - Render every new screen at 390px and 1440px, in light and dark. Postgres may not run in your environment; if it doesn't, use a small mock API whose data follows the attendance rules.
   - Click through every control.
   - Check that no route overflows at 360px.
4. Commit in logical pieces and push `feat/teacher-screens` to both remotes: `origin` (Adri-Bagas/yaaa) and the fork (HapisHanipudin/yaaa).
5. Report back:
   - what was built and what was not;
   - any schema changes;
   - which checks ran, with their output;
   - anything you could not verify (say so plainly).

## Out of scope / do not
- Do not change the student screens' visual system or the window rule.
- No location verification, notifications or announcements yet.
- No invented data, statistics or claims on any screen.
