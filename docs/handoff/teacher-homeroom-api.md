# Teacher, review and homeroom API — implementation plan

Status: **teacher/homeroom API implemented on this branch; the mark-absent job lives
on `feat/be/mark-absent-job` (stacked here).** Branch `feat/teacher-homeroom-api`, off
`main` at `ada78cb`. Steps 1–7 below are built and the suite is green; the admin
timetable part 2 stays out of scope.

The frontend for these screens is already merged (`apps/frontend/src/routes/guru/**`,
`.../wali/**`). When this plan was written every endpoint it calls was missing from
the backend and the screens failed with 404; this branch now builds exactly that
backend.

## Scope

| In | Out |
|---|---|
| `GET /api/teacher/today` | Admin timetable part 2 (`/api/admin/subjects`, `/rooms`, `/schedules`) — skipped; `/admin/mapel`, `/admin/ruang`, `/admin/jadwal` stay 404 |
| `GET /api/teacher/schedules/:id/roster` | `rake attendance:mark_absent` (build-order step 9; now built on `feat/be/mark-absent-job`) |
| `PUT /api/teacher/attendances` | New migrations — none are needed |
| `GET /api/teacher/requests`, `/:id`, `/:id/file` | Frontend changes |
| `POST /api/teacher/requests/:id/approve`, `/reject` | Notifications, announcements |
| `GET /api/homeroom/groups`, `/:id/recap`, `/recap.csv`, `/:id/days/:date` | |

Admin part 1 endpoints (academic years, classes, students, teachers, accounts)
already exist; the admin screen gap is only subjects/rooms/schedules.

## What `main` already gives us

- `Helpers::AccessScope` resolves roles, the teacher, the student and homeroom
  groups (`lib/helpers/access_scope.rb`).
- `GET /api/users/me` already returns `roles`, `teacher.homeroom_groups` and
  `student.study_group` (`MeSerializer`).
- `attendance_corrections` table, append-only trigger, model and `AttendanceCorrection`.
- `study_groups.homeroom_teacher_id` and the `homeroom_teacher` association.
- `attendances` unique `(student_id, schedule_id, attendance_date)`, `status_notes`,
  `request_attendance_id`.
- `request_attendances` with `request_status` = workflow (`on_review|accepted|rejected|cancelled`)
  and `status` = the requested attendance state (`excused|sick`).
- `AttendanceWindow`, `AttendanceStats`, `Schedule.active`, `Attendance.active`,
  `StudentEnrollment.active`, `RequestAttendance.active`, `AttendanceRequestSerializer`.

## Conventions this branch follows

- Route class per area in `routes/`, mounted in `app.rb` under `r.on 'teacher'`
  and `r.on 'homeroom'`.
- Thin controller: `authorize!`, call one service, render.
- One service per action, subclassing `Service`, returning `success(data, status:)`
  or `failure(code, status:)`.
- Rules that are arithmetic and database-free live in `lib/` as plain classes with
  their own tests (`AttendanceWindow`, `AttendanceStats`, `Geofence` are the model).
- Blueprinter serializers under `app/serializers/`.
- DB-backed tests subclass `PostgresTest`; pure tests subclass `Minitest::Test`.

## API contracts

Shapes below match `apps/frontend/src/lib/teacher.ts` field for field. Error bodies
are the existing `{ "errors": [...] }` form from `Controller#render_service`.

### GET /api/teacher/today?date=YYYY-MM-DD

Teacher's own lessons on a date (default today). `403` without a teacher profile.
`422` for a future date.

```json
{
  "date": "2026-12-09",
  "now": "2026-12-09T07:32:00+07:00",
  "lessons": [{
    "id": 12, "subject": "Matematika", "study_group": "7A", "study_group_id": 3,
    "room": "R. 12", "teacher": "Budi Santoso", "day_of_week": 3,
    "start_time": "07:00", "end_time": "07:40", "period": 1,
    "date": "2026-12-09", "window": "open",
    "counts": { "total": 32, "present": 18, "late": 2, "excused": 1, "sick": 0, "absent": 3, "none": 8 }
  }]
}
```

`day_of_week` is normalised to `0..6` (Sunday `0`) the way the shipped student API
speaks. `period` is `ke-N` inside the group's own day and `null` when the schedule
does not run that day. `counts` counts enrolled students by their attendance row for
that schedule and date; no row means `none`.

### GET /api/teacher/schedules/:id/roster?date=YYYY-MM-DD

```json
{
  "lesson": { "...": "same Lesson shape, with counts" },
  "now": "2026-12-09T07:32:00+07:00",
  "students": [{
    "id": 41, "nis": "2210", "name": "Siti Aminah",
    "attendance": { "id": 900, "status": "present", "check_in_time": "06:58:00",
                    "notes": null, "request_attendance_id": null },
    "corrections": [{ "id": 7, "from_status": "absent", "to_status": "sick",
                      "reason": "Surat dokter", "by": "Bu Sari",
                      "at": "2026-12-09T07:41:00+07:00", "request_attendance_id": 22 }]
  }]
}
```

- `404` unknown schedule, `403` when the caller neither teaches the lesson nor is
  wali of its group, `422` future date or the lesson does not run that day.
- Students are `StudentEnrollment.active` for the group, ordered by name.
- Corrections newest first. `attendance` is `null` until a row exists.

### PUT /api/teacher/attendances

Body `{ schedule_id, student_id, date, status, reason }`. `200` with the updated
attendance and the written correction:

```json
{ "attendance": { "id": 900, "status": "sick", "check_in_time": null,
                  "notes": "Surat dokter", "request_attendance_id": null },
  "correction": { "id": 7, "from_status": "absent", "to_status": "sick", "...": "" } }
```

Rules: `status` in `present|late|excused|sick|absent`; `reason` required, trimmed,
≤ 500; `date` defaults to today, never the future; the schedule must run that day;
the student must be actively enrolled in that group; changing to the same status is
refused. A missing attendance row is created with `from_status: null`; an existing
row is updated in place. Both cases write one correction row (`corrected_by` = caller).
The row is locked `FOR UPDATE`; a unique-constraint race returns `409` and asks the
caller to reload.

Failure codes: `schedule_not_found` 404, `forbidden` 403, `invalid_status` 422,
`reason_required` 422, `reason_too_long` 422, `invalid_date` 422, `future_date` 422,
`lesson_not_on_date` 422, `student_not_enrolled` 422, `status_unchanged` 422,
`attendance_conflict` 409.

### GET /api/teacher/requests?status=on_review|closed

`403` without a teacher profile. Scope is students actively enrolled in any group the
caller teaches or is wali of — not the whole school. `on_review` (default) ordered
oldest first; `closed` (`accepted|rejected`) newest closed first, capped at 100.
Returns `[ReviewRequest]`:

```json
{ "id": 22, "kind": "sick", "start_date": "2026-12-08", "end_date": "2026-12-09",
  "days": 2, "reason": "Demam", "status": "on_review", "reject_reason": null,
  "has_file": true, "file_type": "image/jpeg",
  "created_at": "2026-12-08T18:04:00+07:00", "closed_at": null, "closed_by": null,
  "student": { "id": 41, "name": "Siti Aminah", "nis": "2210" }, "study_group": "7A" }
```

`kind` comes from `request_attendances.status`; `status` from `request_status`.

### GET /api/teacher/requests/:id and /:id/file

`404` unknown or deleted, `403` for a student outside the caller's groups.
The file endpoint streams from `UPLOAD_DIR`, using only `File.basename(file_url)`,
with the stored content type, `inline; filename="bukti-<id><ext>"`,
`cache-control: private, no-store`, `x-content-type-options: nosniff`. `404` when the
request has no file or the file is missing on disk.

### POST /api/teacher/requests/:id/approve

Same scope check, then one transaction that locks the request. `409` when it is no
longer `on_review`. For every lesson of the student's group on every requested date:

- no attendance row → insert `excused|sick` (the requested kind), linked by
  `request_attendance_id`, note "Pengajuan izin disetujui"/"…sakit disetujui"
- row is `absent` → overwrite, link it, and write a correction (`absent → kind`)
- row is `present`, `late`, `excused` or `sick` → leave untouched

Then set `request_status: accepted`, `closed_by`, `closed_at`. Response is the
`ReviewRequest` plus `written` and `kept` counts (the detail screen prints them).

### POST /api/teacher/requests/:id/reject

Body `{ reason }`. Required, trimmed, ≤ 500. Same lock and scope check; sets
`request_status: rejected`, `reject_reason`, `closed_by`, `closed_at`. `409` if already
closed.

### GET /api/homeroom/groups

`403` without a homeroom group. Returns groups the caller is wali of:

```json
[{ "id": 3, "name": "7A", "grade_level": 7, "academic_year": "2026/2027", "students": 32 }]
```

### GET /api/homeroom/groups/:id/recap?from=&to=&subject_id=

`403` unless `AccessScope#homeroom_of?(id)`, `404` unknown group. Defaults: `from` =
start of the current semester (1 July or 1 January), `to` = today. `422` when
`to < from` or the range exceeds 366 days. `subject_id` narrows the per-student
tallies only (the subject and date breakdowns stay whole-range).

```json
{ "group": { "id": 3, "name": "7A" },
  "from": "2026-07-01", "to": "2026-12-09", "subject_id": null, "threshold": 75,
  "students": [{ "id": 41, "nis": "2210", "name": "Siti Aminah",
                 "tally": { "present": 40, "late": 3, "excused": 2, "sick": 1,
                            "absent": 4, "total": 50, "percent": 86 },
                 "under_threshold": false }],
  "subjects": [{ "id": 5, "name": "Matematika", "teachers": ["Budi Santoso"],
                 "tally": { "...": "" } }],
  "dates": [{ "date": "2026-12-09", "tally": { "...": "" } }] }
```

`percent = (present + late) / recorded rows`, rounded; `null` when nothing is recorded.
Students are sorted under-threshold first, then lowest percent, then name.

### GET /api/homeroom/groups/:id/recap.csv?from=&to=

Same range checks and data. Header row:
`NIS, Nama, Pertemuan, Hadir, Terlambat, Izin, Sakit, Alpa, Kehadiran (%), Di bawah 75%`.
`text/csv; charset=utf-8`, `attachment; filename="rekap-<group>-<from>-<to>.csv"`,
UTF-8 BOM so spreadsheet apps read the names correctly.

### GET /api/homeroom/groups/:id/days/:date

```json
{ "date": "2026-12-09", "group": { "id": 3, "name": "7A" },
  "lessons": [{ "id": 12, "subject": "Matematika", "teacher": "Budi Santoso",
                "start_time": "07:00", "end_time": "07:40", "period": 1 }],
  "students": [{ "id": 41, "nis": "2210", "name": "Siti Aminah",
                 "statuses": { "12": "present", "13": "absent" } }] }
```

`422` for an unparseable date. `statuses` is keyed by schedule id as a string in JSON.

## Files to add

| File | Responsibility |
|---|---|
| `lib/attendance_recap.rb` | Pure tallies: percent, per-student, per-subject, per-date, threshold |
| `lib/attendance_counts.rb` | Pure present/late/.../none counts for one lesson roster |
| `lib/request_review_plan.rb` | Pure approve plan: which lessons to `insert`, `overwrite`, `keep` |
| `app/services/teaching/today_service.rb` | Caller's lessons on a date with windows and counts |
| `app/services/teaching/roster_service.rb` | One lesson's enrolled students, rows and correction trail |
| `app/services/teaching/correct_attendance_service.rb` | Validate, lock, upsert the row, append the correction |
| `app/services/attendances/review_list_service.rb` | Visible requests, `on_review`/`closed` |
| `app/services/attendances/review_detail_service.rb` | One visible request |
| `app/services/attendances/approve_request_service.rb` | Transactional approve with the plan |
| `app/services/attendances/reject_request_service.rb` | Transactional reject |
| `app/services/attendances/request_proof.rb` | Resolve the proof file path and content type |
| `app/services/homeroom/group_list_service.rb` | Caller's groups with student counts |
| `app/services/homeroom/recap_service.rb` | Range checks, rows, recap data |
| `app/services/homeroom/day_service.rb` | One group's lessons and per-student statuses on a date |
| `app/serializers/teacher_lesson_serializer.rb` | Lesson shape with counts |
| `app/serializers/correction_serializer.rb` | Correction trail entry |
| `app/serializers/homeroom_group_serializer.rb` | Group row |
| `app/serializers/recap_serializer.rb` | Recap hash, and `to_csv` |
| `app/controllers/teaching_controller.rb` | `today`, `roster`, `correct` |
| `app/controllers/request_review_controller.rb` | `index`, `show`, `file`, `approve`, `reject` |
| `app/controllers/homeroom_controller.rb` | `groups`, `recap`, `recap_csv`, `day` |
| `routes/teacher_routes.rb`, `routes/homeroom_routes.rb` | Mount points |

## Files to change

- `lib/helpers/access_scope.rb`: expose `taught_group_ids` and
  `homeroom_group_ids`, add `visible_group_ids`, and let `manages_schedule?` accept
  the group's wali as well as the lesson's teacher. `reviews_group?` already exists.
- `app/serializers/attendance_request_serializer.rb`: fill `student` and
  `study_group` from options instead of returning `nil`, so teacher and student
  screens share one shape.
- `app.rb`: mount `TeacherRoutes` and `HomeroomRoutes`.
- `app/models/schedule.rb`: add `on?(date)` (`day_of_week % 7 == date.wday`),
  `window_state(date, now)` and `window_on(date)`; keep `runs_on?` delegating to
  `on?` so the student side cannot drift; add `Schedule.periods_on(schedules, date)`
  for the `ke-N` numbering.
- `app/models/request_attendance.rb`: add `last_date` and `dates`.
  (`accepted_on` is still unset; the mark-absent job does not read it.)
- `app/models/student_enrollment.rb`: add `active_group_id(student_id)`.
- `test/test_helper.rb`: add a `create_request(...)` fixture helper.

## Porting hazards

`origin/feat/teacher-screens` contains a working version of these controllers,
services and tests, but it predates the `request_attendances` column swap and the
current conventions. Do **not** copy it verbatim:

1. **Inverted columns.** There, `status` was the workflow and `request_status` the
   kind. On `main` it is the other way around. Flip every read and write.
2. `accepted_on` must filter `request_status: 'accepted'`.
3. Main has no `ServiceResult`; services return `Service`'s `success`/`failure`.
4. Main's `AccessScope` is an object built from a `User`, not `.for(user_id)`.
5. Main's `Schedule` has `runs_on?(date)` using `cwday`; the reference `on?` uses
   `wday`. Add one method and delegate, or Sunday lessons break on one side.
6. The reference streams with its own `RequestSerializer#file_type`; reuse the
   existing `Attendances::RequestFileStore.type_for` so student and teacher file
   types cannot disagree.
7. The reference builds plain hashes in controllers; keep response assembly in
   serializers here.

## Error text — decided: machine codes

`Controller#render_service` returns machine codes (`enrollment_already_exists`) and
the new endpoints keep that convention: `forbidden`, `schedule_not_found`,
`reason_required`, `future_date`, `status_unchanged`, `attendance_conflict`, and so
on. The frontend translates them; the backend does not carry UI copy.

`TECH DEBT(i18n)`: the shipped teacher screens currently print whatever `errors[]`
contains, so until the frontend maps these codes the messages read as codes. That is
a frontend task, not a reason to hardcode Indonesian sentences in services.

## Test plan

| File | Cases |
|---|---|
| `test/access_scope_test.rb` | wali may manage a lesson they do not teach; unrelated teacher may not; visible groups = taught + homeroom |
| `test/attendance_recap_test.rb` | percent nil with no rows; present+late only; threshold boundary; per-subject/date grouping |
| `test/attendance_counts_test.rb` | every enrolled student counted; missing rows are `none`; unknown statuses ignored |
| `test/request_review_plan_test.rb` | `insert`/`overwrite`/`keep` matrix for nil/absent/present/late/excused/sick |
| `test/schedule_rules_test.rb` | numbering per group on the same day; lessons not on the date excluded |
| `test/teaching_today_test.rb` | only the caller's lessons; counts by status including `none`; window states |
| `test/teaching_roster_test.rb` | 403 for another teacher; wali allowed; correction trail newest first; nil attendance |
| `test/correct_attendance_test.rb` | reason required/too long; same status refused; insert writes a correction with nil `from_status`; update appends; not-enrolled and wrong-day refused; unauthorized teacher refused; append-only trigger intact |
| `test/review_requests_test.rb` | only visible groups; `on_review`/`closed` filters and order; detail 403/404 |
| `test/approve_request_test.rb` | insert/overwrite/keep; `written`/`kept`; request linked on rows; already-processed 409; wrong teacher 403 |
| `test/reject_request_test.rb` | reason required; sets reject reason and closer; 409 when closed |
| `test/homeroom_recap_test.rb` | threshold sort; subject filter; date range validation; CSV header, BOM and disposition |
| `test/homeroom_day_test.rb` | period numbering, statuses keyed by schedule, bad date 422 |
| `test/teacher_http_test.rb` | 401 without token, 403 as student, 404/422 paths, JSON shapes, proof content type and headers, CSV download |
| `test/homeroom_http_test.rb` | 403 for a non-wali; group scoping; CSV body |

Every service test uses the real database through `PostgresTest` (rolled back), not
`Sequel.mock`. Time is injected (`now:`) wherever behaviour depends on the clock.

## Delivery order

1. `feat(be): let homeroom teachers manage their group's lessons` — `AccessScope`
   additions, `Schedule#on?`/`window_state`/`periods_on`, model helpers, tests.
2. `feat(be): pure recap and review planning` — `AttendanceRecap`,
   `RequestReviewPlan`, tests.
3. `feat(be): teacher today and roster reads` — services, serializers, controller,
   routes, HTTP tests.
4. `feat(be): teacher status corrections with an append-only trail`.
5. `feat(be): teacher request review and proof streaming` — list, detail, file,
   approve, reject.
6. `feat(be): homeroom recap, CSV and day grid`.
7. `docs: teacher and homeroom API handoff` — update `docs/handoff/teacher-screens.md`
   and `docs/backend-guide.md` to say this is built.

Each step ends with `bundle exec rake test` green on its own.

## Open questions

1. Should a `staff`/admin account be able to read a teacher's roster for support, or
   stay `403`? Recommendation: stay `403` until asked; the admin area is separate.
2. `closed` request list capped at 100 — keep, or paginate? The screen has no pager,
   so a cap is the safe default.
3. Should approving a request also touch lessons on dates outside the request's
   range? No — only the requested dates.
4. `mark_absent` is built on `feat/be/mark-absent-job` and skips students with an
   accepted request covering the date. Approving a request still overwrites an
   `absent` row (including one the job wrote), which is intended: the request is the
   stronger evidence.
