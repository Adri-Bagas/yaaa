# Student attendance handoff — Phase A to E

Status: **Phase A (pure core + Redis cache), Phase B (read endpoints), Phase C
(check-in), Phase D (excused/sick requests) and Phase E (signed student writes)
are done.**

No migrations were added. The existing schema covers these endpoints.

## What landed

### Phase A — pure core

| File | Purpose |
|---|---|
| `apps/backend/lib/attendance_window.rb` | Check-in window state and status from schedule times and the server clock |
| `apps/backend/lib/geofence.rb` | Haversine distance, 100 m accuracy limit, radius rule |
| `apps/backend/lib/attendance_stats.rb` | Meetings, attended, percent, last attended date for one lesson |
| `apps/backend/lib/helpers/room_geo_cache.rb` | Redis metadata + GEO set, cache-aside, warm, write-through, radius search |
| `apps/backend/app/models/room.rb` | `after_save` / `after_destroy` cache hooks |
| `apps/backend/config.ru` | Non-fatal `RoomGeoCache.warm!` on boot |
| `apps/backend/Rakefile` | `rake geo:warm` |
| `apps/backend/.env.example` | Documents `ROOM_GEO_TTL` and `UPLOAD_DIR` |

### Phase B — read endpoints

| Endpoint | Service | Controller |
|---|---|---|
| `GET /api/schedules/today` | `Schedules::TodayService` | `StudentSchedulesController#today` |
| `GET /api/schedules` | `Schedules::ListService` | `StudentSchedulesController#index` |
| `GET /api/schedules/:id` | `Schedules::DetailService` | `StudentSchedulesController#show` |
| `GET /api/attendances` | `Attendances::HistoryService` | `AttendanceController#index` |

### Phase C — check-in

| Endpoint | Service | Controller |
|---|---|---|
| `POST /api/attendances` | `Attendances::CheckInService` | `AttendanceController#create` |

### Phase D — excused/sick requests

| Endpoint | Service | Controller |
|---|---|---|
| `GET /api/attendance-requests` | `Attendances::RequestListService` | `AttendanceRequestController#index` |
| `POST /api/attendance-requests` | `Attendances::RequestCreateService` | `AttendanceRequestController#create` |

### Phase E — signed student writes

| File | Purpose |
|---|---|
| `apps/backend/lib/helpers/request_signature.rb` | Verify action, device, timestamp, nonce and content digest |
| `apps/backend/lib/helpers/token_store.rb` | Atomic `SET NX EX` nonce claim |
| `apps/backend/app/services/attendances/request_signature.rb` | Canonical multipart content digest |
| `apps/backend/app/controllers/controller.rb` | Raw-body cache and `verify_signed_request!` |
| `apps/backend/app/controllers/attendance_controller.rb` | Check-in signature enforcement |
| `apps/backend/app/controllers/attendance_request_controller.rb` | Request signature enforcement |
| `apps/backend/app/services/attendances/request_file_store.rb` | File SHA-256 helper for signing |

Routes: `routes/schedule_routes.rb`, `routes/attendance_routes.rb`,
`routes/attendance_request_routes.rb`.

Mounts: `app.rb`, inside the existing `/api` block. This is the only shared file
with the admin lane; the admin friends must not edit these four mount blocks.

Services are grouped by domain, not by actor:

```
app/services/schedules/today_service.rb          -> Schedules::TodayService
app/services/schedules/list_service.rb           -> Schedules::ListService
app/services/schedules/detail_service.rb         -> Schedules::DetailService
app/services/attendances/history_service.rb      -> Attendances::HistoryService
app/services/attendances/check_in_service.rb     -> Attendances::CheckInService
app/services/attendances/request_list_service.rb -> Attendances::RequestListService
app/services/attendances/request_create_service.rb -> Attendances::RequestCreateService
app/services/attendances/request_file_store.rb   -> Attendances::RequestFileStore
```

The student-only rule lives in the controller (`authorize!('student')`), not in
the service namespace. A future teacher or homeroom schedule read can reuse the
schedule domain services instead of creating a second actor-shaped copy.

Serializers: `AttendanceSerializer`, `TodayLessonSerializer`,
`ScheduleSummarySerializer`, `AttendanceRequestSerializer`.

## Response shapes

### `GET /api/schedules/today`

Bare array, ordered by `start_time`.

```json
{
  "id": 11,
  "subject": "Matematika",
  "room": "7A",
  "needs_location": true,
  "start_time": "19:43",
  "end_time": "20:23",
  "window": "open",
  "attendance": null
}
```

`window`: `upcoming | open | closed | over`.
`attendance` is the normal attendance object once a row exists.

### `GET /api/schedules`

Bare array, ordered by JavaScript day then start time. `day_of_week` is
`0 Minggu .. 6 Sabtu`; stored `1..7` is converted with `% 7` at the edge.

```json
{
  "id": 1,
  "subject": "Matematika",
  "room": "7A",
  "teacher": "Budi Santoso",
  "day_of_week": 1,
  "start_time": "07:00",
  "end_time": "07:40",
  "meetings": 2,
  "attended": 2,
  "percent": 100,
  "last_attended_at": "2026-12-02"
}
```

- `meetings` = number of attendance rows recorded for that student and lesson.
  It is not a calendar count of lessons that should have happened.
- `attended` = `present + late`.
- `percent` = rounded `(attended * 100 / meetings)`, or `null` when there are no
  recorded meetings.
- `last_attended_at` = latest `attendance_date` whose status is `present` or
  `late`, or `null`. The frontend currently does not read this field.

### `GET /api/schedules/:id`

The same summary object plus `recent`, the latest three attendance rows.

### `GET /api/attendances`

Bare array, newest first.

```json
{
  "id": 3,
  "schedule_id": 1,
  "subject": "Matematika",
  "status": "late",
  "attendance_date": "2026-12-02",
  "check_in_time": "2026-12-02T07:50:00+07:00"
}
```

`check_in_time` is a full ISO timestamp with the server offset, never a bare
time. The frontend formats it with `new Date(...)`.

### `POST /api/attendances`

JSON body:

```json
{
  "schedule_id": 11,
  "latitude": -6.1754,
  "longitude": 106.8272,
  "accuracy": 10
}
```

`latitude`, `longitude` and `accuracy` are only needed when the lesson's room has
a location (`needs_location: true`). Success returns `201` with the same
attendance object as the history endpoint. The row stores `check_in_loc` only
when the position passed the room check.

### `GET /api/attendance-requests`

Bare array, newest first. The shared `ReviewRequest` shape:

```json
{
  "id": 1,
  "kind": "excused",
  "start_date": "2026-12-05",
  "end_date": "2026-12-06",
  "days": 2,
  "reason": "Sakit demam, perlu istirahat",
  "status": "on_review",
  "reject_reason": null,
  "has_file": true,
  "file_type": "application/pdf",
  "created_at": "2026-12-05T20:22:22+07:00",
  "closed_at": null,
  "closed_by": null,
  "student": null,
  "study_group": null
}
```

`days` is inclusive. `file_type` is derived from the stored basename
(`application/pdf`, `image/jpeg`, `image/png`). `file_url` itself is not exposed;
teacher file streaming will use the basename server-side.

### `POST /api/attendance-requests`

`multipart/form-data`:

| Field | Rules |
|---|---|
| `kind` | `excused` or `sick` |
| `start_date` | ISO date, required |
| `end_date` | ISO date, optional, defaults to `start_date`, not before it |
| `reason` | Required, trimmed, max 500 characters |
| `file` | Optional PDF/JPG/PNG, max 5 MB |

Success returns `201` with the same request object. New rows are
`request_status = on_review`, `status = kind`.

## Signed student writes (enforced)

`POST /api/attendances` and `POST /api/attendance-requests` require an Ed25519
proof from the bound device, in addition to the JWT. GET endpoints stay
JWT-only. There is no schema change: the server already stores
`user_devices.public_key`.

Headers:

| Header | Value |
|---|---|
| `X-Device-Timestamp` | Unix seconds, within 30 seconds of the server clock |
| `X-Device-Nonce` | Client-generated random value, 16-128 chars of `A-Z a-z 0-9 _ -` |
| `X-Device-Signature` | Base64 Ed25519 signature |

Signed payload, joined with `\n`, no trailing newline:

```text
yaaa-request-v1
POST
<action>
<device_uid>
<timestamp>
<nonce>
<content_sha256>
```

Actions:

| Endpoint | Action |
|---|---|
| `POST /api/attendances` | `attendance.check_in` |
| `POST /api/attendance-requests` | `attendance_request.create` |

`content_sha256` is lowercase hex:

- Check-in: SHA-256 of the exact raw JSON body bytes. The client must sign the
  same string it sends; do not reformat it after signing.
- Request: SHA-256 of this canonical UTF-8 JSON, in this key order. Missing
  values are `""`; no file means `file_sha256` is `""`:

```json
{"kind":"excused","start_date":"2026-12-05","end_date":"2026-12-06","reason":"...","file_name":"surat.pdf","file_type":"application/pdf","file_sha256":"<hex>"}
```

The backend reads and rewinds the uploaded temp file to compute
`file_sha256`, then the normal save path reads it again.

Replay protection: after a valid signature the backend atomically claims
`request_nonce:<device_uid>:<nonce>` in Redis with `SET NX EX 60`. A second use
returns `409 request_replayed`, even when the first attempt failed in the
service. A failed submit must be signed again with a new nonce and timestamp.
If Redis is down, the request fails closed with `503`.

Signature checking happens after `authorize!` and before the domain service.

## Error codes used so far

All service errors keep the existing `{ "errors": ["code"] }` shape.
`authorize!` still returns `{ "error": "unauthorized" }` /
`{ "error": "forbidden" }`.

| Code | Status | When |
|---|---|---|
| `student_profile_not_found` | 403 | User has the student role but no `students` row |
| `schedule_not_found` | 404 | Lesson does not exist, is soft-deleted, or is not in the student's current group |
| `not_enrolled` | 403 | Student has no current group or the lesson belongs to another group |
| `attendance_not_today` | 422 | Lesson does not run on the server's current date |
| `attendance_window_closed` | 422 | Check-in window is `closed`, `upcoming` or `over` |
| `attendance_already_recorded` | 409 | An active attendance row already exists for that student, lesson and date |
| `attendance_invalid` | 422 | Database validation rejected the attendance row |
| `location_required` | 422 | Room has a point but the request has no usable coordinates |
| `location_inaccurate` | 422 | GPS accuracy is above 100 m |
| `location_outside_radius` | 422 | Position is outside the room radius |
| `invalid_request_kind` | 422 | `kind` is not `excused` or `sick` |
| `invalid_start_date` | 422 | `start_date` is missing or not an ISO date |
| `invalid_end_date` | 422 | `end_date` is not an ISO date |
| `invalid_date_range` | 422 | `end_date` is before `start_date` |
| `request_reason_required` | 422 | `reason` is blank |
| `request_reason_too_long` | 422 | `reason` is over 500 characters |
| `file_type_not_allowed` | 422 | File is not PDF/JPG/PNG or the content type does not match |
| `file_too_large` | 422 | File is over 5 MB |
| `file_upload_failed` | 422 | The file could not be written to disk |
| `request_invalid` | 422 | Database validation rejected the request row |
| `signature_required` | 401 | One of the three signed headers is missing |
| `invalid_timestamp` | 422 | Timestamp is not an integer |
| `stale_timestamp` | 401 | Timestamp is outside the 30 second window |
| `invalid_nonce` | 422 | Nonce is shorter than 16 chars or contains bad characters |
| `invalid_signature` | 401 | Bad key, bad signature, changed action or changed content digest |
| `request_replayed` | 409 | Nonce already claimed |
| `signature_verification_unavailable` | 503 | Redis failed during nonce claiming; fail closed |

## Constants and defaults

| Constant | Value | Meaning |
|---|---|---|
| `AttendanceWindow::OPEN_BEFORE_SECONDS` | `600` | Window opens 10 minutes before start |
| `AttendanceWindow::LATE_AFTER_START_SECONDS` | `900` | Late window closes 15 minutes after start |
| `AttendanceWindow::LATE_AFTER_END_SECONDS` | `600` | Late window reopens for 10 minutes after end |
| `Geofence::EARTH_RADIUS_METERS` | `6_371_000.0` | Haversine earth radius |
| `Geofence::MAX_ACCURACY_METERS` | `100.0` | GPS accuracy above this is refused |
| `RoomGeoCache::DEFAULT_TTL` | `86_400` | Metadata TTL, overridden by `ROOM_GEO_TTL` |
| `RoomGeoCache::DEFAULT_RADIUS` | `50.0` | Fallback when a room row has no radius |
| `RoomGeoCache::MAX_ACCURACY_METERS` | `100.0` | Same accuracy limit inside the cache path |
| `Schedules::DetailService::RECENT_LIMIT` | `3` | Recent meetings on the detail screen |
| `Attendances::RequestCreateService::MAX_REASON_LENGTH` | `500` | Maximum request reason length |
| `Attendances::RequestFileStore::MAX_BYTES` | `5_242_880` | 5 MB proof-file limit |
| `Helpers::RequestSignature::CLOCK_SKEW` | `30` | Allowed timestamp difference in seconds |
| `Helpers::RequestSignature::NONCE_TTL` | `60` | Redis nonce lifetime in seconds |
| `Helpers::RequestSignature::MAX_NONCE_LENGTH` | `128` | Maximum accepted nonce length |

`ROOM_GEO_TTL` is in seconds. The default is 24 hours. `0` means no expiry.
`ROOM_GEO_TTL=0` is fine when you trust the model hooks and boot warm.

`UPLOAD_DIR` defaults to `apps/backend/storage/uploads` and is gitignored.
Relative values are resolved from the backend process working directory.

## Redis design

Keys:

| Key | Type | Contents |
|---|---|---|
| `yaaa:geo:rooms` | GEO set | Members `room:<id>`, longitude/latitude |
| `yaaa:room:<id>` | string JSON | `room_id`, `radius`, `latitude`, `longitude`, `has_location` |

Flow:

1. `RoomGeoCache.fetch(room_id)` reads `yaaa:room:<id>`.
2. On a miss, it reads `rooms` from Postgres, writes metadata, and `GEOADD`s the
   point (or `ZREM`s it when the room has no location).
3. `inside?` runs `GEOSEARCH ... BYRADIUS (radius + accuracy) WITHDIST`, then
   re-checks `distance - accuracy <= radius`.
4. If Redis or the DB fails, `inside?` returns `:unavailable`; `CheckInService`
   falls back to `Geofence.check` with the room it already loaded.

Boot warm rebuilds the GEO set with a temporary key and `RENAME`, so the live
set is never empty during a warm. `rake geo:warm` does the same from the CLI.

`Room` hooks use `room.update` / `room.destroy`. A dataset update such as
`Room.where(id:).update(...)` bypasses the hooks; the 24 hour TTL heals that,
and `fetch` self-heals on the next check-in. The admin part 2 guide should keep
using model instances, not dataset updates.

## Verification done

- `bundle exec rake test` → **103 runs, 313 assertions, 0 failures**.
  DB-backed tests run against the real Postgres `yaaa_test` database and roll
  back each test in a transaction. Redis tests use database 15.
- `bundle exec rake geo:warm` → `Warmed 2 room(s).`
- Redis: `yaaa:geo:rooms` contains `room:1`; `yaaa:room:1` has
  `{"room_id":1,"radius":50.0,"latitude":-6.1754,"longitude":106.8272,"has_location":true}`
  with TTL `86400`.
- `Room.update(radius: 60)` changed the cached metadata to `60.0`; restoring
  `radius: 50` changed it back. `inside?` returned `:inside` at the room point
  and `:outside` about 100 m away.
- HTTP smoke with a temporary student device:
  - `GET /api/schedules` returned all 10 seeded lessons.
  - `GET /api/schedules/1` returned the summary and `recent: []`.
  - `GET /api/schedules/999` returned `404 {"errors":["schedule_not_found"]}`.
  - Admin token on `GET /api/schedules` returned `403 {"error":"forbidden"}`.
  - A temporary Saturday lesson returned `window: "open"` and
    `needs_location: true`.
  - `POST /api/attendances` without coordinates returned
    `422 {"errors":["location_required"]}`.
  - A position about 100 m away returned
    `422 {"errors":["location_outside_radius"]}`.
  - The room point returned `201` with `status: "present"` and ISO
    `check_in_time` `2026-12-05T20:22:10+07:00`.
  - A duplicate check-in returned
    `409 {"errors":["attendance_already_recorded"]}`.
  - `GET /api/attendances` and `GET /api/schedules/:id` included the new row.
  - `GET /api/attendance-requests` started empty.
  - A multipart request with a PDF returned `201`, `days: 2`,
    `has_file: true`, `file_type: "application/pdf"`, and
    `status: "on_review"`.
  - `GET /api/attendance-requests` returned the new request.
  - An invalid `kind` returned `422 {"errors":["invalid_request_kind"]}`.
  - Admin token on `GET /api/attendance-requests` returned
    `403 {"error":"forbidden"}`.
- The uploaded proof file was written under `storage/uploads` with a random
  basename; only the basename was stored in `file_url`.
- Temporary device, schedule, attendance, request and upload rows/files were
  deleted after the smoke run. Seed data was not changed.

## Tests added

| File | Covers |
|---|---|
| `test/attendance_window_test.rb` | Every boundary: T-10, T, T+15, E, E+10; short lessons; past/future dates |
| `test/geofence_test.rb` | Distance, accuracy limit, inside/outside, no location, invalid position |
| `test/attendance_stats_test.rb` | Empty stats, late counts, rounding, last attended date, API shape |
| `test/room_geo_cache_test.rb` | Point parsing, upsert, soft delete, cache hit/miss, unknown room, inside/outside, inaccurate, no location, Redis failure, warm, TTL 0 |
| `test/student_serializers_test.rb` | Today lesson, schedule summary, Sunday `0`, ISO `check_in_time`, nested attendance |
| `test/check_in_service_test.rb` | Present/late, closed window, wrong day/group, duplicates, missing student/schedule, room with and without a point, inaccurate/outside fix, Redis fallback, unique-constraint race |
| `test/attendance_request_test.rb` | Create/list services, date and reason rules, file errors, upload cleanup, serializer shape, file-store save/delete/type/size |
| `test/request_signature_test.rb` | Timestamp, nonce format, wrong key/action/content digest, stale request, replay |
| `test/request_signature_http_test.rb` | Enforced headers on both endpoints, tampered JSON body, tampered file, replayed failed request, multipart success |

Run one file with `ruby test/<name>_test.rb`, or all with `bundle exec rake test`.

## Tech debt: constants to move to the `configs` table

Every constant introduced in this lane is marked in code with
`# TECH DEBT(configs):`. The `configs` table exists, but the app has no
`Config` model or loader yet, so these values are still hardcoded. Move them
when that loader lands.

| Constant | File | Current value |
|---|---|---|
| `OPEN_BEFORE_SECONDS` | `lib/attendance_window.rb` | `600` |
| `LATE_AFTER_START_SECONDS` | `lib/attendance_window.rb` | `900` |
| `LATE_AFTER_END_SECONDS` | `lib/attendance_window.rb` | `600` |
| `ATTENDED_STATUSES` | `lib/attendance_stats.rb` | `present`, `late` |
| `EARTH_RADIUS_METERS` | `lib/geofence.rb` | `6_371_000.0` (physical, not tunable) |
| `MAX_ACCURACY_METERS` | `lib/geofence.rb` | `100.0` |
| `GEO_KEY` | `lib/helpers/room_geo_cache.rb` | `yaaa:geo:rooms` |
| `META_KEY_PREFIX` | `lib/helpers/room_geo_cache.rb` | `yaaa:room:` |
| `DEFAULT_TTL` | `lib/helpers/room_geo_cache.rb` | `86_400` |
| `DEFAULT_RADIUS` | `lib/helpers/room_geo_cache.rb` | `50.0` |
| `MAX_ACCURACY_METERS` | `lib/helpers/room_geo_cache.rb` | `100.0` (duplicate of `Geofence`) |
| `KINDS` | `app/services/attendances/request_create_service.rb` | `excused`, `sick` |
| `MAX_REASON_LENGTH` | `app/services/attendances/request_create_service.rb` | `500` |
| `MAX_BYTES` | `app/services/attendances/request_file_store.rb` | `5 * 1024 * 1024` |
| `TYPES` | `app/services/attendances/request_file_store.rb` | `.pdf`, `.jpg`, `.jpeg`, `.png` |
| `RECENT_LIMIT` | `app/services/schedules/detail_service.rb` | `3` |
| `CLOCK_SKEW` | `lib/helpers/request_signature.rb` | `30` seconds |
| `NONCE_TTL` | `lib/helpers/request_signature.rb` | `60` seconds |
| `MAX_NONCE_LENGTH` | `lib/helpers/request_signature.rb` | `128` |

Related config debt: `ROOM_GEO_TTL` and `UPLOAD_DIR` are env vars today. Keep
secrets in env, but move tunable runtime values into `configs` when the loader
exists. Collapse the two `MAX_ACCURACY_METERS` constants into one config key.

## Remaining work outside this lane

- Teacher review endpoints: `GET /api/teacher/requests`,
  `GET /api/teacher/requests/:id`, `/file`, `/approve`, `/reject`.
- Homeroom recap endpoints.
- Admin CRUD remains split between the two friends' handoff documents.

## Local run

```bash
cd /mnt/data/Works/uas/sem_3_oop/yaaa
podman compose up -d

cd apps/backend
bundle exec rake db:migrate
bundle exec rake db:seed
bundle exec rake geo:warm
bundle exec puma -C config/puma.rb
```

Then use the Bruno `Student` folder. The collection token must be a real device
JWT; the seeded student is `siswa@example.com` / `password123`.

## Known risks / notes

- `app.rb` is shared with the admin lane. Only the four mount blocks for
  `schedules`, `attendances` and `attendance-requests` were added. Do not edit
  admin route files.
- `Room` cache writes happen in `after_save`, before the transaction commits. A
  rolled-back admin write can leave a cached entry for up to `ROOM_GEO_TTL`.
- `RoomGeoCache.inside?` returns `:unavailable` on Redis/DB failure;
  `CheckInService` falls back to local haversine and never treats it as
  `:outside`.
- Proof-file validation checks the extension and declared content type, not the
  file's magic bytes. The 5 MB cap is enforced before and after reading.
- A process crash between writing the proof file and inserting the request row
  can leave an orphan file. The service deletes the file on normal failures.
- `AttendanceRequestSerializer` returns `student`, `study_group` and `closed_by`
  as `null` for the student list. The teacher endpoints need to fill those in
  and stream the file.
- `Student#current_enrollment` (existing code) does not filter soft-deleted
  enrollments. If that becomes a problem, fix it in the student lane, not here.
- `meetings` and `last_attended_at` are based on recorded attendance rows, not a
  generated calendar of lessons.
- The today query accepts stored Sunday as either `7` or `0`; all other days are
  unchanged. The API always returns `0..6`.
- The frontend pages that now have data: Beranda (today), Kelas, Kelas detail,
  Riwayat, Statistik, Izin, Pengajuanmu.
