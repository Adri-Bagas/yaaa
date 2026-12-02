# Design directions for HadirKu

Record of the visual-direction round held on 2026-11-24, so any option can be built later as its own version.

- Chosen: **Papan Jadwal Pelajaran**, built on branch `feat/redesign-jadwal`.
- Baseline (the original Figma/HCI look): branch `feat/hadirku-student-app`, commit `2739475`.
- Seed reference for this round: `seed:a7170fdb5c506fc6` (impeccable `concept-seed --scope direction --mode operate`).
- First-screen sketches (390×844) and the full option payload live in `.impeccable/mocks/decision/`.

## How to build another version

1. Branch from the baseline: `git checkout -b feat/redesign-<name> feat/hadirku-student-app`.
2. Keep logic, API calls and state (`src/lib/api.ts`, `auth.ts`, `stats.ts`, `attendance.ts`); replace only the presentation layer.
3. Use the option's sketch below as the first-viewport target and its palette and signature move as the contract.

## Options

| Option | Sketch | Palette | Signature move | Why it was or wasn't chosen |
|---|---|---|---|---|
| **Papan Jadwal Pelajaran** (chosen) | `assigned.html` | `#1F4D3F` hijau papan shell, `#F6F7F4` ground, `#17201C` ink, `#D7262E` "now" line, muted subject tags | The day as a classroom timetable (jam ke-1..8 column); each open lesson shows a *Garis Jendela*: the check-in window drawn as a time strip (solid present, hatched late, dotted closed) with a red "now" needle | Rolled by the seed; strongest fit for per-lesson windows |
| **Seragam Jenjang** | `model-pick.html` | white, `#B3242B` SD red, `#1F3F8A` SMP blue, `#6B7178` SMA grey, `#1A1D21` ink | Shell colour follows the student's school level; an embroidered-name-tag profile card | Most familiar; SMP blue drifts toward a generic blue app |
| **Papan Penunjuk Bandara** | `challenger-wayfinding.html` | `#FFD100` yellow, `#111111`, white | Only the next decision is monumental: room number and minutes until check-in opens | Clearest "what's next", but doesn't read as school; full yellow is tiring |
| **Aplikasi Konsumen Hangat** | `challenger-warm.html` | `#F4EFE8` warm ground, white cards, `#E2572B` action-only accent | One saturated colour only on things you can press | Clear and friendly, but generic once the name is swapped |
| **Standar kategori** | `canon.html` | white, `#111827`, `#2563EB` | None: the usual school-app layout done neatly | The safe exit; indistinguishable from competitors |

Declined catalog worlds (no sketch), with the one discipline the chosen direction kept from each:

- Rel Garis Emisi: state shown by line form (solid, hatched, dotted), not colour alone.
- Spesimen Grid Crouwel: the timetable grid as a visible frame.
- Rel Tengah Buku Referensi: one disciplined 1px rule system, no decorative shadows.
- Feed Vertikal: one lesson owns the Presensi screen.
