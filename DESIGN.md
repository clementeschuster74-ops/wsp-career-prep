---
name: WSP Interview Prep
description: Wall Street Prep's interview prep workspace; a quiet desk where the question and the next action come first.
colors:
  prep-cyan: '#06709e'
  prep-cyan-soft: '#e3f1f8'
  progress-green: '#1f744c'
  progress-green-soft: '#e3f1ea'
  meter: '#0a89c4'
  page: '#f6f8f9'
  surface: '#ffffff'
  sidebar: '#ffffff'
  row: '#eef1f4'
  tab: '#e6eaee'
  ink-strong: '#0f1318'
  ink: '#1f242b'
  muted: '#58626b'
  card-body: '#58626b'
  card-border: '#dfe3e7'
  card-border-hover: '#c4cace'
  field-border: '#dadfe4'
  control-border: '#76828c'
  tier-always: '#da5233'
  level-easy: '#3fb27f'
  level-medium: '#e0a42c'
  level-hard: '#e0605a'
  prep-cyan-dark: '#86d3f7'
  prep-cyan-soft-dark: '#12354a'
  progress-green-dark: '#8cd6ab'
  progress-green-soft-dark: '#1d3a2c'
  page-dark: '#0f1216'
  surface-dark: '#1b2025'
  sidebar-dark: '#15191e'
  row-dark: '#222830'
  ink-strong-dark: '#f2f4f6'
  ink-dark: '#e6e9ed'
  muted-dark: '#c2c9d0'
  card-border-dark: '#262b31'
typography:
  display:
    fontFamily: 'Inter, ui-sans-serif, system-ui, sans-serif'
    fontSize: 'clamp(52px, 9vw, 96px)'
    fontWeight: 600
    lineHeight: 1.02
    letterSpacing: '-0.04em'
  headline:
    fontFamily: 'Inter, ui-sans-serif, system-ui, sans-serif'
    fontSize: '28px'
    fontWeight: 600
    lineHeight: '36px'
    letterSpacing: '-0.035em'
  title:
    fontFamily: 'Inter, ui-sans-serif, system-ui, sans-serif'
    fontSize: '15px'
    fontWeight: 600
    letterSpacing: '-0.015em'
  body:
    fontFamily: 'Inter, ui-sans-serif, system-ui, sans-serif'
    fontSize: '13px'
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: 'Inter, ui-sans-serif, system-ui, sans-serif'
    fontSize: '12px'
    fontWeight: 500
rounded:
  sm: '6px'
  md: '8px'
  lg: '12px'
  card: '16px'
  full: '9999px'
spacing:
  gutter: 'clamp(28px, 3.5vw, 64px)'
  content-max: '1120px'
components:
  button-primary:
    backgroundColor: '{colors.ink-strong}'
    textColor: '{colors.page}'
    rounded: '{rounded.full}'
    padding: '0 14px'
    height: '36px'
  button-primary-hover:
    backgroundColor: '{colors.ink}'
  button-brand:
    backgroundColor: '{colors.prep-cyan}'
    textColor: '{colors.page}'
    rounded: '{rounded.full}'
    padding: '0 14px'
    height: '36px'
  button-secondary:
    backgroundColor: '{colors.surface}'
    textColor: '{colors.ink}'
    rounded: '{rounded.full}'
    padding: '0 14px'
    height: '36px'
  button-secondary-hover:
    backgroundColor: '{colors.row}'
  topic-tab:
    backgroundColor: '{colors.row}'
    textColor: '{colors.card-body}'
    rounded: '{rounded.md}'
    height: '36px'
  topic-tab-selected:
    backgroundColor: '{colors.surface}'
    textColor: '{colors.ink-strong}'
  nav-item-active:
    backgroundColor: '{colors.prep-cyan-soft}'
    textColor: '{colors.prep-cyan}'
    rounded: '{rounded.md}'
  input-search:
    backgroundColor: '{colors.surface}'
    textColor: '{colors.ink}'
    rounded: '{rounded.md}'
    height: '38px'
---

# Design System: WSP Interview Prep

## Overview

**Creative North Star: "The Analyst's Desk"**

A quiet, well-ordered workspace where a candidate sits down to practice. Neutral, faintly
blue-grey paper surfaces; near-black ink; Prep Cyan used sparingly, like a highlighter, for what is
selected or current, and Progress Green only where something is done or improving. The question in front of the learner and the next action
always outrank the chrome, the brand and any decoration.

Density is that of a working tool, not a marketing page: small, precise Inter type (mostly 12 to
14px), hairline borders, rows separated by dividers rather than boxed into cards, and one 1120px
content column inside generous fluid gutters. It reads as an official Wall Street Prep product:
direct, rigorous, calm, practical. Every color and component has a dark-theme twin of the same
name, so both themes are first-class.

**Key Characteristics:**

- Neutral paper and ink; cyan carries selection and the brand mark, green only progress; neither fills space.
- Flat at rest; depth comes from tonal steps (page, surface, row, tab), not shadows.
- Small, exact type with tight negative tracking on headings.
- Refined and restrained controls: gentle 6 to 12px corners, hairline borders.
- Light and dark themes are the same tokens, redefined under `.dark`.

## Colors

A near-monochrome cool blue-grey neutral system with one cyan accent (Wall Street Prep's own cyan family, darkened for contrast) and a green kept for progress only.

### Primary

- **Prep Cyan** (#06709E; dark #86D3F7): the brand accent. Page-title icons, the selected tab
  underline, the active sidebar item's text, links, the caret, the focus ring
  (`--color-focus`, the same value) and the key actions (Reveal, Next, Send, mock interview start).
  Token `--color-brand`; the code is the source of truth. Darkened from Scott's cyan so text on it
  keeps 4.5:1.
- **Prep Cyan Soft** (#E3F1F8; dark #12354A): the quiet fill behind selected things: active
  sidebar item, the selected role, text selection.
- **Meter Cyan** (#0A89C4; dark #5CC0EE, charts #0A89C4; dark #4AAEE3): the generic meters and chart
  marks (`--color-meter`, `--color-chart`), and the Often asked icon (`--color-tier-usually`).
- **Wall Street Prep Gradient** (#0447A6, dark #2F7FE6, to #1098D0 at 55% and #66F2B0;
  `--color-wsp-from/via/to`, `.bg-wsp`, `useWspGradient()` for SVG): only on Home's level bar,
  progress bars and weekly goal ring. Never on a card or a button.
- **Progress Green** (#1F744C; dark #8CD6AB) and **Progress Green Soft** (#E3F1EA; dark #1D3A2C):
  green kept only where it means progress: the Mastered tag, a correct or understood mark, a done
  check, the Levels ladder and Paper LBO's within-range edge (`--color-progress`,
  `--color-progress-soft`). The crown, star and triangle icon colors (`--color-mark-*`) are
  unchanged.
- **Always asked** (#DA5233; dark #FF7F61, `--color-tier-always`): Scott's coral, the flame.

### Neutral

- **Paper** (#F6F8F9; dark #0F1216): the page background.
- **Surface** (#FFFFFF; dark #1B2025): panels, fields, cards, menus.
- **Sidebar Wash** (#FFFFFF; dark #15191E): the sidebar, set apart by a #E8EBEE border (dark #262B31).
- **Row Tint** (#EEF1F4; dark #222830): hover rows, unselected chips, secondary hover fills.
- **Tab Tint** (#E6EAEE; dark #2A3037): segmented tracks and disabled fills.
- **Ink Strong** (#0F1318; dark #F2F4F6): headings and primary buttons.
- **Ink** (#1F242B; dark #E6E9ED): body text.
- **Muted Slate** (#58626B; dark #C2C9D0) and **Card Body** (same): secondary text, metadata,
  unselected tabs.
- **Hairline** (#DFE3E7; dark #262B31), **Hairline Hover** (#C4CACE; dark #3A414A), **Field Border**
  (#DADFE4; dark #2E343B): dividers, card and field strokes.
- **Control Border** (#76828C; dark #6B7783, `--color-control-border`): the outline of interactive
  fields and controls (search, Filters, study-state toggles, selects), at least 3:1 against Paper,
  Surface and Row Tint.

### Semantic

- **Difficulty** dots keep their established meaning: Easy #3FB27F, Medium #E0A42C, Hard #E0605A.
  Same values in both themes.
- **Shaky** (#8A5A12; dark #E0A42C, `--color-shaky`): a study concept the quick check found shaky,
  for its half-filled mark and its one-line note. At least 4.5:1 on Surface and Paper in both
  themes, so it can carry text; never the light amber on a light surface.

### Named Rules

**The Highlighter Rule.** Prep Cyan marks what is selected or current, and Progress Green marks
what is done, understood, mastered or improving. Neither is a large background fill or a
decorative wash; if more than a sliver of a screen is colored, something is wrong. Green never
marks selection, links or the focus ring: those are cyan.

**The Twin Token Rule.** Never hard-code a color in a component. Use the `--color-*` token so the
`.dark` redefinition carries it into the dark theme.

## Typography

**Body Font:** Inter (variable, optical size 14 to 32, weights 400 to 700), with ui-sans-serif,
system-ui fallback. One family throughout the app; no mono face.

**Display Font:** Nunito (800, and 900 for the greeting and the next-step title), on Home only: its
greeting, card titles, next-step title and big numbers (`.stat-number`). It is Home's playful
voice and appears nowhere else.

**Character:** a single, precise grotesque used small and tight, like a well-set financial
document: hierarchy comes from weight, size and tracking rather than from a second typeface.

### Hierarchy

- **Display** (600, clamp(52px, 9vw, 96px) / 1.02, -0.04em): only the welcome screen's
  greetings, over an 18 to 22px Card Body line. Its setup questions use a smaller headline
  (600, clamp(34px, 5vw, 56px), -0.035em). Nowhere inside the app.
- **Headline** (600, 28px / 36px, -0.035em): page titles in the workspace (`.app-workspace h1`),
  paired with a 25px Prep Cyan icon. Some views use 26px.
- **Title** (600, 15 to 18px, -0.015em): section headings and question prompts in lists.
- **Body** (400, 13 to 14px, about 1.5 line height): answers, coach messages, descriptions.
- **Label** (500, 11.5 to 12.5px): metadata (topic, difficulty, "5 wordings"), chips, small
  buttons, search fields.

### Named Rules

**The One Family Rule.** Inter only, except Home's display type in Nunito. Build hierarchy with
weight (400, 500, 600) and size, never a new font; outside Home and its path nothing is heavier
than 600. The same role is set the same way on every screen: a Home row's name is 15px 600 with a
13px line under it, a card title on a page other than Home is 15px 600.

## Layout

Two-part app shell: a sidebar (collapsible between 56px and 240px on desktop) and a workspace whose
content sits in one centered column, max 1120px, with fluid gutters of `clamp(28px, 3.5vw, 64px)`.
Lists are full-width rows separated by hairline dividers. Below 900px the sidebar becomes a menu
and the layout stacks; further adjustments at 700, 600, 430 and 360px keep it usable down to 320px
phones and at 200% zoom. Reading surfaces (Coach conversations, mock interviews, a question's
detail) use a narrower centered column, max 820px.

**The Real Container Rule.** A container exists only when it marks a real object, boundary, state or
interaction: dialogs, menus, tables, attachments, charts, grouped question context, focused forms.
No panels nested in panels and no borders around every piece of content. Home's cards each hold one
subject (the next step, the level, the week), side by side so the page needs no scrolling at first
sight; they are not decoration.

## Elevation & Depth

Flat by default. Depth is tonal: Paper, then Surface, then Row Tint and Tab Tint, with hairline
borders where two surfaces meet. Shadows are reserved for things that float above the page.

### Shadow Vocabulary

- **Floating menu** (`box-shadow: 0 8px 24px #0000001f` in CSS; components use Tailwind `shadow-lg`,
  which is softer, `0 10px 15px -3px` plus `0 4px 6px -4px` at 10% black: a known mismatch):
  dropdowns, popovers, menus. Not the Pinned and History flyouts: those are Surface with a
  1px Control Border edge (3:1, so they read over a white card) and no shadow.
- **Hairline lift** (Tailwind `shadow-sm`): rare, small raised controls.

### Named Rules

**The Flat-At-Rest Rule.** Panels, rows and cards never carry a resting shadow. A shadow means "this
floats over the page".

## Shapes

Gently rounded and consistent, on one scale: 6, 8, 12 and 16px.

- **6px:** small controls (an icon-only button whose hover or hit area is under 36px, a tooltip),
  and the rows inside anything that floats.
- **8px:** fields everywhere (text inputs, textareas, selects, search fields); icon-only buttons
  whose hover or hit area is 36px or more; plain list rows and their hover fills (sidebar links,
  study rail rows, drawer rows, a dialog's label rows, a closed question row); boxes and rows inside
  a card.
- **12px:** anything that floats: menus, popovers, dialogs, toasts, flyouts. Their rows are 6px,
  inside 6px of padding.
- **16px:** every card (tile, panel, hero, boxed list, an open question row with its answer):
  `rounded-card` (`--radius-card` in `src/index.css`); never a one-off radius on a card. Chat
  bubbles, phone bottom sheets and side sheets are 16px too.
- **Fully round:** text buttons, pills and avatars. Every filled and outlined text button is a pill.
  The AI composer is a pill as well (28px), and the round buttons inside it are part of that shape.
  An inline text link with no fill is not a button. Icon buttons that are already circles (a
  question's marks, Back and Next on its card) stay circles.
- **Outside the scale:** chart bars and heatmap cells, inline highlight marks, progress meters,
  status dots, checkbox marks, the 3D button on Home and the role choices on the welcome screen.

Borders are 1px hairlines; the selected tab is a 2px Prep Cyan underline, not a filled pill.

### Named Rules

**The Nesting Rule.** The corner radius of an outer container equals the inner element's radius plus
the spacing between them: `outer radius = inner radius + spacing`. Keep this relationship throughout
the interface, so nested corners stay concentric and read as one shape.

- The spacing is the padding between the outer edge and the inner element's edge. A 1px hairline
  border is not counted.
- It applies wherever an inner shape sits in the corner of an outer one, closer to it than the outer
  radius: a row in a menu, a field or button in a composer, a thumb in a switch, a picture or boxed
  list at the edge of a card, a card in a dialog.
- Work the inner radius out from the outer one (`inner = outer - spacing`); never pick it by eye. A
  12px menu with 6px padding has 6px rows. A 16px card with a box 8px in from its edge gives the box
  8px.
- The outer radius comes from the scale above (6, 8, 12, 16). If the sum lands off the scale, change
  the spacing, not the scale.
- Where the spacing is as large as the outer radius or larger (a card's 20px padding around its
  content), the two corners are too far apart to read as nested, and the inner element keeps the
  radius of its kind.
- A pill inside a pill is already concentric when it is inset by the same amount on every side.

## Motion

Calm, precise, fast. Motion explains a state change (what moved, what opened, what is selected);
it never decorates, bounces, overshoots or loops (the voice orb is the one ambient loop), and it
never delays a result: state changes at once and the animation runs on top.

- **Tokens** (`:root` in `src/index.css`, the only source; Tailwind's `transition-*` utilities
  default to them, and `lib/motion.ts` reads them): feedback 120ms (hover colors, exits), reveal
  180ms (sliding indicators, menus, popovers, small entrances), disclosure 220ms (height changes,
  drawers, panels), morph 320ms (a data mark easing to a new value), grow 480ms (a data mark's first
  appearance). One easing, `--motion-ease-out` `cubic-bezier(0.16, 1, 0.3, 1)`; only the star's
  swell uses ease-in-out.
- **The sliding indicator.** Every segmented control and underline tab list has one indicator
  that slides to the selection instead of each item restyling itself: `useIndicator` measures the
  selected item into `--x/--y/--w/--h` on a `.slide-indicator` container, whose `::before` is the
  pill (colored with `before:` utilities) or, with `.slide-underline`, the 2px Prep Cyan bar.
  It snaps into place when it first shows or the layout resizes and fades out when nothing is
  selected. Used by the Question Bank's view tabs, the Score trend's week marker, the AI
  Coach's Chat | Study switch and the study rail's current concept. Labels keep one weight so nothing shifts under it.
- **Height** changes ease with the `.answer-reveal` grid-rows pattern (answers, wordings) or, when
  content is swapped, `useHeightShift` (Home's goals form) with the new
  content fading in. Content-sized controls never move while something opens below them.
- **Entrances** play once on mount, never on re-render: `.enter-fade`, `.enter-rise` (8px, a drill
  or answer card), `.enter-message` (6px; the learner's bubble comes from the right), `.enter-pop`
  (chips, counts, the search clear). Data marks (`.meter-fill`, `.trend-bar`) grow from zero on first
  view, the level ladder 60ms apart. Keyed content crossfades with `.enter-fade` when it changes
  (the AI Coach's greeting and list, a mode's name, a concept's mark, the composer's status); the
  AI Coach's action rows rise once on first view, 30ms apart. New messages in a conversation use
  `.enter-message`; what was there when it opened shows as it stands.
- **Pages**: a page (or study session) change fades the workspace in once (`play()`, 180ms), never
  a filter, search or step within a page. There are no skeleton loaders: the lazy pages' code is
  fetched in the background once the app has loaded (`prefetch` in `src/App.tsx`), so a page
  opens in place; an embedded module's iframe fades in when ready or shown.
- **Waiting**: a choice card the AI is answering stays in place, dimmed and inert, until the next
  one rises in; the typing dots fade in.
- **Overlays**: menus and popovers (`.wsp-popover`) drop 4px in (menus that open upward rise
  4px); dialogs fade their backdrop and rise 6px from 98%; drawers and the study sheet slide in
  from their edge (up, on phones). Exits are faster and play before unmount (`exit()` sets
  `data-closing`) while focus and the result change at once; the composer's `+` menu fades out
  through its `details` content.
- **Theme** changes crossfade the whole page once with a view transition, not per-element
  transitions.
- **Reduced motion**: every keyframe sits under `prefers-reduced-motion: no-preference`;
  transitions inside `.app-shell` and the indicators' `::before` drop to 0s; `lib/motion.ts` skips
  its animations, so everything still changes, instantly. Never animate focus rings, number
  count-ups, typing effects, search results, list reorders or page-wide entrance cascades.

## Components

### Buttons

Refined and restrained.

- **Shape:** a full pill (`rounded-full`), app-wide, for every filled and outlined text button,
  sized to its label (or full width, like Start a mock interview). The focus ring follows the pill.
  One source: `primaryButton`, `brandButton` and `secondaryButton` in
  `src/components/shared/buttons.ts` (12.5px text, 36px tall, 44px on touch), plus `quietButton`
  for text-only actions (Edit goals, Cancel) whose hover fills the same pill. A call site adds only
  what its place needs through `cn()`: a size (height, padding, text size), a width or margin, and
  now and then a weight, text color or state (Send dims while sending; the mock setup's disabled
  Continue goes grey). Icon-only square buttons, segmented
  controls, tabs, chips, filters, option rows and nav rows keep their own shapes.
- **Primary:** Ink Strong fill with Paper text, 12.5px medium and 36px tall by default (13.5 to
  14px and 40 to 44px where a page's main action needs it); hover steps to Ink.
- **Brand:** Prep Cyan fill with Paper text for the key action in a flow (for example starting
  a mock interview); hover dims slightly (`brightness(0.95)`).
- **Secondary:** Surface with a Hairline Hover border and Ink text; hover fills Row Tint.
- **Focus:** a 2px Prep Cyan outline with a 3px offset on every focusable element.

### Topics and tags

- **Topics** (`src/components/home/ChapterTabs.tsx`, on Questions and Study Sessions): one
  segmented row on a Row Tint track, each topic by its short name (the full name on hover) with its
  question count, led on Questions by All (every topic, each under its heading); the selected one is
  raised on Surface with a hairline ring. The row stays one line:
  when it is wider than the page it scrolls sideways and fades at the edge with more, never wrapping
  onto several rows. Phones get a select instead.
- **Study marks** (MetaIcons: `CrownIcon`, `WeakIcon`, `StarIcon`, one set for every surface) are
  the student's original platform's plain outlines: 24-unit grid, 1.75 stroke, round caps, in its
  order: crown, star, triangle. On, a mark takes its icon color (`--color-mark-mastered` green,
  `--color-mark-star` gold, `--color-mark-weak` red: brighter than the text tokens `--color-weak`
  and `--color-star`, never neon, 3:1 or more as graphics), the crown and star fill in, and the
  triangle stays an outline. Not set, on the study card, they are silver (see its Actions); the
  list rows keep their plain ink.
- **Tags** sit beside the search: Mastered, Weak and Starred, each its own toggle
  that adds up with the others; each one's meaning shows on hover and focus. They are the student's
  own marks, never derived from the score.

### Cards / Containers

- **Corner Style:** 16px (`rounded-card`); a box inside a card is 8px.
- **Background:** Surface on Paper.
- **Shadow Strategy:** none at rest (see Elevation).
- **Border:** 1px Hairline; hover steps to Hairline Hover.
- **Internal Padding:** 12 to 20px.

### Inputs / Fields

- **Style:** Surface fill, 1px Control Border, 8px corners, 12.5 to 13px text, Muted
  placeholder.
- **Focus:** the 2px Prep Cyan ring; the caret is Prep Cyan.

### Menus and selects

- **Direction:** a menu opens downward from its control, never flipped up over it; when the window
  is short below, the page scrolls to make room (`makeRoomBelow`, `src/lib/dropDown.ts`) and the
  menu keeps the room there is, scrolling inside. Only a composer pinned to the window's bottom
  opens up. In the AI Coach chat the menu under the last answer has the pinned composer below it:
  the conversation gains that room at its end and scrolls up, so the menu shows whole above the
  composer (`coach/embedded.js`). The sidebar footer's Profile and Demo menus open up from the
  window's foot today: an exception the owner hasn't confirmed (2026-11-02 audit).
- **Chosen option:** bold Prep Cyan on the Brand Soft tint, with no check icon (single choice).
  Multi-select in the Applications filters still draws check boxes: also awaiting a decision.
- **One per job:** `ActionMenu` for a control's actions, `FilterMenu` (`FilterControls.tsx`) for
  filters and sort, the native `<select>` (`RolePicker`) for the role. Close on outside click and
  Escape with `lib/dismiss.ts`, not a hand-rolled listener.

### Navigation

- **Sidebar:** Sidebar Wash background, icon plus label rows for the seven pages, then Dark theme and
  Demo progress pinned at the bottom. Below the pages, after a hairline, New conversation (a
  page-style row; an icon with a tooltip in the rail) on every page on desktop, never in the
  phone menu. The chat controls (a Search row with a tiny ⌘K hint, then Pinned and History rows
  that open a flyout of the whole list, each listing its latest under it (History is grouped:
  drill sets with Target, study sessions with BookOpen, mock interviews, chats); the same four as
  icons in the rail) show on every page; the phone menu has the same Search row under its links,
  then a short history: up to three Pinned and three History, under small labels (Search, just
  above, finds the rest). The active item is Prep Cyan Soft
  with Prep Cyan semibold text; hover is Row Tint. Collapses to an icon rail; becomes a
  full-screen menu on phones and tablets that fits without scrolling from 375×667 up (and at
  320×568 with History alone): the history shrinks first, each list to its label and one row and
  scrolling inside, never overlapping; the seven links take what's left, 44 to 64px each, as one
  compact group from the top. Only a very short screen (a landscape phone, 200% zoom) scrolls the
  whole menu. The
  toggle is a bare three-bar icon (no text) that turns a quarter as the phone menu opens or while
  the desktop sidebar is the rail (reveal speed, instant under reduced motion). AI Coach stays current on every AI Coach page and always opens its start
  screen.
- **AI Coach switch:** the start screen's only place switch, a small "Chat | Study" control
  centred in its header (on its own row on phones): two equal 44px tabs on a fully round Surface
  track with a 1px Control Border, and a Prep Cyan Soft pill ringed in Prep Cyan, inset
  4px, that slides to the selected tab, whose label turns Prep Cyan (the motion ease-out; instant under reduced motion). Labels keep one weight, so
  nothing shifts. It matches the header's role picker: one pill
  family (44px, fully round, Control Border, Surface, 13px medium; 16px on phones). Never a
  full-width segmented slab.
- **AI Coach breadcrumb:** inside the AI Coach every page has one breadcrumb bar: a back button
  (a 20px chevron in a 40px 8px square with a Control Border, 44px on touch, Row Tint on hover), then
  "AI Coach / Chat", or "AI Coach / Sessions /" the type as a small Prep Cyan Soft chip
  (Study or Mock) and the page (wrapping, never cut). Back returns to the start screen on the same place
  and type. On phones "AI Coach" drops out and the chip shows only its icon.
- **Tabs** (Questions): Drills, All questions, My questions, Sets, Paper LBO, Brain Teasers:
  medium-weight text tabs on a hairline baseline; selected is Ink Strong over a 2px Prep Cyan
  underline that slides between tabs, unselected is Muted. Paper LBO and Brain Teasers fill the
  page under the same title and tabs. Below 481px they read All, Mine, LBO and Teasers so the five
  fit one line from 320px.
- **Empty lists** (no sets, no questions of your own, an empty set): `EmptyList`, a centred 15px
  semibold heading, one Card Body line on how to fill it, and its one primary action.
- **Dialogs** (a note, Confirm, Report a problem, a set, your own question): `DialogCard` in
  `Modal.tsx`, a 12px-radius Surface card (440 to 560px) with the title and a 44px Close, then
  13px semibold labels, Cancel quiet and the action Brand (Primary in Confirm).

### Question Row (signature)

Each question is a full-width row: a small letter-spaced ID (ACC-1), the prompt as a title, then a
metadata line of icon plus label pairs (frequency in ink, difficulty with its colored bars, the last
score with its band dot, read-only, and the "N wordings" control), and quiet 20px icon toggles
(crown, star, triangle) plus an open chevron on the right, in 44px round hit areas, level with the
prompt's first line. The whole row reveals the answer inline; the
chevron opens the question. Hover is an 8px-rounded Row Tint; an open row and its answer become one
16px Surface card; between rows, inset hairlines hide next to a hovered or open row.

### Study card (signature)

A question's own page (QuestionDetail): above it, a quiet "‹ Questions" back link, with
Filters and Contents on the right (icons only on phones). In a sealed drill the bar reads "Back
to <where it came from>" and the set with its place ("Core Accounting · 3 of 14"), and Filters and
Contents leave. The card has one fixed height (`--question-card-h`): its top row stays one line, the
question or answer scrolls inside with a soft fade, and the actions and Back / Next are pinned, so
nothing moves between questions, on reveal or with a note. The last result is a chip in the top
row ("Almost There last time", its takeaway in the tooltip); a note is a Note chip that opens the
note panel: a side sheet from 900px, a bottom sheet below, saving as you type. The card, a 16px-radius Surface with a soft two-layer lift, one centered column up to 780px wide, reads top to bottom:

- **Top row**: a muted breadcrumb, Topic / Section / **ID** (wrapping, never cut), then
  the difficulty. No score: it isn't what the student needs while studying the card.
- **The question** as the hero: 24 to 32px semibold, centered, balanced, with generous space
  around it that closes up, easing with the answer, when the answer opens. Under it, a quiet
  "Other wordings" toggle (muted 13px, a small chevron, Prep Cyan on hover) opens the other ways
  it is asked ("Also asked as") in place, before or after revealing; it starts closed for every
  question. The wordings belong to the question, so they are not part of the answer.
- **The answer**, once revealed, after a hairline, is one reading column in study order, with no
  tabs: "Key points to remember" (small Prep Cyan dots; a "Watch out" point gets an amber
  triangle) and the coaching tip, so the revealed card fits on one laptop screen. Below them,
  hairline rows open in place, each on its own so two can be read side by side: "Full answer"
  (the ideal answer, 16px at a 66ch measure; "How to answer" on a behavioral question), "How to
  structure it" (the numbered framework) and, once there are attempts, "Your past attempts (3)".
  A row is a 44px button, a 14px semibold label and a chevron that turns; what it opens scrolls
  into view once it has grown. Which rows are open is kept on this device and carries to the next
  question; with no key points the full answer starts open. The note is not a view of the answer:
  it has its Note chip above.
- **Actions**, in order: the Prep Cyan "Reveal answer" (primary; full width on phones), then
  the crown, star and triangle, silver until set: a diagonal gradient with a lighter band
  (`--color-mark-silver-*`; graphite in light mode, its lightest step still 3:1 on the card, and
  bright in dark mode), and on hover or focus a glint crosses it once (a linear 320ms sweep,
  `--motion-morph`; with reduced motion only a darker step, or a soft glow in dark mode). Then the
  muted Coach glyph ("Ask Coach" opens the Coach) and a "…" menu holding "Report a problem". All
  are plain 30px icons in 44px round hit areas, no boxes; a mark that is on takes its own color and
  grows to 1.18 (`--motion-feedback`). On phones the icons sit centered under Reveal. Revealed, the button
  becomes a quiet Row Tint "Hide answer" and Next turns Prep Cyan.
- **Back / N of M / Next** after a hairline, with a small "Shortcuts" popover (← → Space Esc) at
  the right. On phones they become a bar fixed to the bottom with 48px buttons; Shortcuts goes.
  The question text lives only in the buttons' accessible names.

Report a problem is a small dialog (what's wrong, a note, Send) that posts to the gateway, which
keeps it for the owner, and says plainly whether it was sent; it never shows success it didn't get.
On a question it opens from the "…" menu and the note is optional. Send feedback, at the foot of the
profile card on every page, is the same dialog for anything else and asks for the feedback; one muted
line under it says what is shared. The owner's browser also gets Command center there (a student's
never does; `/command-center` first asks for the owner's password, one field and a full-width Sign
in in a 384px column, with the reason a try failed under the field): one 1120px page (not in the
sidebar) with a 7/30/90-day segmented range, a role select, Refresh and Sign out icons, a hairline
grid of stats, day columns and bars in Meter Cyan's chart step (a readout above each chart follows
the pointer or the arrow keys, so the heatmap needs no Less–More key), a weekday-by-hour heatmap in
the same hue light to dark, drill bands in the score-dot colors with a legend, and plain tables that
drop their secondary columns on phones. Students go by the name they gave, else "Student" and the
start of their browser ID. A student opens their own page there (All students goes back): the same
parts, with Needs work and Doing well topic cards and the key points their drills miss, each named
from the question, and Edit name and role (outlined), which opens an inline card with the two fields,
Save and Cancel; the last change shows in one muted line. The Coach opens docked beside the card from 1024px and full screen below; closing it returns
focus to the Coach button.

### AI Composer (signature)

One shared composer for Ask, Study and Mock interview: a rounded Surface field with an actions
menu, dictation, hands-free voice ("Talk it through") and send, used the same way in every AI
mode. The AI Coach's start screen uses it too: voice is just another way to talk, so Chat's voice
button talks live in place, Study's opens the matching session in voice or otherwise talks live in
place as Chat's does, and Mock interview's opens the setup in voice. It stays attached to the
conversation, grows with its input, makes send and stop obvious, and preserves drafts and keyboard
behavior. As in ChatGPT it is a filled pill (Page with 6% Ink) with no box around it: its 1px
border is transparent, drawn only in forced colors, and focus shows no ring, just the caret in
the field. The conversation fades out as it scrolls under it (a 24px fade to Page above the
composer), and nothing shows below it. In the AI Coach chat it is one row at every width (up to
365px its controls and field sit 4px apart, and touch up to 335px, so "Ask Coach" stays on one
line even where a scrollbar takes room), and its dictation and voice states follow the two
paragraphs below: the recorder fills the bar with the same Cancel and
waveform (`coach/embedded.js` adds Cancel in place of "+") and Send sends in one press, and voice
shows the small orb, Mute and End with one status line just above the bar ("Coach is responding."
steps aside for it; in a new chat it sits under the bar).

**Dictation state (the recorder).** Dictating works as in ChatGPT, so it is unmistakable and clean:
the pill stays one row at every width; "+" (and the mode slot) give way to Cancel, an outlined 44px
circle with ✕ ("Cancel dictation") that stops the recognizer, drops what was said and brings the
earlier draft back exactly (an empty field stays empty); the field gives way to the waveform
(`src/lib/waveform.ts`, one canvas drawn every frame, shared by every composer). From the first
frame the whole bar is faint dots (Muted at 45%): the moments not recorded yet. Each moment the mic
hears (60ms) enters at the right edge and slides left at a steady 100px a second, so it takes
several seconds to cross a desktop bar, in Ink at 90% (near black in light, light gray in dark),
standing out from the dots it replaces and keeping that color as it crosses: a dot where it was
quiet, a rounded 2.5px bar as tall as it was loud (6px apart, vertically centered, at most three
quarters of the bar's height, so never clipped) where someone spoke. Marks fade out over the last
16px at the left edge instead of being cut. It steps
instead of gliding under reduced motion, and follows the recognizer when the mic level isn't
available. Then Stop, an outlined circle with a filled square, which puts the words in the field
with the caret after them, and Send, which sends them now. The words stay hidden until then and no status line shows; screen readers hear
"Listening". Focus moves to Stop when it starts. Nothing about it is red: red stays the "mic off"
signal of voice.

**Voice state.** Voice keeps the same pill in the same place, like a call: "+" and the field stay
(typing still works and Enter sends), and two 44px round controls replace dictate, voice and send.
The mic toggle is a quiet ink-tinted circle while live and a solid Weak red circle (`--color-weak`
with a Paper icon: dark red with a light icon in light, light red with a dark icon in dark, as Send
inverts) whenever the mic is off: muted, or closed on the student's turn (after typing, nothing
heard, a mic error). "Mute microphone" with `aria-pressed` mutes only the mic, and pressing it while
off is the one way to reopen it. End voice is a solid Ink circle with a Paper ✕, neutral like a
call's hang-up, so Send stays the one cyan control. In the AI Coach chat a 30px voice orb sits in
a 44px slot just before Mute (so the field keeps its idle width): the app's orb (`Orb.css`, paced by
`src/lib/orb.ts`), breathing slowly while listening (muted too), shimmering while the voice speaks
and slower between turns and while connecting; it is aria-hidden (the status line is the words) and
stands still under reduced motion. No status strip; in study and setup the field reads
"Listening… pause to send" while the mic is open. In drills and mock interviews the orb sits above
the pill, then the interviewer's line as a muted caption (max 64ch, scrolls past 4.5 lines), then
one short muted line (Listening…, Microphone muted, Didn't catch that, or the mic error) that is
also the polite live region. The orb shrinks on short screens so the pill never leaves the screen.

**Mode slot.** Between the field and the controls sits one optional slot for the AI Coach's mode.
On the start screen's Sessions it holds the type picker, a compact 36px pill (icon, Study or Mock,
chevron; 13px, 44px hit area) whose ~200px radio menu opens upward with two 44px rows: a plain
muted icon and the name, the current type's name in Prep Cyan (no check). Inside a
conversation it is a quiet Muted label, because the mode is fixed there. In a narrow composer the
field takes the first row and +, the mode, dictation (and Mock's voice) and send share the second;
below a 336px composer the pill drops its name and keeps its icon and chevron.

**`+` menu.** Only what attaches to the next message, plus a way in where there's no other:
Chat has Add files and Attach question; Study (start screen) has Add files; a tutored study
session has Add files and Attach question; Mock on the start screen has Browse all interviews.
Added text files show as removable Row Tint chips in a wrapping row above the field, under an
attached question when there's one.

### Home

A dense dashboard (`src/components/home/Home.tsx`, `/home`), as designed in Claude Design
(Version 20 of the Home canvas, 2026-11-21): the first screen is the window's height, its tiles
ending 12px above the bottom edge, and the rest a scroll below. Tiles are `Panel`s with 12px gaps.

- **Top bar**, one line: "Welcome back" (26px) at the left; at the right your level (the cap, the
  level name, the (i) that explains it and a small Wall Street Prep gradient bar; what the next
  level takes is said to screen readers), the practice streak and the data menu. No counts and no
  role picker (the role is switched in the profile menu).
- **Three equal columns** once the page is 896px wide (`.home-grid` in `index.css`): the next step
  across two columns and **From your coach** beside it (one height, at least 200px); then **This
  week** down the left, and two equal rows beside it: **Weak spots** and **Coming up**, **Weekly
  goal** and **Your progress**.
  - **Your next step**: the name and Start mock over the character art; no line under the name.
  - **From your coach**: a note from the student's human coach (not AI Coach). There is no source
    of notes yet, so it says "No note from your coach yet".
  - **This week**: the study plan's current week, one row per session, the week's questions
    together and each mock, with Up next's icons; a done row has a Progress Green check and is
    struck through and muted; open rows end in an arrow. The "N of M done" chip opens the plan.
    Before there is a plan, the plan's own row (placement test, building, out of date).
  - **Weak spots**: up to three rows, the name and an arrow, at the top of the card; rows in every
    tile keep their own height, never stretched over empty space.
  - **Weekly goal**: the ring alone, in the Wall Street Prep gradient with a soft glow; the pencil
    puts − and + beside it. Reached, it turns Progress Green.
  - **Coming up** (`Upcoming.tsx`): the interview's row, then the tracker's banks, the firm at the
    left and a pill at the right (the stage or the date, Date Soon within a week); three rows, the
    rest a row away in Applications. The + adds a date.
  - **Your progress**: Technical (the way to Managing Director), Behavioral (milestones done) and
    Mocks (the three kinds passed), each a gradient bar with its percent; All topics goes to By
    topic below.
- **Narrower pages**: from 576px two columns, the next step across both; narrower, one column.
- **In detail** below: Score trend beside Mock interviews, then By topic and Achievements, each the
  whole width.

**Practice streak** sits in the app's top bar, as Duolingo shows it: on phones and tablets the
closed menu bar's right end (the sidebar keeps an element for it), else the greeting row. It is
Scott's flame and the run as a bold tabular number, a 44px target with no outline. The flame has
three tones and builds like a real fire as the run grows: an ember from the first day, then a step
up every ten days in a row (a weak flame, a full flame, a fire with side tongues that sways and
throws sparks, the fire on a branch, on crossed branches, a blaze, a blaze on two crossed logs)
until, at a hundred days, a bigger, blue blaze on the logs (still under reduced motion). The fire's
base sits behind its wood, so it burns on it. At 0 it is out, a faint hollow outline. Flame and
number are grey until today is practiced, and light on hover. It opens a popover (a modal
dialog over a clear backdrop, placed under it; scrolling, resizing, a click outside or Escape
closes it and focus returns): the run, Best, the last seven days as dated tiles (the fire's warm tint
when practiced, today outlined in ink until it is) and, unless today is done, the nudge to the next
item on the path.

Your path (`/home/path`, an 860px column) lays the same five stages vertically on a line. Only the
stage you are on starts open; the others fold to a "Show checklist (n)" line. A checklist row is
one link: a check (empty until done), the title, where it stands, an arrow.

### Welcome screen

A landing moment before the app (`src/components/Welcome.tsx`), once per tab, when the app opens
on Home (`/`, `/home` or an old `/progress` link, no query); deep links and reloads mid-task go straight in. Its own
full screen on Page, no sidebar: a Wall Street Prep blue bar across the top with the white logo
(`.welcome-bar`, deeper blue in the dark theme), and under it a 440px column centered on the page,
its text and buttons centered too (typed text stays left). During setup a quiet count (three short
meter bars and "1 of 3") sits above the step, and the step keeps one height, so nothing jumps.

- **New students** (no name or skip saved, and no progress, goals or role from earlier use): a
  landing (for now a placeholder: a one-line welcome and Get started), then setup,
  one step at a time. The name (a 48px field of up to 24 characters, counting an emoji as one, with
  a hint that it can be changed on the welcome screen next time; Continue, Skip); the role (the
  six `ROLES` as 44 to 48px choices, two columns from 640px, selected in Prep Cyan Soft;
  choosing sets the app's one role); the interview date (the same date Home counts down to,
  saved like This week's, so a study plan is rebuilt for it; Continue, or Not sure yet, which
  clears it). Then "You're set, <name>." with the role and date chosen (the year shown when it
  isn't this year) and a button into Home.
- **Setup's buttons:** the main action first, always in the same place, then the quiet option,
  then Back at the row's end (an arrow only below 400px); the first Back returns to the landing.
  The row pins to the bottom of the screen when a step is taller than it (a phone, 200% zoom).
  Enter goes on; Escape does nothing, so setup is never skipped by accident. Focus lands on the
  step's field, chosen role or button (a screen's first button without a ring until the keyboard
  is used).
- **Left midway:** the name is saved when the date step is passed. Setup left before anything is
  saved starts over; once a role or date is saved, the next open is a welcome back with Add your
  name.
- **Everyone else:** "Welcome back, <name>." (or "Welcome back.") with "Ready to get started?",
  one primary pill (Let's go) and a quiet Change name (or Add your name), which is where the name
  is changed; its Cancel, or Escape, returns focus there. Enter or Escape goes in. A name over 12
  characters steps the Display down to clamp(40px, 7vw, 80px), and the full stop stays with its
  last letter. Entering the app puts focus on Home's title.
- **Motion:** the screen fades in once at `--motion-disclosure`; each step slides 12px in from the
  side it comes from (forward from the right, Back from the left) while fading, 220ms. Nothing
  waits on it, and none of it, nor the count's color change, plays under reduced motion.
- No stats, imagery, shadows or gradients; cyan only for the logo, the count's done bars and the
  chosen role.

### AI Coach start

Laid out like a chat app's start, short and calm: the header (title left, the switch centred, the
role right), the greeting (a 28px heading and one sentence that follow the place and type, fading
in when they change) centred in the free space, then a short action list directly above the
composer, which is pinned at the bottom in a 760px column, where it stays during a conversation,
with one muted line under it ("AI Coach can make mistakes. Double-check important answers.").
Each action is a 48px row with no border and 8px corners (Row Tint on hover): a plain muted
18px icon with no box around it, the title, and a meta line (muted for work in progress, Prep
Cyan for a suggestion). Chat shows the Coach's three starters (Build a prep plan, Quiz a weak area,
Run a mock interview, worded the same in the Coach's own empty chat): one click sends the first two
as the student's message, replacing anything unsent in the field, and opens the mock setup for the
third; none ever fills the field. Sessions shows Jump back in (up to
three, study and mock together) and two suggestions for the type, with a See all link.

### Study library

AI Coach / Sessions / Study / All sessions: small titled sections (in progress, For you, Finished),
then every session with search, topic tabs and filters. Work in progress sits in one
hairline-bordered list (a type badge, title, next step, a thin Meter Cyan bar whose count is
for screen readers, when); suggestions are two-column cards with "N concepts"; finished rows carry their meta and one
action. Empty sections say so in one honest line. Each session card's 36px Phosphor duotone icon
fills with its row's color from `ICON_FILLS` (`src/data/curriculum.ts`: light blue, mint, violet,
salmon, periwinkle, peach, blue-grey, pink), the same in both themes, under the ink outline: the
one deliberate exception to the Twin Token Rule, kept because students recognise them.

### Study session rail

From 1100px a study session has a 320px Surface rail, "In this session", beside the 720px chat:
a bar (its understood count for screen readers), then the syllabus in order, one mark per
concept (understood is a filled Progress Green check, shaky a half-filled Shaky circle, current a
Prep Cyan ring and dot on a Row Tint band with its goal, not started a faint ring), and New
conversation; the marks and bar carry what words used to, which stay for screen readers. Narrower, a "Concept X of Y" button in the
breadcrumb bar opens the same content as a modal sheet (from the side; from the bottom on phones).

### Coach Conversation (signature)

A calm, document-like conversation in the 820px column. Learner messages are compact,
content-sized and right-aligned; assistant responses read directly on the surface, not inside a
card (tables, charts and attachments may use purposeful containers). Question context is explicit
but compact, behind a disclosure, and never pushes the conversation out of the first viewport.
History stays available without overpowering the conversation; menus open next to the control that
invoked them. Scrolled up, a 44px Jump to latest circle sits centred above the composer, as in
ChatGPT: Page fill, a faint 16% Ink ring and a Muted arrow. While the Coach answers, "Coach is
responding." in 14px, after the Coach's 16px spinner and with its silver shine passing through the
words, sits just above the composer, aligned with the answer text, in the space under the
conversation's last line, so the composer never shifts. Scrolled away from the bottom, the line gives
way to three bouncing Muted dots in Jump to latest, which leads back there and follows the answer;
pointing at it or focusing it brings the arrow back. Only one of the two shows at a time. Spinner,
shine and dots hold still under reduced motion.
Answers bold only a key term or figure. It should look like Wall Street Prep built an excellent learning conversation, never like a
recolored generic chatbot.

## Rules from the 2026-10-17 review

The student's review of the merged app set these. They apply to every surface.

- **Prep Cyan is the brand; green only marks progress.** Selection, links, focus and key actions
  are cyan. Green appears only on done checks, Mastered, a correct or understood mark, and the level
  ladder.
- **No skeleton loaders.** A page prefetches in the background and renders in place; it never shows
  grey placeholder bars.
- **A question card keeps one fixed frame in every state.** It does not bounce or shift layout when
  the answer is revealed, hidden or changes. Content that varies in length scrolls inside the frame
  and fades at its edge; there are no hard clip lines (text cut mid-line at an invisible edge).
- **One icon per concept, everywhere.** AI Coach: the sparkle-chat icon. Mastered: the crown.
  Starred: the star. Weak: the warning triangle. Drills: Target. A study session: BookOpen. The same
  concept never gets a second icon on another page.
- **Repeat patterns across surfaces.** The same intent gets the same control and the same
  behavior wherever it appears (one action per intent, one composer, one set of marks), instead of a
  new variant per page.
- **Dense, multi-part layouts are preferred** to long single-purpose pages with empty space. Home
  puts many facts on one screen; a list page puts its filters, tabs and rows within reach of one
  another.
- **Lists are rounded rows**, not boxed cards and not ruled-off lines: full-width rows with rounded
  hover and selected fills, as in Home's checklists, Weak spots, Mock interviews and the Question
  Row, where an open row and its answer read as one card.
- **Results are bands, never numbers.** A question's result is Shaky, Almost There or Nailed It
  (Not Drilled before a first try); the score trend, the mock cards ("Last: Almost There"), Home's
  mock history (Passed or Not passed, else a band on average) and each question of a mock use the
  same bands. The one number left is a mock interview's average: its
  results page and the break between Superday rounds show it out of 10, as the original version
  does. Underneath, a score is still 0 to 10.

## Ideas for later

- Answer out loud could open the voice coach on this question (not built).

## Do's and Don'ts

### Do:

- **Do** use the `--color-*` tokens for every color so light and dark stay twins.
- **Do** keep Prep Cyan for selection and the brand mark, and Progress Green for progress only (The Highlighter Rule).
- **Do** keep surfaces flat at rest and use tone plus hairlines for structure.
- **Do** keep every interactive target at least 44px on touch, with the 2px Prep Cyan focus
  ring visible, and honor `prefers-reduced-motion`.
- **Do** use the motion tokens and the shared indicator (see Motion). Motion communicates state
  and continuity, and never delays access to content.
- **Do** show the marks as crown, star, triangle (Mastered, Starred, Weak), the student's original
  platform's order (the filter chips group Mastered and Weak, then Starred). They are the student's
  own marks (a question is Mastered or Weak, not both; Starred is a bookmark beside either), kept
  apart from the score, which only drills set. Flag reports a problem and is never a bookmark.
- **Do** design empty, loading, error, long-content, expanded and collapsed states, and check
  every change at 320px, 390px, tablet, laptop and large desktop and at 200% zoom with no
  horizontal overflow.
- **Do** keep dialogs focus-contained with Escape to close and focus restored afterwards; announce
  status changes to screen readers; never convey meaning by color alone.

### Don't:

- **Don't** use the old Bankers' Green (#236747) or the blue #0B8ECC from older WSP design notes; the brand color is Prep Cyan, and green means progress.
- **Don't** add a second typeface or decorative display type (the welcome screen's Display size
  is Inter, like everything else).
- **Don't** add resting shadows, gradients or large colored fills to panels and cards. The one
  gradient is Wall Street Prep's, on Home's level bar, progress bars and weekly goal ring.
- **Don't** restyle the difficulty colors or the Weak / Starred / Mastered / Flag states; their
  meanings are locked.
- **Don't** use glass, glows, bevels, bouncing or decorative animation, novelty AI visuals or
  generic chatbot styling.
- **Don't** show fake functionality: no attachment, browsing, model-selection or voice controls
  that don't work, and never imply Coach has question context when it doesn't.
