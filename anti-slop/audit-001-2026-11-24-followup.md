# Follow-up: audit antislop 001 · 2026-11-24

All 26 findings were approved. They were fixed as part of the "Papan Jadwal Pelajaran" redesign on branch `feat/redesign-jadwal`. Evidence comes from code, measured contrast, and headless Chrome renders at 390 and 360 px (light and dark) against a mock API with synthetic data.

| # | Status | What changed |
|---|---|---|
| 1 | Fixed | Bottom nav is text-only. Inactive labels use `ink-2` `#4b5650`, 6.97:1 on the ground colour. |
| 2 | Fixed | Dark theme has its own action colour `#8dcbad`: 9.68:1 on the ground, 8.75:1 on raised surfaces. |
| 3 | Fixed | No more gradients. Text on the green band is 8.71:1 (secondary text 6.31:1), and button text is 9.58:1. |
| 4 | Fixed | Chips use status ink on status soft colours, measured 5.8 to 6.7:1 in light and 7.5 to 8.1:1 in dark. |
| 5 | Fixed | Every link and button has a hover state: a tone step, an underline or a darker fill. |
| 6 | Fixed | The base layer gives `cursor: pointer` to every enabled control and `not-allowed` to disabled ones. |
| 7 | Fixed | Tabs and radios use the native radio-based `Segmented` control, so arrow keys work. No ARIA overrides. |
| 8 | Fixed | The decorative bell is removed. |
| 9 | Fixed | Controls are at least 44 px tall: segments 40 px plus 4 px padding, buttons and links 48 px, rows 56–64 px, back button 48 px, switch row 64 px. |
| 10 | Fixed | The Launch screen shows a labelled sample timetable ("Contoh") and no percentages. |
| 11 | Fixed | The tutorial copy no longer claims "real-time". |
| 12 | Fixed | Every route sets its own `<title>`. Beranda has an `h1` (the date). |
| 13 | Partly | Click-through done against the mock: check-in from the row and from Presensi, filters, day switch, search, theme switch, logout links. No console errors. **Still not run against the real backend**, because Postgres does not start on this machine. |
| 14 | Fixed | No gradients anywhere. Surfaces are flat. |
| 15 | Fixed | No coloured or decorative shadows. |
| 16 | Fixed | The four tiles are removed. Their destinations live in the nav, in Saya and in context links. |
| 17 | Fixed | One authored inline icon set (`lib/ui/Icon.svelte`: back, next, check, plus, search, slide). The Figma icons are deleted. |
| 18 | Fixed | Font is Lexend, self-hosted. It was designed for reading proficiency (young pupils) and its numerals are plain. |
| 19 | Fixed | Decorative circles removed. |
| 20 | Fixed | No hero metric. Totals read as sentences. |
| 21 | Fixed | Radius hierarchy: controls 8 px, cards 12 px, round only where the shape carries meaning (slider, switch). |
| 22 | Fixed | Identity motif is the classroom timetable plus the Garis Jendela strip with a red "now" needle. |
| 23 | Fixed | The coloured left stripe is replaced by a small subject square and the time column rule. |
| 24 | Fixed | Themed `::selection`, caret colour, focus ring and tabular figures. |
| 25 | Fixed | Status soft colours have dark-theme values. |
| 26 | Pending | Reasons are written in the direction contract (`.impeccable/surfaces/apps-frontend-src-routes.md`). DESIGN.md is written after the finish review. |

One-line reasons (R-31):
- **Green band:** chalkboard green carries the classroom wall and is used only for the shell and the active tab.
- **Timetable column:** the school day is a timetable, so the main screen is one.
- **Garis Jendela:** the per-lesson window is the product's mechanism, and it is drawn rather than described.
- **Status shapes:** solid, hatched, outlined and crossed marks let status read without colour.
- **Lexend:** chosen for legibility for young readers. Plain zeros keep times readable.
