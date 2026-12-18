# HadirKu

**Yet Another Attendance App** — per-lesson school attendance for Indonesian schools, from SD to SMA/SMK.

HadirKu replaces the paper attendance list with a check-in that is decided by the server clock. Students check in from a phone during each lesson's window; teachers see the roster live and correct statuses; homeroom teachers get recaps; TU/admin manage the school data. A separate communication service adds class channels, request discussions, safety reports and notifications.

Built for semester 3 coursework at **FIK UPNVJ (S1 Informatika, Kelas B, 2026/2027)**, this repository is used across three courses:

- **Object-Oriented Programming (PBO — `INF124308`)** — the core attendance application (`apps/backend` Ruby API and `apps/frontend` SvelteKit + Tauri client), domain modeling, SOLID architecture, and device-bound Ed25519 auth ([presentation deck](https://share.hapishanipudin.com/coolyeah/pbo-hadirku-oop)).
- **Computer Networks (Jarkom)** — the `apps/comms` Go real-time communication service over raw TCP (`:9000`, binary protocol `HKC1`) and UDP (`:9001`, `HKU1`), unified into this repository from **Bagas's (Adri Bagas Witjaksono)** idea to connect the Jarkom project directly with HadirKu ([presentation deck](https://share.hapishanipudin.com/coolyeah/jarkom-hadirku-socket)).
- **Software Project Management (MPPL — `INF124304`)** — the project management case study (scope shift via `CR-001` from fingerprint to geolocation-based attendance, QA/QC, RACI, procurement, hybrid Scrum execution, and EVM tracking) ([presentation deck](https://share.hapishanipudin.com/coolyeah/uas-mppl-kelompok-2)).

The original product idea and UI/UX design came from **Hafizh's (Hapis's) HCI (*Interaksi Manusia dan Komputer*) course team**, adapted into HadirKu's *"Papan Jadwal Pelajaran"* design system (`DESIGN.md`).

> **Status:** student, teacher, homeroom, admin and communication flows are built.

## Features

- **Students** — check in with a live window state and optional room geofence, see attendance history, weekly classes, statistics and semester comparison, submit excused/sick requests with a proof file, follow request status, chat in class channels, and manage profile, theme and notifications.
- **Teachers** — today's lessons with live counts, a roster with a status filter, status corrections that require a reason and leave an append-only trail, request review with proof viewing, approve and reject, and a per-class attendance recap.
- **Homeroom teachers (wali kelas)** — a per-student recap across subjects, per-subject and per-date drill-down, a day grid and CSV export.
- **Admin/TU** — a dashboard, academic years and activation, study groups and enrollment, subjects, rooms with an optional geofence, weekly schedules, a school-wide attendance recap, student/teacher/staff data and detail pages, and account creation, password reset and activation.
- **Communication** — class channels with chat, pinned info and moderation, discussions on excused/sick requests and attendance appeals, file and image transfer, safety reports with escalation, and notifications with cross-device read state and per-user preferences.
- **Device-bound auth** — a JWT is tied to an enrolled device; student writes are signed by that device.

### Attendance rule

The server clock is the single source of truth:

| Window | Status |
| --- | --- |
| 10 minutes before the lesson until it starts | `present` |
| First 15 minutes of the lesson | `late` |
| Until the lesson ends | closed |
| Up to 10 minutes after it ends | `late` |
| After that | `absent`, set by `rake attendance:mark_absent` |

Statuses are `present`, `late`, `excused`, `sick` and `absent`.

## Architecture

```
SvelteKit SPA inside Tauri (desktop & Android; iOS target not set up yet)
  ├── HTTP/JSON  →  Ruby API (Roda)  →  PostgreSQL + Redis
  └── raw TCP/UDP →  Go comms service  →  SQLite
```

The Ruby API is stateless and owns attendance, school data and authorisation. The Go service owns realtime chat, discussions, reports and notifications; it verifies the same JWT and pulls a directory snapshot from the Ruby API through an internal channel.

## Tech stack

| Layer | Technology |
| --- | --- |
| Backend | Ruby, Roda, Sequel, PostgreSQL, Redis, Puma, Blueprinter, Minitest |
| Auth | Device-bound JWT, Ed25519 request signatures |
| Frontend | SvelteKit (Svelte 5, static SPA), Tailwind CSS v4, TypeScript, Bun |
| Client | Tauri 2 (Rust) for desktop |
| Communication | Go, raw TCP/UDP with a binary protocol, SQLite, native OS notifications |
| API docs | Bruno collection in `docs/bruno/API yaaa` |

## Repository layout

```
yaaa/
├── apps/
│   ├── backend/        Ruby API (Roda + Sequel), migrations, seeders, tests
│   ├── frontend/       SvelteKit SPA + Tauri shell
│   └── comms/          Go socket service: chat, discussions, reports, notifications
├── docs/
│   ├── architecture.md     Structure and how the pieces talk
│   ├── backend-guide.md    API conventions and backend guide
│   ├── workflow.md         Setup, branches, commits, checks, CI
│   ├── bruno/API yaaa/     Bruno collection for every endpoint
│   ├── design/             Screen plans
│   ├── diagrams/           UML, ERD, architecture & SOLID Mermaid diagrams
│   └── handoff/            Implementation handoffs
├── PRODUCT.md          Users, product rules, principles, accessibility bar
├── DESIGN.md           Design system ("Papan Jadwal Pelajaran")
├── docker-compose.yaml PostgreSQL and Redis for development
└── package.json        Root scripts
```

## Getting started

### Prerequisites

- [Bun](https://bun.sh) 1.2+
- Ruby 3.4+ with Bundler
- Go 1.27+
- PostgreSQL 16+ and Redis 7 (or Podman/Docker with Compose)
- Podman or Docker with Compose
- For the desktop app: [Tauri 2 prerequisites](https://v2.tauri.app/start/prerequisites/) (Rust and the platform WebView libraries)

Android (`apps/frontend/src-tauri/gen/android`) is initialized (`bun run dev:android`, requires Android SDK/NDK). iOS is not set up yet (`bun run dev:ios` requires macOS with Xcode).

### 1. Configure the environment

From the repository root:

```sh
cp .env.example .env
cp apps/backend/.env.example apps/backend/.env
cp apps/comms/.env.example apps/comms/.env
cp apps/frontend/.env.example apps/frontend/.env
```

Then make the shared secrets match:

- `POSTGRES_PASSWORD` and `REDIS_PASSWORD` in `.env` must match `DATABASE_URL` and `REDIS_URL` in `apps/backend/.env`.
- `JWT_SECRET` must be the same in `apps/backend/.env` and `apps/comms/.env`.
- `INTERNAL_SYNC_SECRET` must be the same in `apps/backend/.env` and `apps/comms/.env`.

Set a long random value for `JWT_SECRET`.

### 2. Install dependencies

```sh
bun install
bun install --cwd apps/frontend
cd apps/backend && bundle install
cd ../comms && go mod download
```

### 3. Start PostgreSQL and Redis

```sh
bun run db:up        # podman-compose
# or: docker compose up -d
```

### 4. Migrate and seed

```sh
cd apps/backend
bundle exec rake db:migrate
bundle exec rake db:seed
```

The seeder creates one small school (academic year 2026/2027, class 7A, rooms, subjects, schedules, students and teachers). All seeded accounts use the password `password123`:

| Account | Email | Role |
| --- | --- | --- |
| Admin/TU | `admin@example.com` | admin |
| Teacher | `guru@example.com` | teacher |
| Homeroom teacher | `wali@example.com` | teacher, homeroom of 7A |
| Staff | `staff@example.com` | staff |
| Student | `siswa@example.com` | student |

The other seeded students are `bagas@example.com`, `citra@example.com`, `dimas@example.com` and `eka@example.com`.

### 5. Run

Start the API and the desktop app:

```sh
bun run db:up
bun run dev:desktop
```

Or run the browser preview instead of the desktop shell:

```sh
bun run dev            # database + API + Vite preview at http://localhost:1420
```

The communication service is separate. Start it in another terminal:

```sh
cd apps/comms
go run .
```

It listens on TCP `9000`, UDP `9001` and the internal sync port `9002`. The Tauri client connects through `YAAA_COMMS_ADDR` in `apps/frontend/.env`; when testing on another device, use the machine's LAN IP instead of `127.0.0.1`.

To run the pieces separately:

```sh
# Ruby API
cd apps/backend && bundle exec puma -C config/puma.rb

# Frontend only
bun --cwd apps/frontend dev
```

The shipped client is the Tauri desktop app. The browser build and the Docker image are development previews.

## Environment variables

### Root `.env` (Compose)

| Variable | Purpose |
| --- | --- |
| `POSTGRES_PASSWORD` | PostgreSQL password |
| `REDIS_PASSWORD` | Redis password |

### `apps/backend/.env`

| Variable | Required | Purpose |
| --- | --- | --- |
| `RACK_ENV` | yes | `development`, `test` or `production` |
| `PORT` | no | Puma port, default `3000` |
| `PUMA_WORKERS` / `PUMA_MIN_THREADS` / `PUMA_MAX_THREADS` | no | Puma concurrency |
| `DATABASE_URL` | yes | PostgreSQL connection string |
| `JWT_SECRET` | yes | Secret used to sign access tokens |
| `REDIS_URL` | yes | Redis connection string |
| `ROOM_GEO_TTL` | no | Room geo cache TTL in seconds; `0` disables expiry |
| `UPLOAD_DIR` | no | Proof-file directory, default `storage/uploads` |
| `COMMS_INTERNAL_ADDR` | no | Internal sync bridge address, default `127.0.0.1:9002` |
| `INTERNAL_SYNC_SECRET` | no | Shared secret for `apps/comms` |

### `apps/comms/.env`

| Variable | Default | Purpose |
| --- | --- | --- |
| `COMMS_TCP_ADDR` | `:9000` | Raw TCP listener; use `:9000` for LAN devices |
| `COMMS_UDP_ADDR` | `:9001` | Unicast UDP listener; set empty for pure TCP |
| `COMMS_INTERNAL_ADDR` | `127.0.0.1:9002` | Ruby → Go sync listener |
| `COMMS_DB_PATH` | `data/comms.db` | SQLite database |
| `COMMS_UPLOAD_DIR` | `storage/uploads` | Attachment directory |
| `JWT_SECRET` | — | Must match the backend |
| `INTERNAL_SYNC_SECRET` | `dev-internal-secret` | Must match the backend |
| `RUBY_INTERNAL_URL` | `http://127.0.0.1:3000/api/internal/comms/snapshot` | Snapshot endpoint |

### `apps/frontend/.env`

| Variable | Purpose |
| --- | --- |
| `VITE_API_URL` | API base URL for the browser preview, default `http://localhost:3000/api` |
| `YAAA_API_BASE` | API base URL for Tauri; use a LAN IP when testing on a phone |
| `YAAA_COMMS_ADDR` / `YAAA_COMMS_UDP_ADDR` | Communication service addresses; use a LAN IP for another device |

## Testing

The backend test suite needs PostgreSQL and Redis running. It uses the `yaaa_test` database and Redis database 15, and every DB test runs in a rolled-back transaction.

```sh
bun run db:up

cd apps/backend
bundle exec rake test

cd ../frontend
bun run check    # svelte-check, must report 0 errors
bun test         # unit tests

cd ../comms
go test ./...
```

Frontend CI (`.github/workflows/frontend.yml`) runs `bun run check`, `bun test` and builds the nginx preview image. There is no backend or comms workflow yet.

## Database tasks

Run from `apps/backend`:

| Command | Purpose |
| --- | --- |
| `bundle exec rake db:migrate` | Apply migrations |
| `bundle exec rake db:rollback` | Roll back the last migration |
| `bundle exec rake db:fresh` | Rebuild the database from scratch |
| `bundle exec rake db:seed` | Seed the demo school |
| `bundle exec rake geo:warm` | Rebuild the Redis room geo index |
| `bundle exec rake attendance:mark_absent[2026-12-11]` | Mark absent for finished lessons; defaults to today |

Schedule `attendance:mark_absent` once a day in production.

## API and protocols

- Ruby API base URL: `http://localhost:3000/api`
- Health check: `GET /api/health`
- Auth: `Authorization: Bearer <JWT>`; device enrollment and signed student writes are documented in `docs/handoff/student-attendance.md` and `docs/handoff/tauri-rust-auth.md`.
- Communication wire protocol (`HKC1` TCP / `HKU1` UDP), server handlers and storage: `apps/comms/protocol/` (`frame.go`, `opcodes.go`, `udp.go`), `apps/comms/server/` and `apps/comms/service/`.

Every HTTP endpoint has a request in the Bruno collection at `docs/bruno/API yaaa`. Open it in [Bruno](https://www.usebruno.com/), set the `app_url` and `token` variables in the local environment, and use the Student, Teacher, Homeroom and Admin folders.

## Development workflow

- `main` is always runnable. Work on a `feat/...`, `fix/...`, `docs/...` or `chore/...` branch and open a pull request.
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/); UI copy is Bahasa Indonesia.
- Before a pull request: backend and comms tests green, `bun run check` reports 0 errors, and every changed screen is checked at phone and desktop widths in both themes.

See `docs/workflow.md` for the full checklist, `docs/architecture.md` for the request flow and screen-to-endpoint map, and `docs/backend-guide.md` for backend conventions.

## More documentation

| Document | Contents |
| --- | --- |
| `PRODUCT.md` | Users, product rules, principles, accessibility bar |
| `DESIGN.md` | The visual system and component rules |
| `docs/architecture.md` | Repository structure, request flow, screen map |
| `docs/backend-guide.md` | API behavior and backend conventions |
| `docs/workflow.md` | Setup, branches, commits, checks, CI |
| `docs/bruno/API yaaa` | Bruno API collection |
| `docs/diagrams/` | UML class, sequence, state, activity, ERD, architecture & SOLID diagrams |
| `apps/comms/protocol/` | Binary `HKC1` (TCP) & `HKU1` (UDP) wire protocol definitions |
| `docs/handoff/` | Student attendance, Tauri auth, teacher/homeroom API handoffs |
