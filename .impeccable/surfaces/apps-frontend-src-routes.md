---
version: 1
slug: "apps-frontend-src-routes"
primary_target: "apps/frontend/src/routes"
related_targets: []
---

# HadirKu app screens (student, then teacher)

Scope: every route in `apps/frontend/src/routes`. Visitor mode: Operate.
Audience and job: students (SD to SMA) check in per lesson and track attendance; teachers watch, correct and recap. Constraints: keep the slide-to-check-in gesture with a tap alternative, keep light/dark theme, WCAG 2.2 AA, 44px targets.
Avoid: childish, bureaucratic, AI-template, experimental.

## Direction contract

THESIS: The school day reads like the timetable taped to the classroom wall: jam ke-1 to ke-8 in a fixed time column, and each lesson's check-in window drawn on its own time strip. Refuses the category default of floating cards, a gradient hero metric and icon tiles.

OWN-WORLD: Chalkboard green (#1F4D3F) owns the top band and active nav only; a cool chalk-white ground, near-black ink, 1px rules for every divider, no decorative shadows. Muted karton tones mark subjects as small square tags. One spidol-red line marks "now". Status by shape and colour: solid present, hatched late, dotted closed. Lexend (self-hosted) with tabular figures for every time; replaced Atkinson Hyperlegible Next because its slashed zero made every time read as code.

STORY: A student opens the app, sees what jam it is, which lesson is open and until when, slides once, and sees the strip turn solid. A teacher sees the same timetable with counts per lesson.

FIRST VIEWPORT: Green band: day, date, kelas, and "Sekarang 06.52 · Jam ke-1 dimulai 8 menit lagi". Below, the timetable column: time pairs at left (62px), lessons at right separated by 1px rules; each time pair is headed by its period (ke-1, ke-2); the open lesson expands on white with its Garis Jendela, tick times and the slide control, and the strip fills solid in place after check-in. Bottom nav: Hari ini, Jadwal, Rekap, Saya.

FORM: Papan Jadwal Pelajaran, candidate 3 of 7 on the ordered list. seed:a7170fdb5c506fc6

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

Signature interaction: the Garis Jendela; its "now" needle moves with the clock and the strip fills solid on a successful check-in. Motion grammar: one 200ms ease-out fill, nothing else animates on entry; reduced motion removes it.

Memorable moment: sliding to check in turns the lesson's strip from a striped promise into a solid green bar.

Unresolved: teacher, homeroom and admin screens come next on this same system.
