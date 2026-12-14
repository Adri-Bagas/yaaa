# Backend guide

`apps/backend` provides device-bound auth, users and roles. This guide describes the rest of the API the frontend needs. The frontend enrolls or verifies an Ed25519 device and then reads `GET /users/me` to route by role. Desktop and mobile builds keep the device key in the app; the local preview needs localhost or HTTPS. If app data is cleared or the user moves to a new device, an admin can reset the registered device.

## 1. What the backend does

HadirKu records per-lesson attendance in a school. There are four kinds of users:

| Role | Who | Main jobs |
|---|---|---|
| `student` | Siswa, has a `students` row | Check in to each lesson, see history and stats, send izin/sakit requests |
| `teacher` | Guru mapel, has a `teachers` row | See own lessons, see the roster live, correct a status with a reason, review requests, see attendance analytics for own classes |
| `homeroom` | Wali kelas: a teacher set as `homeroom_teacher_id` of a group | Recap of their kelas, CSV export, attendance analytics for their class |
| `admin` | TU with the `admin` role | Manage years, kelas, enrollments, subjects, rooms, schedules and accounts; see school-wide attendance |
| `staff` | TU with the `staff` role | Manage the school data an admin manages, except accounts: students, teachers, staffs, years, kelas, subjects, rooms and schedules; see school-wide attendance |

Staff accounts stay out of `/admin/accounts`; only an `admin` may create, reset,
deactivate or reset the device of a login account. The generic `/users` CRUD
and `/roles` routes are not mounted, so a student or staff JWT cannot list
every user.

One user can have several roles (a teacher who is also wali). Roles come from data, not from a single column: compute them per request.

## 2. Rules the API must enforce

The frontend shows these rules but never decides them. The server clock is the only clock.

### Attendance window (check-in)

For a lesson starting at T and ending at E, on a day it runs:

| Time | Check-in result |
|---|---|
| T-10 min to T | `present` |
| after T to T+15 | `late` |
| after T+15 to before E | refused (window `closed`) |
| E to E+10 | `late` |
| after E+10 | refused; a scheduled job marks students with no record `absent` |

Window state for the UI is `upcoming` (before T-10), `open`, `closed` or `over` (after E+10). Past dates are `over` and future dates are `upcoming`.

Check-in is refused when: the user is not a student, the student is not enrolled in the lesson's group, the lesson does not run today, the window gives no status, or a record already exists. Put a **unique constraint on (student_id, schedule_id, attendance_date)** and let the database reject duplicates. This also covers two taps at once.

### Location check (optional per room)

A room with a location (`latitude`, `longitude`, `radius` in metres, default 50) only accepts check-ins from inside that radius. The check-in body then carries `latitude`, `longitude` and `accuracy` (metres) from the phone's GPS.

- No position sent: refuse with "Aktifkan lokasi untuk absen di ruang ini".
- `accuracy` above 100 m: refuse and ask the student to try again.
- Pass when `haversine(room, phone) - accuracy <= radius`. Otherwise refuse and say how far outside the student is.
- Rooms without a location skip the check. `GET /schedules/today` returns `needs_location: true` for lessons in a room with a location, so the app reads GPS only then.

Check the window first, then the location. A student who cannot pass the location check (GPS broken) is handled by the teacher's correction.

### Mark absent (scheduled job)

Run it every few minutes (`rake attendance:mark_absent` from cron). For each lesson today whose window is over, insert `absent` for every enrolled student with no record (`INSERT ... ON CONFLICT DO NOTHING`), and skip students who have an **accepted** request covering today. A soft-deleted row does not block the insert, because the unique index only covers active rows.

The task is `Attendances::MarkAbsentService` with the rules in `lib/absence_plan.rb`. Give it a date to backfill a missed day (`bundle exec rake "attendance:mark_absent[2026-12-09]"`); with no argument it uses today.

```cron
*/5 * * * * cd /srv/yaaa/apps/backend && TZ=Asia/Jakarta bundle exec rake attendance:mark_absent >> log/attendance.log 2>&1
```

The cron must run in the same timezone as the app, because the window is built from the server clock.

### Corrections (teacher)

- Only the lesson's own teacher or the wali of its group may correct.
- `reason` is required, at most 500 characters. Refuse a future date, a date the lesson does not run, a student not enrolled, and a status equal to the current one.
- With no record yet, create one. Otherwise update it.
- Every change writes one row to `attendance_corrections` with who, when, from (null when there was no record), to and why. That table is **append-only**: enforce it with a database trigger that raises on UPDATE and DELETE.
- Lock the attendance row (`SELECT ... FOR UPDATE`) inside a transaction. If a check-in lands at the same moment, answer 409.

### Excused/sick requests

- A student sends kind (`excused`/`sick`), start date, end date (defaults to the start date, not before it), a reason (required) and an optional proof file: PDF, JPG or PNG, up to 5 MB. Store the file under `UPLOAD_DIR` with a random name. New requests are `on_review`.
- Any teacher of the student's current group, or its wali, may review.
- **Approve.** For each lesson of the group on each requested date:
  - no record yet: insert `excused`/`sick`, linked to the request;
  - `absent`: overwrite it and log a correction;
  - `present`, `late`, `excused` or `sick`: keep it.

  Then set `status = accepted`, `closed_by` and `closed_at`. Return how many records were `written` and `kept`.
- **Reject.** A reason is required. Set `status = rejected`, `reject_reason`, `closed_by` and `closed_at`.
- Lock the request row. A request that is no longer `on_review` answers 409.
- **Proof file.** Stream it only to reviewers. Build the path from `File.basename` of the stored name, so a crafted value cannot leave `UPLOAD_DIR`. Send `cache-control: private, no-store` and `x-content-type-options: nosniff`.

### Homeroom recap

- `percent = round((present + late) * 100 / recorded meetings)`, or null when there are none. The same rule appears on the student's stats screen.
- A student is under threshold when the percent is not null and below **75**.
- The default range runs from the semester start (1 July or 1 January) to today. Refuse `to < from` and ranges over a year.
- The CSV is UTF-8 with a BOM, so Excel reads names correctly.

### School-wide attendance

- `GET /api/admin/attendance-recap` uses the active academic year and returns the overall rate, one row per class and one row per subject. `study_group_id` and `subject_id` filter the totals and breakdowns.
- The rate uses recorded rows only and the same `(present + late) / total` rule as the homeroom recap; a class or subject with no recorded meeting has a null percent.
- Only active enrollments are counted, so a transferred student's old attendance does not inflate the current class. Both admin and staff may read it.
- The admin/teacher profile pages include each student's or class's attendance, with the same 75% threshold. Class and subject detail pages use `GET /api/admin/study-groups/:id` and `GET /api/admin/subjects/:id` for the same recap plus their students, schedules and teachers.
- `GET /api/teacher/attendance-recap` returns the same overall / per-class / per-subject shape scoped to the caller: the classes they teach and the classes they are wali of. In a taught class only their own lessons count; in a homeroom class every subject counts, because the wali already owns that recap. Filters are limited to that scope, so another class or subject answers 404.

### Admin

- Exactly one academic year is active. Switch it in one transaction.
- Group names are unique per academic year. Grade is 1 to 12.
- One enrollment per student per academic year, so enrolling again moves the student.
- A schedule may not overlap another lesson of the **same group or the same teacher** on the same day. Ranges are `[start, end)`, so back-to-back lessons are fine.
- Delete is soft (`deleted_at`) everywhere. Refuse to delete a subject or room while a live schedule uses it.
- Creating an account inserts the user, the role and the profile row (student, teacher or staff) in one transaction. The password is at least 8 characters and stored with BCrypt.
- An admin cannot deactivate their own account.

## 3. Watch out for

- **`day_of_week` has two conventions in the API.** Student and teacher endpoints send `0 Minggu .. 6 Sabtu` (JavaScript `getDay`). Admin schedule endpoints send and accept `1 Senin .. 7 Minggu`. Store one form and convert at the edge; `day % 7` maps 7 to 0.
- **Times.** Send `start_time`/`end_time` as `HH:MM`. Admin input accepts `07.00` or `07:00`. Send timestamps with the server offset (`+07:00`), never bare UTC: the app shows the server's wall clock.
- **Period number (`ke-N`).** This is the lesson's position among its group's lessons that day, ordered by start time and counted from 1.
- **Counts.** `none` means the student has no record yet ("belum absen"). It is its own state, not `absent`.
- **Error responses.** The backend sends snake_case codes (`{"errors":["..."]}` or `{"error":"..."}`); the frontend translates them to Indonesian in one dictionary. Do not put user-facing English in raw Sequel validation messages.
- **CORS.** In development the frontend runs on another origin (Vite, or Tauri). Allow `Authorization` and `Content-Type` headers. The original `config.ru` already used `rack-cors` for this.

## 4. Data model

The existing migrations were written before this guide; they are in git history (`git show d90e497:apps/backend/db/migrations`). Tables used:

| Table | Key columns |
|---|---|
| `users` | name, email (unique), password_hash, is_active, last_login_at, soft delete |
| `roles`, `user_roles` | `admin`, `staff`, `teacher`, `student`; unique (user_id, role_id) |
| `students` | national_student_id (NISN, unique), local_student_id (NIS, unique), name, cohort_year, user_id |
| `teachers` | employee_number (unique), name, work_email, user_id |
| `staffs` | employee_number, name, user_id (TU) |
| `academic_years` | year `2026/2027`, is_active |
| `study_groups` | name, grade_level, academic_year_id, **homeroom_teacher_id**; unique (name, academic_year_id) |
| `student_enrollments` | student_id, study_group_id, academic_year_id, status enum (active, retained, promoted, graduated); unique (student_id, academic_year_id) |
| `venues`, `rooms` | building and room; a room's optional location and radius drive the location check |
| `subjects` | name, grade_level |
| `schedules` | study_group, room, subject, teacher, day_of_week, start_time, end_time; check start < end |
| `attendances` | student, schedule, attendance_date, check_in_time, status enum (present, late, excused, sick, absent), status_notes, request_attendance_id; **unique (student, schedule, date)** |
| `request_attendances` | student, start_date, end_date, request_status (excused/sick), request_reason, file_url, status enum (on_review, accepted, rejected, cancelled), reject_reason, closed_by, closed_at |
| `attendance_corrections` | attendance_id, from_status (nullable), to_status, reason (not blank), corrected_by, request_attendance_id, created_at; **append-only trigger** |

## 5. Suggested structure (OOP)

This is an OOP course, so the class design is part of the grade. One layout that keeps each class small and testable:

```
apps/backend/
├── config.ru, app.rb        Rack entry; Roda tree mounts one route class per area under /api
├── config/                  database.rb, loader.rb (Zeitwerk), puma.rb
├── routes/                  AuthRoutes, ScheduleRoutes, TeacherRoutes, HomeroomRoutes, AdminRoutes ...
├── lib/middleware/          Authenticate: decodes the JWT, puts the user id in env
├── app/controllers/         Thin: parse input, ask a service, render JSON or an error
├── app/services/            One class per use case, each returning a result object
├── app/models/              Sequel::Model per table, with small query helpers
├── app/serializers/         Turn models into the JSON shapes the API returns
├── db/migrations/, db/seeds.rb
└── test/                    Minitest
```

Classes worth having:

- **`AttendanceWindow`** is a pure value object for the window table above: `status_at(time)` and `state_at(time)`. It is the easiest thing to unit test, so test it first.
- **`AccessScope`**: built once per request from the user id. It answers `admin?`, `teacher?`, `homeroom_of?(group)`, `manages_schedule?(schedule)` and `reviews_group?(group)`, and lists the roles for `/users/me`. Every teacher, homeroom and admin endpoint asks it and answers 403 when it says no. Testing it is plain object construction.
- **Services**, one per use case:
  - `CheckInService`, `CorrectAttendanceService`, `CreateAttendanceRequestService`, `ReviewAttendanceRequestService` (approve and reject);
  - `MarkAbsentService`, `SaveScheduleService`, `CreateAccountService`, `ResetPasswordService`;
  - `AttendanceRecap`, which does the pure tally arithmetic.
- **`ServiceResult`**: `ok(value)` or `fail(code, message)`. The code maps to HTTP status: `invalid` 422, `forbidden` 403, `not_found` 404, `conflict` 409. A base `Controller#render_result` does that mapping once.
- Keep pure decisions apart from database calls so they can be tested without Postgres. For example, the approve rule can be a pure `plan(lessons, existing)` that returns `insert`, `overwrite` and `keep` lists.

## 6. Build order

Each step unlocks screens you can click through:

1. Run migrations and seed data, then verify device enrollment, challenge login and role routing.
2. `AttendanceWindow` with tests, then `GET /schedules/today` and `POST /attendances`. This unlocks Beranda and check-in.
3. `GET /schedules`, `/schedules/:id` and `/attendances`. This unlocks Kelas, Riwayat and Statistik.
4. `/attendance-requests`. This unlocks Izin and Pengajuanmu.
5. `/teacher/today`, the roster, and `PUT /teacher/attendances`. This unlocks the Guru screens.
6. `/teacher/requests` with file, approve and reject.
7. `/homeroom/*`.
8. `/admin/*`. The admin CRUD handoff is split in two: [part 1](handoff/admin-crud-1-people.md) and [part 2](handoff/admin-crud-2-timetable.md).
9. The Dockerfile and CI (see [workflow.md](workflow.md)). The mark-absent task already exists (`rake attendance:mark_absent`).

A seed with one school is worth writing early. Include a TU account, a teacher who is also wali, a kelas with a few students, a week of lessons, and one lesson that opens a few minutes after seeding, so the live screens have something to show.

## 7. Tests to have

These are plain Minitest files, one per class, run with `ruby test/<file>_test.rb`:

- **`AttendanceWindow`**: every boundary in the table (T-10, T, T+15, E, E+10).
- **`AccessScope`**: a teacher of another group gets 403; the wali may see a lesson they do not teach.
- **`CorrectAttendanceService`**: the reason is required, a correction row is written, and an unchanged status is refused.
- **`ReviewAttendanceRequestService.plan`**: it never overwrites present or late.
- **`SaveScheduleService.overlap?`**: back-to-back lessons are allowed.
- **`AttendanceRecap`**: percent and threshold.

DB-bound services are tested against the test database: subclass `PostgresTest` from `test/test_helper.rb` so each test runs in a rolled-back transaction. Reserve small fakes for pure serializers and value objects.

## 8. Environment

| Variable | Purpose |
|---|---|
| `DATABASE_URL` | e.g. `postgres://yaaa_app:kucingTikus123@localhost:5432/yaaa_db` (matches `docker-compose.yaml`) |
| `JWT_SECRET` | HS256 signing key; tokens last 7 days, payload `{ sub: user_id, exp }` |
| `PORT` | default 3000; the frontend expects `http://localhost:3000/api` unless `VITE_API_URL` is set |
| `UPLOAD_DIR` | where proof files go; default `apps/backend/storage/uploads` (gitignored) |
| `RACK_ENV` | development / production |

The root `package.json` scripts already start `apps/backend` with `bundle exec puma -C config/puma.rb`, so keep that entry point.
