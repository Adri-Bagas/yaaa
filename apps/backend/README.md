# yaaa Backend

Ruby API for yaaa, built with Roda, Sequel, Puma, and PostgreSQL.

## Stack

- **Roda**: routing
- **Sequel**: ORM, migrations, and the `pg_json` extension for JSONB
- **PostgreSQL**: database, run with Docker Compose
- **Puma**: app server
- **Zeitwerk**: autoloads `app/`, `lib/middleware/`, and `routes/`
- **BCrypt**: password hashing
- **Blueprinter**: JSON serializers

## Requirements

- Ruby
- Bundler
- Docker or Podman with Compose (optional for db)

## Setup

1. Start PostgreSQL from the project root:

   ```sh
   docker compose up -d
   ```

2. Install gems:

   ```sh
   cd apps/backend
   bundle install
   ```

3. Create `.env` in `apps/backend/` (copy from `.env.example`):

   ```sh
   cp .env.example .env
   ```

4. Run migrations:

   ```sh
   bundle exec rake db:migrate
   ```

5. (Optional, development only) Seed a demo school into an empty database:

   ```sh
   bundle exec rake db:seed
   # DEMO_OPEN_NOW=1 bundle exec rake db:seed   adds a lesson opening in 5 minutes, to see live screens
   ```

   All demo accounts use the password `hadirku123`: `tu@hadirku.test` (TU), `sari@hadirku.test` (teacher, wali 7A),
   `budi@hadirku.test` (teacher, wali 7B), `dewi@hadirku.test`, `agus@hadirku.test`, and students such as
   `aditya.nugroho@siswa.hadirku.test`.

6. Start the server:

   ```sh
   bundle exec puma -C config/puma.rb
   ```

   The API runs on `http://localhost:3000` by default.

## Roles and access

`GET /api/users/me` and the login response carry `roles`: `student` (has a students row), `teacher` (has a teachers row),
`homeroom` (wali of a study group) and `admin` (TU: a staffs row or the `admin` role). `AccessScope` decides every
teacher, homeroom and admin request and the API answers 403 when it says no:

- a lesson's roster and corrections: its own teacher, or the wali of its group;
- excused/sick requests: any teacher of the student's group, or its wali;
- homeroom recap: only the wali of that group;
- `/api/admin/*` and `/api/users` (except `me`): admin only.

## Endpoints

| Method and path | Who | What |
| --- | --- | --- |
| `GET /api/teacher/today?date=` | teacher | Own lessons on a date with live counts and window state |
| `GET /api/teacher/schedules/:id/roster?date=` | teacher | Every enrolled student with status and correction trail |
| `PUT /api/teacher/attendances` | teacher | Correct a status: `schedule_id, student_id, date, status, reason` (reason required) |
| `GET /api/teacher/requests?status=closed` | teacher | Requests waiting (default) or reviewed |
| `GET /api/teacher/requests/:id`, `/file` | teacher | One request; its proof streamed from `UPLOAD_DIR` |
| `POST /api/teacher/requests/:id/approve` | teacher | Writes excused/sick for each lesson in range; never overwrites present/late |
| `POST /api/teacher/requests/:id/reject` | teacher | `reason` required |
| `GET /api/homeroom/groups` | wali | The groups this teacher is wali of |
| `GET /api/homeroom/groups/:id/recap?from=&to=&subject_id=` | wali | Per student, subject and date tallies |
| `GET /api/homeroom/groups/:id/recap.csv?from=&to=` | wali | The per-student recap as CSV |
| `GET /api/homeroom/groups/:id/days/:date` | wali | Students by lessons for one day |
| `/api/admin/academic-years`, `study-groups`, `enrollments`, `students`, `teachers`, `subjects`, `rooms`, `schedules`, `accounts` | admin | TU data management |

Every status change by a teacher, and every absent record an approved request replaces, is written to
`attendance_corrections`, which a database trigger keeps append-only.

## Tests

```sh
for f in test/*_test.rb; do ruby "$f"; done
```

Service tests run without a database: `test/support/fakes.rb` stands in for the models.

## Project layout

```
apps/backend/
├── app.rb                  # Roda app and top-level routes (/api/...)
├── config.ru               # Rack entry point: loads gems, DB, Zeitwerk
├── config/
│   ├── database.rb         # DB connection and Sequel plugins
│   └── puma.rb             # Puma server settings
├── app/
│   ├── controllers/        # Request handling (AuthController, UserController)
│   ├── models/             # Sequel models (User)
│   ├── serializers/        # Blueprinter JSON output
│   └── services/           # Business logic (CreateUserService)
├── lib/
│   └── middleware/         # Rack middleware (Authenticate)
├── routes/                 # Roda route classes (AuthRoutes, UserRoutes)
├── db/migrations/          # Sequel migrations
└── Rakefile                # Rake tasks
```

Naming rule for Zeitwerk: the file name must match the constant. `user_controller.rb` defines `UserController`, `auth_routes.rb` defines `AuthRoutes`. Don't use `require_relative` for files inside the autoloaded directories.
