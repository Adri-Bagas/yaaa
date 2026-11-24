# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

One SvelteKit SPA shipped through Tauri as a mobile app (Android/iOS) and a desktop app; the design language is the same on every target.

## Users

- **Students (SD to SMA/SMK)** check in for each lesson, see their attendance history and statistics, and submit excused/sick requests. Some use their own phone, some are helped by a teacher or a shared device, and the youngest may not own a phone.
- **Teachers** use a phone while teaching to watch who has checked in and correct a status, and a laptop/PC in the staff room for recaps, exports and approving excused/sick requests.
- **Homeroom teachers (wali kelas)** monitor attendance across every subject for their own class.
- **Administrative staff (TU/admin)** manage accounts, classes, schedules and academic years.

## Product Purpose

Replace paper attendance lists with a per-lesson check-in that is decided by the server clock, so students know exactly when they can check in and teachers get an accurate recap without manual work. Success: a student checks in within one action during the window, and a teacher can see and fix a lesson's attendance without paperwork.

## Positioning

Attendance is per lesson, not per day, with a strict window: present from 10 minutes before the lesson until it starts, late for the first 15 minutes, closed during the lesson, late again for 10 minutes after it ends, then absent automatically. Statuses are present, late, excused, sick and absent.

## Operating Context

- Indonesian schools; the interface language is Bahasa Indonesia and time is WIB.
- Check-in happens in the classroom at the start of each lesson, on a mix of personal phones and teacher-assisted or shared devices.
- Excused/sick requests cover one or more dates and may include a proof file (PDF, JPG, PNG up to 5 MB); teachers approve or reject them.
- Schedules are weekly per study group (kelas, e.g. 7A) with a subject, room and teacher.

## Capabilities and Constraints

- Backend: Ruby (Roda + Sequel) on PostgreSQL, JWT auth. Frontend: SvelteKit + Tailwind v4 inside Tauri.
- Built for students: check-in with window states, history, weekly classes, statistics and semester comparison, excused/sick requests, profile, light/dark theme.
- Not built yet: teacher, homeroom and admin screens; announcements; location verification; notifications.
- Semesters follow the Indonesian school year: Ganjil July to December, Genap January to June.
- This is a university OOP final project (UPNVJ); the original HCI design lives in the Figma file `oSFMKZDjYP2xA4hW2CQVGE` and is now a reference, not a binding look.

## Brand Commitments

- Product name: HadirKu. No logo has been commissioned; the current check-mark tile is a placeholder.

## Evidence on Hand

- No real schools, users, testimonials or usage numbers exist. Never show statistics or claims that are not computed from the user's own data.

## Product Principles

1. The server clock is the single source of truth; the interface always says which window state a lesson is in and why.
2. One action to check in, with an alternative to dragging for every gesture.
3. Usable by a primary-school child and a busy teacher alike: plain words, large targets, nothing that needs explaining twice.
4. Every status a teacher changes leaves a trace.

## Accessibility & Inclusion

- WCAG 2.2 AA: 4.5:1 text contrast, 44px touch targets, keyboard and screen-reader support, motion that respects `prefers-reduced-motion`.
- Young children and shared devices: avoid relying on reading speed, colour alone, or small text.
