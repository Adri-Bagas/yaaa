---
name: HadirKu
description: Per-lesson attendance that reads like the timetable taped to the classroom wall.
colors:
  chalkboard: "#1f4d3f"
  chalkboard-ink: "#f2f5ef"
  chalkboard-ink-soft: "#c4d6cb"
  action: "#1f4d3f"
  action-ink: "#ffffff"
  action-hover: "#163a2f"
  spidol-red: "#c8222a"
  chalk-ground: "#f2f5f4"
  paper-raised: "#ffffff"
  slate-sunken: "#e9ece6"
  rule: "#d9ded7"
  ink: "#17201c"
  ink-2: "#4b5650"
  ink-3: "#5f6a64"
  present: "#1f8a4c"
  present-ink: "#17683a"
  present-soft: "#e2f0e6"
  late: "#e19a32"
  late-ink: "#8a4b00"
  late-soft: "#fbebd2"
  leave: "#3e64a8"
  leave-ink: "#2d4f86"
  leave-soft: "#e3eaf5"
  absent: "#c0392b"
  absent-ink: "#a3201a"
  absent-soft: "#f9e3e0"
  karton-blue: "#5e8fc9"
  karton-mustard: "#d9a53b"
  karton-sage: "#6fa877"
  karton-terracotta: "#d0705f"
  karton-teal: "#4fa3a5"
  karton-tan: "#b9805a"
  karton-slate: "#8a8fa8"
typography:
  display:
    fontFamily: "Lexend, system-ui, sans-serif"
    fontSize: "56px"
    fontWeight: 700
    lineHeight: 1
    letterSpacing: "-0.025em"
    fontFeature: "\"tnum\""
  headline:
    fontFamily: "Lexend, system-ui, sans-serif"
    fontSize: "22px"
    fontWeight: 700
    lineHeight: 1.36
  title:
    fontFamily: "Lexend, system-ui, sans-serif"
    fontSize: "18px"
    fontWeight: 700
    lineHeight: 1.56
  body:
    fontFamily: "Lexend, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.5
    fontFeature: "\"tnum\""
  body-sm:
    fontFamily: "Lexend, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.43
    fontFeature: "\"tnum\""
  label:
    fontFamily: "Lexend, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 600
    lineHeight: 1.5
  caption:
    fontFamily: "Lexend, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 600
    lineHeight: 1.33
    fontFeature: "\"tnum\""
rounded:
  tag: "2px"
  strip: "3px"
  chip: "6px"
  control: "8px"
  card: "12px"
  pill: "9999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  gutter: "20px"
  section: "32px"
  time-column: "68px"
  control-height: "48px"
  row-height: "56px"
components:
  band-header:
    backgroundColor: "{colors.chalkboard}"
    textColor: "{colors.chalkboard-ink}"
    typography: "{typography.headline}"
    padding: "20px 20px 20px"
  timetable-row:
    backgroundColor: "{colors.chalk-ground}"
    textColor: "{colors.ink}"
    padding: "16px 20px 16px 12px"
  timetable-row-open:
    backgroundColor: "{colors.paper-raised}"
    textColor: "{colors.ink}"
  list-row:
    backgroundColor: "{colors.chalk-ground}"
    textColor: "{colors.ink}"
    height: "{spacing.row-height}"
    padding: "0 20px"
  list-row-hover:
    backgroundColor: "{colors.paper-raised}"
  button-primary:
    backgroundColor: "{colors.action}"
    textColor: "{colors.action-ink}"
    rounded: "{rounded.control}"
    height: "{spacing.control-height}"
    padding: "0 16px"
  button-primary-hover:
    backgroundColor: "{colors.action-hover}"
  button-secondary:
    backgroundColor: "{colors.paper-raised}"
    textColor: "{colors.ink}"
    rounded: "{rounded.control}"
    height: "{spacing.control-height}"
    padding: "0 16px"
  button-secondary-hover:
    backgroundColor: "{colors.slate-sunken}"
  button-text:
    textColor: "{colors.action}"
    typography: "{typography.body-sm}"
    height: "{spacing.control-height}"
    padding: "0 12px"
  input:
    backgroundColor: "{colors.paper-raised}"
    textColor: "{colors.ink}"
    rounded: "{rounded.control}"
    height: "{spacing.control-height}"
    padding: "0 12px"
  status-chip-present:
    backgroundColor: "{colors.present-soft}"
    textColor: "{colors.present-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.chip}"
    padding: "2px 8px"
  status-chip-late:
    backgroundColor: "{colors.late-soft}"
    textColor: "{colors.late-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.chip}"
    padding: "2px 8px"
  status-chip-leave:
    backgroundColor: "{colors.leave-soft}"
    textColor: "{colors.leave-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.chip}"
    padding: "2px 8px"
  status-chip-absent:
    backgroundColor: "{colors.absent-soft}"
    textColor: "{colors.absent-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.chip}"
    padding: "2px 8px"
  segmented:
    backgroundColor: "{colors.slate-sunken}"
    rounded: "{rounded.control}"
    padding: "4px"
  segmented-option:
    textColor: "{colors.ink-2}"
    rounded: "{rounded.chip}"
    height: "40px"
    padding: "0 12px"
  segmented-option-checked:
    backgroundColor: "{colors.paper-raised}"
    textColor: "{colors.ink}"
  nav-tab:
    backgroundColor: "{colors.paper-raised}"
    textColor: "{colors.ink-2}"
    typography: "{typography.label}"
    height: "{spacing.row-height}"
  nav-tab-active:
    textColor: "{colors.ink}"
  slide-check-in:
    backgroundColor: "{colors.slate-sunken}"
    rounded: "{rounded.pill}"
    height: "60px"
  empty-state:
    textColor: "{colors.ink-2}"
    rounded: "{rounded.card}"
    padding: "24px"
  alert-error:
    backgroundColor: "{colors.absent-soft}"
    textColor: "{colors.absent-ink}"
    rounded: "{rounded.control}"
    padding: "12px"
---

# Design System: HadirKu

## Overview

**Creative North Star: "Papan Jadwal Pelajaran"**

The school day is drawn as the timetable taped to the classroom wall. A chalkboard-green band at the top carries the day, the clock and what happens next; below it, a fixed time column on the left and lessons on the right, every row closed by a 1px rule. Nothing floats. The one lesson that is open steps forward onto white paper and shows its check-in window as a drawn time strip, the Garis Jendela, with a spidol-red needle for "now".

The density is that of a printed schedule: compact rows, plain words, figures that line up. Status is told by shape first and colour second (solid present, hatched late, outlined leave, crossed absent, dotted closed), so it reads for a child, on a cheap screen, or without colour vision. Motion is a single act: the strip fills solid in 200ms when a check-in succeeds.

The system rejects the attendance-app default of floating cards, a gradient hero metric and icon tiles. Light and dark themes share one structure; dark swaps the chalk ground for a near-black slate and keeps the band.

**Key Characteristics:**
- Chalkboard-green top band; chalk-white ground; near-black ink.
- Rows on 1px rules instead of cards; a 68px time column with tabular Indonesian times (07.00).
- Status marks that differ in shape, never in colour alone.
- Small square karton tags identify subjects.
- Flat: no shadows anywhere.
- One 200ms ease-out fill is the only animation.

## Colors

A restrained chalkboard palette: one deep green for structure and action, one red for "now", four status families, and seven muted karton tones for subjects.

### Primary
- **Chalkboard Green** (`chalkboard`): the top band on every screen (tab headers, sub-page headers, onboarding and splash). Text on it is Chalk (`chalkboard-ink`) for titles and figures and Soft Chalk (`chalkboard-ink-soft`) for secondary lines.
- **Action Green** (`action`, hover `action-hover`): primary buttons, the slide knob, text links, focus rings, the caret, and the marks that say "active" or "current": the active-tab marker and the current-month and current-semester chart bars. In light mode it is the same green as the band; in dark mode it splits into a pale mint (#8dcbad, ink #0f1a15, hover #a6d8bf) so actions stay visible against the dark band and ground.

### Secondary
- **Spidol Red** (`spidol-red`, dark #ff6b6b): the "now" needle on the Garis Jendela and nothing else.

### Tertiary
- **Status families**, each a trio of mark / ink / soft ground:
  - **Present Green** (`present`, `present-ink`, `present-soft`): solid marks, the filled strip, the on-time segment, progress bars at or above 75%, the slide trail, text selection.
  - **Late Amber** (`late`, `late-ink`, `late-soft`): the hatched late segment and late marks, always as the 135deg hatch.
  - **Leave Blue** (`leave`, `leave-ink`, `leave-soft`): izin and sakit share it; their mark is an outlined square.
  - **Absent Red** (`absent`, `absent-ink`, `absent-soft`): crossed outlined square, error alerts, and the destructive logout button text.
  - In dark mode only the `-ink` and `-soft` members change (present-ink #8fd3a8 / soft #183526, late-ink #f1be73 / soft #3a2a12, leave-ink #a9c1ea / soft #1d2a40, absent-ink #f2a29b / soft #3d1d1a); the mark colours stay.
- **Karton tones** (`karton-blue` through `karton-slate`): subject identity, hashed from the subject name so a subject always gets the same tone. They live in `lib/time.ts`, not in the theme, and have no dark variants.

### Neutral
- **Chalk Ground** (`chalk-ground`, dark #111815): the page.
- **Paper White** (`paper-raised`, dark #19221e): the open lesson row, inputs, secondary buttons, bottom nav, row hover.
- **Slate Sunken** (`slate-sunken`, dark #0c120f): segmented-control trough, slide track, progress-bar track.
- **Rule** (`rule`, dark #2b3631): every divider, every input border, the time column's left edge.
- **Ink** (`ink`, dark #e7ede9): titles, subjects, times. **Ink 2** (`ink-2`, dark #a8b4ad): secondary lines and unselected controls. **Ink 3** (`ink-3`, dark #94a099): end times, ticks, hints, chevrons.

### Named Rules
**The Chalkboard Rule.** Chalkboard green is structure: it is the top band and nothing else. It never fills cards, chips, marks or decorative areas; anything that marks "active" or "current" uses Action Green, which stays visible in both themes.

**The One Red Line Rule.** Spidol red marks "now" and only "now". Errors use Absent Red, which is a different token.

**The Karton Tag Rule.** Subject tones appear only as 10px square tags (`rounded.tag`) beside the subject name. Never as text colour, row fill or chart colour.

## Typography

**Display Font:** Lexend (self-hosted variable woff2, weights 300 to 700, with system-ui fallback)
**Body Font:** Lexend
**Label/Mono Font:** Lexend with tabular figures

**Character:** One humanist, reading-proficiency face for everything. Weight carries hierarchy: bold for titles, subjects and start times, semibold for labels and actions, regular for running text. Lexend replaced Atkinson Hyperlegible Next because its slashed zero made every time read as code.

### Hierarchy
- **Display** (700, 56px, line-height 1, -0.025em): the live clock on the check-in screen. One per screen at most.
- **Headline** (700, 22px): the band title on the four main tabs. Sub-page bands use Title.
- **Title** (700, 18px): sub-page band titles, the day number in history rows, summary sentences. 20px bold is used for check-in result lines.
- **Body** (400, 16px): subject names (in bold), list-row labels (in semibold), buttons (in semibold). Input text is 15px.
- **Body small** (400, 14px): the workhorse for secondary lines, room/teacher meta, section headings (in semibold), band sub-lines.
- **Label** (600, 13px): status chips, nav tabs, chart values, hint lines (regular weight for hints).
- **Caption** (600, 12px): the period label ("ke-1") above a time and the strip tick times. Nothing else goes this small.

Onboarding uses one-off larger sizes (40px wordmark, 30px and 24px step titles); they are not part of the ramp.

### Named Rules
**The Timetable Figures Rule.** Every number is tabular (`font-variant-numeric: tabular-nums` on body). Times use the Indonesian dot, 07.00, never 07:00. Start time bold in Ink, end time regular in Ink 3, stacked.

**The No-Shouting Rule.** No uppercase, no tracking, no eyebrow labels. Section headings are 14px semibold in Ink 2, sentence case.

## Layout

A single mobile column, max 430px wide, centred on every viewport; on desktop the band runs full width and the column sits in the middle of the chalk ground. No breakpoints change the structure. Band content aligns to a 390px measure inside 20px padding so it lines up with the list text below.

- **Gutter:** 20px left and right (`spacing.gutter`) for headers, section headings and rows.
- **Timetable grid:** a 68px time column (`spacing.time-column`) + a content column with a 1px left rule and 12px inset; optional right column for a percentage or chip. Rows pad 16px top and bottom; history rows are a fixed 64px; link-list rows 56px.
- **Section stack:** 24 to 32px between sections on summary screens; 20px between form fields; 6px between a field label and its input.
- **Lists run edge to edge**: a 1px top rule on the list, a 1px bottom rule on every row, no side margins.
- **Bottom nav** is fixed; content reserves 96 to 112px at the bottom.
- **Targets:** interactive elements are at least 44px tall (48px controls, 56px nav and list rows, 60px slide track).

### Named Rules
**The 1px Rule.** Every division is a 1px `rule` line. Lists are rows on rules, never stacks of cards with gaps.

**The Time Column Rule.** Anything scheduled sits in the 68px left column with its period above it; teacher screens use the same column so student and teacher timetables align.

## Elevation & Depth

Flat. There is no box-shadow anywhere in the build. Depth is tonal: Slate Sunken troughs (segmented control, slide track, progress tracks) sit below the Chalk Ground, and Paper White steps forward for the open lesson, inputs, the bottom nav and hovered rows. The band is a colour field, not a layer.

### Named Rules
**The Flat Wall Rule.** Nothing casts a shadow. To bring something forward, put it on Paper White; to make a well, use Slate Sunken.

## Shapes

Mostly square, softened. Controls and buttons use gently rounded corners (`rounded.control`); static containers such as empty states and explainer figures use `rounded.card`; status chips and segmented options `rounded.chip`; the Garis Jendela and chart bars `rounded.strip`; tags and status marks are near-square (`rounded.tag`). Full pills are reserved for the slide track and knob, the back button hit area, toggles and thin progress bars. Borders are always 1px `rule`, except the 1.5px outline of leave and absent marks. Dashed 1px borders mean "nothing here yet" (empty states) or "drop a file here" (upload, in Ink 3).

## Components

### Band Header
The chalkboard top of every screen.
- **Tab header** (Hari ini, Jadwal, Rekap, Saya): headline title, optional 14px Soft Chalk sub-line, optional slot 16px below (a segmented control). 20px padding, safe-area aware top.
- **Page header** (sub-pages): 48px round back button (hover white 10%) + title (18px bold, truncates) + optional 13px sub-line; optional slot below.
- **Home band**: date as headline, kelas at right, then "Sekarang **07.32** · next action" and an attendance sentence, figures bold in Chalk.

### Timetable Row (signature)
A two-column grid row on rules: time column (period caption, bold start, regular Ink 3 end) and a content column with a 1px left rule. Content: a 10px karton tag + bold subject, then a 14px Ink 2 meta line (room, window state or status chip + check-in time).
- **Open row:** background Paper White; shows the Garis Jendela and the Slide Check-In below the meta line.
- **Link variant** (weekly schedule): the whole row is the link, hover Paper White, with a right column of bold percentage over a 13px "x/y hadir".
- For teachers: keep the grid and put counts in the right column; do not change the column widths.

### Garis Jendela (signature)
The lesson's check-in window as a 12px (20px large) strip with a 1px rule border and `rounded.strip`: solid Present Green (on time), Late Amber hatch, Ink 3 dots (closed during the lesson), hatch again (late after). A 2px Spidol Red needle marks now and overhangs the strip by 4px. Tick times in 12px Ink 3 below (start/end; the large size shows all five). On check-in the Present overlay scales from the left to full width (200ms, `cubic-bezier(0.22, 1, 0.36, 1)`) and the needle disappears. It carries a full spoken summary as its accessible name.

### Status Marks and Chips
- **Mark** (10 to 12px, `rounded.tag`): present solid, late hatched, leave (izin/sakit) 1.5px outline, absent 1.5px outline crossed by a diagonal. Decorative (aria-hidden); the label beside it carries meaning.
- **Chip:** mark + label, the status's soft ground and ink, label typography, `rounded.chip`, 2px by 8px padding. The label is always present; colour is never alone.

### Segmented Control
A native radio group: Slate Sunken trough with 4px padding and `rounded.control`; options 40px tall, semibold 14px, Ink 2; the checked option lifts to Paper White in full Ink. Keyboard focus draws a 2px Action outline around the option. Used for day pickers and filters, in the band slot or on the page.

### Buttons
- **Shape:** gently rounded (`rounded.control`), 48px tall, semibold.
- **Primary:** Action Green fill, Action Ink text, full width in forms; hover Action Hover; disabled 60% opacity.
- **Secondary / row button:** Paper White with a 1px rule border; hover Slate Sunken. Navigational ones put a chevron at the right in Ink 3. The destructive variant keeps this shape with Absent Ink text and Absent Soft hover.
- **Text button:** Action Green semibold 14px, 44 to 48px hit area, hover underline or Slate Sunken.
- **Focus:** 2px Action outline, 2px offset, globally.

### Slide Check-In
A 60px pill track (Slate Sunken, 1px rule) with a 52px Action Green round knob holding the double-chevron. Dragging past 90% or a single tap on the knob submits; a Present Soft trail follows the knob; on failure the knob slides back (200ms ease-out). A 13px Ink 3 hint below always states the tap alternative.

### Inputs / Fields
- **Style:** 48px, Paper White, 1px rule border, `rounded.control`, 15px text, Ink 3 placeholder. Label above in 14px semibold.
- **Focus:** border turns Action and a 2px Action outline appears.
- **Error:** an Absent Soft alert block with Absent Ink semibold text (`role="alert"`), placed under the form or the action.

### Navigation
Text-only bottom bar: four equal 56px tabs (Hari ini, Jadwal, Rekap, Saya) on Paper White with a 1px top rule. Label typography; inactive Ink 2, active Ink with a 32px by 3px Action Green marker at the top edge.

### List Rows
Link lists (profile, settings) are 56px rows on rules, 20px padding, semibold label, Ink 3 chevron at right, hover Paper White. History rows add the 68px date column (bold day number, 13px weekday) and a status chip at right.

### Empty State
A dashed 1px rule box, `rounded.card`, 24px padding, centred 14px Ink 2 text, optionally a bold first line and a text button.

## Do's and Don'ts

### Do:
- **Do** put every scheduled thing in the 68px time column with Indonesian dot times (07.00) in tabular figures.
- **Do** separate rows with 1px `rule` lines and run lists edge to edge.
- **Do** pair every status colour with its StatusMark shape and a text label.
- **Do** bring the active item forward with Paper White, never with a shadow.
- **Do** keep controls at least 44px tall (48px buttons and inputs).
- **Do** give every gesture a tap alternative and say so in a hint line.
- **Do** limit motion to the 200ms ease-out fill, removed under reduced motion.

### Don't:
- **Don't** use box-shadows, gradients or floating cards for lists.
- **Don't** use Spidol Red for anything but the "now" needle.
- **Don't** use karton tones as text, fills or chart colours.
- **Don't** use icon tiles or a tab bar with icons; navigation is text.
- **Don't** add uppercase kickers or eyebrow labels above headings.
- **Don't** write times with a colon.
- **Don't** paint a mark in Chalkboard Green; in dark mode the band (#173a2f) is a surface tone below 3:1 against the ground and Paper White. Marks use Action Green.
