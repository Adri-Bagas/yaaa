# Project structure

## Repository

```
yaaa/
├── apps/
│   ├── frontend/          Tauri + SvelteKit app (students, teachers, wali kelas, TU)
│   └── backend/           Ruby API starter (auth, users), see docs/backend-guide.md
├── docs/
│   ├── backend-guide.md   What the API must do and how to build it
│   ├── openapi.yaml       The API contract the frontend uses
│   ├── architecture.md    This file
│   ├── workflow.md        Setup, branches, commits, checks, CI
│   ├── design-directions.md   The visual directions considered and why one was picked
│   ├── design/            Screen plans (teacher, homeroom and admin)
│   └── handoff/           Prompts used to hand work to coding agents
├── PRODUCT.md             Users, product rules, principles, accessibility bar
├── DESIGN.md              The design system ("Papan Jadwal Pelajaran"); .impeccable/design.json is its machine-readable twin
├── .impeccable/           Design tooling state: direction contract, decision mocks
├── anti-slop/             UI audit and its follow-up
├── docker-compose.yaml    PostgreSQL for development
└── package.json           Root scripts: db:up, dev, dev:desktop, dev:android
```

## How the pieces talk

```
Tauri shell (desktop / Android / iOS)
  └── SvelteKit SPA (ssr = false, adapter-static)
        └── fetch  http://localhost:3000/api   (VITE_API_URL)
              Authorization: Bearer <JWT>
              └── Ruby API (Roda)
                    └── PostgreSQL
```

- The API is stateless. The JWT carries the user id. Roles are worked out on every request.
- The **server clock is the single source of truth**. Teacher screens get `now` from the API and tick it forward on the device (`src/lib/servertime.ts`). Check-in status is decided only by the server.
- Files that need the token (proof uploads, CSV export) are fetched as blobs with `apiBlob`, because a plain link cannot send the header.

## Frontend (`apps/frontend/src`)

```
app.css                 Design tokens (Tailwind v4 @theme), light and dark, base layer
app.html                Loads the self-hosted Lexend font
lib/
├── api.ts              fetch wrapper, session (token + user in localStorage), shared types
├── auth.ts             requireLogin, handleError, logout
├── roles.ts            homeFor(roles), requireRole(...)
├── servertime.ts       Server wall clock helpers
├── time.ts             07.00 formatting, day names, dates, subject colour
├── attendance.ts       Status labels and tones
├── stats.ts            Totals per month and semester (tested: stats.test.ts)
├── teacher.ts          Types for teacher and homeroom endpoints, request labels
├── admin.ts            Types and calls for /admin
├── theme.ts, onboarding.ts
├── ui/                 Shared components: WindowStrip, SlideCheckIn, StatusMark, StatusChip,
│                       Segmented, TabHeader, AppHeader, AppNav, Icon
├── teacher/            LessonRow, Counts, Roster, RequestDetail, nav
└── admin/              Section, form helpers
routes/
├── /                   Splash, then /mulai (onboarding), /tutorial, /login
├── Student             /beranda, /presensi/[id], /kelas, /kelas/[id], /riwayat, /statistik,
│                       /statistik/semester, /izin, /pengajuan, /cari, /profil, /profil/pengaturan
├── Teacher             /guru, /guru/pelajaran/[id], /guru/pengajuan, /guru/pengajuan/[id],
│                       /guru/wali, /guru/wali/hari/[date], /guru/saya
└── TU                  /admin, /admin/{tahun-ajaran,kelas,siswa,guru,mapel,ruang,jadwal,akun}
```

After login, `homeFor(roles)` sends students to `/beranda`, teachers and wali kelas to `/guru`, and TU-only accounts to `/admin`. Each page calls `requireLogin` or `requireRole` before it loads data.

### Which screen uses which endpoint

| Screen | Endpoints |
|---|---|
| Login | `POST /auth/login` |
| Beranda | `GET /users/me`, `GET /schedules/today`, `GET /schedules`, `GET /attendances`, `POST /attendances` |
| Presensi | `GET /schedules/today`, `POST /attendances` |
| Kelas, Kelas detail | `GET /schedules`, `GET /schedules/:id` |
| Riwayat | `GET /attendances` |
| Statistik | `GET /attendances`, `GET /schedules` |
| Cari | `GET /schedules` |
| Izin, Pengajuan | `POST /attendance-requests`, `GET /attendance-requests` |
| Guru hari ini, Pelajaran | `GET /teacher/today`, `GET /teacher/schedules/:id/roster`, `PUT /teacher/attendances` |
| Guru pengajuan | `GET /teacher/requests`, `GET /teacher/requests/:id`, `/file`, `/approve`, `/reject` |
| Wali kelas | `GET /homeroom/groups`, `/recap`, `/recap.csv`, `/days/:date` |
| TU | `/admin/*` |

## Design system in one paragraph

Read [DESIGN.md](../DESIGN.md) before you change any screen. The school day is drawn as a timetable:
- a chalkboard-green band header (`#1f4d3f`) over a cool ground (`#f2f5f4`);
- rows on 1px rules, with a time column labelled `ke-N`;
- a text-only bottom nav;
- the lesson's check-in window drawn as the **Garis Jendela** strip: solid for on time, hatched for late, dotted for closed, with a red needle for now.

Status is read by shape as well as colour: present is solid, late hatched, leave outlined, absent crossed. The font is Lexend. Surfaces are flat, with no gradients or decorative shadows, and there are light and dark themes. Teacher and TU screens use the same system. At 1024px and wider they switch to real two-pane or table layouts.
