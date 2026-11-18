---
name: Wall Street Prep Interview Prep (iPhone, iPad and Mac)
description: Premium and clear; the Analyst's Desk inside Apple's frame, native chrome and controls holding the website's content, colors and words.
colors:
  brand: '#06709e'
  brand-dark: '#3fdcf2'
  brand-soft: '#e3f1f8'
  brand-soft-dark: '#0e3550'
  focus: '#06709e'
  focus-dark: '#3fdcf2'
  meter: '#0a89c4'
  meter-dark: '#2fd6ee'
  progress: '#1f744c'
  progress-dark: '#8cd6ab'
  progress-soft: '#e3f1ea'
  progress-soft-dark: '#1d3a2c'
  page: '#f6f8f9'
  page-dark: '#0b1424'
  surface: '#ffffff'
  surface-dark: '#101c31'
  card: '#ffffff'
  card-dark: '#101c31'
  sidebar: '#ffffff'
  sidebar-dark: '#0d1729'
  row: '#eef1f4'
  row-dark: '#172741'
  tab: '#e6eaee'
  tab-dark: '#23324d'
  ink-strong: '#0f1318'
  ink-strong-dark: '#f2f4f6'
  ink: '#1f242b'
  ink-dark: '#e6e9ed'
  on-ink: '#ffffff'
  on-ink-dark: '#0b1424'
  muted: '#58626b'
  muted-dark: '#c2c9d0'
  card-body: '#58626b'
  card-body-dark: '#c2c9d0'
  card-border: '#dfe3e7'
  card-border-dark: '#1e2c46'
  card-border-hover: '#c4cace'
  card-border-hover-dark: '#31425f'
  control-border: '#76828c'
  control-border-dark: '#6b7783'
  mark-mastered: '#0284c7'
  mark-mastered-dark: '#38bdf8'
  mark-weak: '#e5383b'
  mark-weak-dark: '#ff5b5b'
  mark-star: '#c98a00'
  mark-star-dark: '#fbbf24'
  weak: '#b42318'
  weak-dark: '#f0756d'
  shaky: '#8a5a12'
  shaky-dark: '#e0a42c'
  tier-always: '#da5233'
  tier-always-dark: '#ff7f61'
  tier-usually: '#0a89c4'
  tier-usually-dark: '#5cc0ee'
  level-easy: '#3fb27f'
  level-medium: '#e0a42c'
  level-hard: '#e0605a'
typography:
  display:
    fontFamily: 'Inter'
    fontSize: '40pt'
    fontWeight: 600
    letterSpacing: '-0.04em'
  headline:
    fontFamily: 'Inter'
    fontSize: '28pt'
    fontWeight: 600
    letterSpacing: '-0.035em'
  title:
    fontFamily: 'Inter'
    fontSize: '17pt'
    fontWeight: 600
    letterSpacing: '-0.015em'
  body:
    fontFamily: 'Inter'
    fontSize: '17pt'
    fontWeight: 400
  label:
    fontFamily: 'Inter'
    fontSize: '13pt'
    fontWeight: 500
  caption:
    fontFamily: 'Inter'
    fontSize: '13pt'
    fontWeight: 500
rounded:
  row: '8pt'
  control: '10pt'
  menu: '12pt'
  tile: '14pt'
  card: '20pt'
  bubble: '22pt'
  question: '24pt'
  composer: '26pt'
  full: '9999pt'
spacing:
  hair: '4pt'
  tight: '8pt'
  snug: '12pt'
  base: '16pt'
  loose: '24pt'
  section: '40pt'
  gutter-compact: '20pt'
  gutter-regular: 'clamp(28pt, 3.5vw, 64pt)'
  target: '44pt'
  target-mac: '36pt'
components:
  button-primary:
    backgroundColor: '{colors.ink-strong}'
    textColor: '{colors.on-ink}'
    typography: '{typography.label}'
    rounded: '{rounded.full}'
    padding: '6pt 14pt'
    height: '44pt'
  button-primary-pressed:
    backgroundColor: '{colors.ink}'
  button-brand:
    backgroundColor: '{colors.brand}'
    textColor: '{colors.page}'
    typography: '{typography.label}'
    rounded: '{rounded.full}'
    padding: '6pt 14pt'
    height: '44pt'
  button-secondary:
    backgroundColor: '{colors.surface}'
    textColor: '{colors.ink}'
    rounded: '{rounded.full}'
    padding: '6pt 14pt'
    height: '44pt'
  button-secondary-pressed:
    backgroundColor: '{colors.row}'
  button-quiet:
    textColor: '{colors.card-body}'
    rounded: '{rounded.full}'
    padding: '6pt 10pt'
    height: '44pt'
---

# Design System: Wall Street Prep Interview Prep (native)

How the website's design system (`../DESIGN.md`) lives inside Apple's frame on iPhone, iPad and
Mac. The website stays the reference for every component's look, copy and states; this file says
what goes native, what stays the website's, and where the app departs from Apple's defaults on
purpose. Code is the truth when they disagree: colors `Apple/Shared/Design/Tokens.swift` (checked
against `src/index.css` and this file by `TokenTests`), type `Typography.swift`, motion
`Motion.swift`, buttons `ButtonStyles.swift`. The build rules are `Apple/docs/swift-architecture.md`
sections 4 and 7.

## Overview

**Creative North Star: "The Analyst's Desk, in Apple's frame"**

The website's quiet, well-ordered desk (cool blue-grey paper, near-black ink, Prep Cyan used like a
highlighter for what is selected or current, Progress Green only where something is done or improving) sits inside the frame every iPhone, iPad
and Mac user already knows. Apple owns the frame: tab bar, navigation bars, toolbars, sheets,
alerts, search fields and empty states, with as little Liquid Glass as Apple allows (the
Little-Glass Rule); menus and selects are the website's panel. The website owns
everything on the desk: the question card, question rows and marks, chips, underline tabs, the
Chat/Study switch, the practice grid, meters, panels, pill buttons, the composer and messages, in
its colors, type and words. The question in front of the student and the next action outrank the
frame, the brand and any decoration.

The test for every screen has two halves. A student who knows the website finds the same things,
says the same words and sees the same marks. A fluent iPhone user trusts the controls: nothing
looks like a web page in a window.

**Tone: premium and clear** (clemente, 2026-10-15: "Something premium and clear"). Premium
comes from restraint and finish, not ornament: exact Inter type with generous spacing, crisp
hairlines, one cyan accent used sparingly, calm motion, glass only where Apple puts it, and every
edge, state and size handled. Clear means one obvious next action per screen, plain words,
nothing decorative competing with the question, and hierarchy readable at a glance in light,
dark and at AX5. Both live inside the existing tokens and the native-controls rule: no new
colors, typefaces, gradients or effects to "look premium".

**Key Characteristics:**

- Native chrome, website content; Liquid Glass only where Apple draws it (back button, sheets). The
  iPhone tab bar is the app's own, solid (owner, 2026-11-01).
- Same information and functions as the website; laid out for the device (one column on iPhone,
  the website's Laptop L layout on iPad and Mac).
- Flat at rest, small exact Inter type, hairline dividers, cyan as a highlighter, green for progress only.
- Calm motion: zero-bounce springs, haptics on state changes, nothing loops but the voice orb.
- Light and dark are the same tokens; every size from a 320 pt iPhone to AX5 text works.

### Where this departs from Apple's defaults, on purpose

These are owner decisions (2026-10-15). A review must not flag them as defects; it should flag
any departure that is not on this list.

| Apple's default                        | This app                                                                                 | Why                                                                                               |
| -------------------------------------- | ---------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| San Francisco for UI text              | Inter, bundled, scaled with Dynamic Type through `TextStyle`                             | The website's type is part of the brand ("colours and every word stay the website's")             |
| Semantic system colors                 | The website's tokens, each a light and dark pair in `Token`                              | Same reason; every token has a dark twin, so Dark Mode stays first-class                          |
| Segmented control for sections         | The website's underline tabs (Questions) and Chat/Study switch                           | Five tabs don't fit a segmented control at 375 pt, and the sliding cyan indicator is the brand's |
| Inset grouped list cells               | The website's full-width rows between hairlines, in a plain `List` so swipe actions work | Question rows are a signature component; More is the one grouped list                             |
| System Back on every pushed screen     | No Back on an AI Coach conversation that is the Coach's first screen: the iPhone drawer (bar button, left-edge swipe) and New chat move you | The owner asked for ChatGPT's UX (2026-10-23); the drawer takes the edge swipe Back would own |
| Bouncy symbol and spring effects       | Swap and draw-in effects, zero-bounce springs                                            | The website's motion never bounces or overshoots                                                  |

## Colors

The website's palette, unchanged: cool blue-grey paper and ink, one cyan accent (Wall Street
Prep's own cyan family, darkened for contrast), green kept for progress only, and the study and
difficulty colors whose meanings are locked. The frontmatter
lists the main tokens (`name` light, `name-dark` dark); `Token` in `Tokens.swift` has all of them.
Prep Cyan is the app's tint (`AccentColor`), so system controls and links pick it up.

### Primary

- **Prep Cyan** (`brand`, `focus`, #06709e / dark #3fdcf2): selected and current; links, the caret,
  the focus ring, the tint of system controls; the key actions (Reveal, Next, Send, mock start).
- **Prep Cyan Soft** (`brand-soft`): the quiet fill behind selected things: the selected chip,
  sidebar row, role and Chat/Study pill.
- **Meter Cyan** (`meter`, `chart`, `tier-usually`): generic meters, chart marks, the Often asked icon.
- **Progress Green** (`progress`, `progress-soft`, #1f744c / dark #8cd6ab): only where something is
  done or improving: the Mastered tag, a correct or understood mark, a done check, the levels.

### Neutral

- **Paper** (`page`): every screen's background, under the glass chrome.
- **Surface / Card** (`surface`, `card`): cards, sheets' content, fields. **Sidebar Wash**
  (`sidebar`) on iPad and Mac. **Row Tint** and **Tab Tint** (`row`, `tab`): pressed and hover
  states and tracks.
- **Ink Strong / Ink / Muted / Card Body**: headings, text, metadata, secondary lines.
- **Hairline / Control Border** (`card-border`, `control-border`): dividers between rows; borders
  of the website's own controls.

### Semantic

- **Marks** (`mark-mastered` crown in sky cyan, `mark-star` star in gold, `mark-weak` triangle in
  red, the website's since 2026-10-28) and the study states (`weak`, `shaky`, `star`): meanings
  locked.
- **Applications tracker** (`date-open` and `date-soon` cell fills with their `on-` text,
  `grid-head` and `grid-band` with `on-grid`, the program pills `pill` and `pill-on`): the tracker
  only. **Path map** (`path-*`): Path only.
- **Difficulty** (`level-easy`, `level-medium`, `level-hard`) and **frequency tiers**
  (`tier-always`, `tier-usually`).

### Named Rules

**The Highlighter Rule.** Prep Cyan marks what is selected or current; Progress Green marks what is
done, understood or improving (the Mastered crown keeps its own cyan mark color). Neither is a large fill or a decorative wash, except Home's first-screen blue tiles (The Real Container Rule). Green never
marks selection, links or the focus ring.

**The Token Rule.** Colors only through the `Token` styles (`.ink`, `.muted`, `.brand`, …), never a
literal, so the dark twin comes along.

## Typography

**Font:** Inter (bundled `InterVariable`, OFL), one family throughout. `TextStyle` maps each role to
a Dynamic Type style (`relativeTo:`), so text grows with the student's reading size. Numbers use
`.monospacedDigit()`.

### Hierarchy

iPhone and iPad sizes, then the Mac's (the website's desktop scale):

- **Display** (600, 34 pt / Mac 52 pt, -0.04em, scales with Large Title): the welcome only (its intro lines and greetings).
- **Headline** (600, 28 pt, -0.035em, with Title): page headings where the website has them.
- **Title** (600, 17 pt / Mac 15 pt, -0.015em, with Headline): section headings, question prompts.
- **Body** (400, 16 pt / Mac 13.5 pt, with Body): answers, coach messages, descriptions.
- **Label** (500, 13 pt, with Footnote): metadata, chips, buttons, fields.
- **Caption** (500, 13 pt, with Caption): the smallest metadata. 13 pt is the floor on every
  device, as the website's "less small text" (2026-10-29): a helper line that would need a smaller
  size goes, or stays for VoiceOver only.

System chrome (tab bar labels, navigation titles, menus, alerts) keeps the system font, because
Apple draws it.

### Named Rules

**The One Family Rule.** Inside the content, Inter only, through `.textStyle(_:)`. Hierarchy comes
from weight and size, never a new face or a fixed size that ignores Dynamic Type.

## Layout

- **iPhone (compact width):** one column, full width, 20 pt side gutter (`Space.gutter`).
  The most important information first: the question and the next action outrank everything.
  Secondary details go behind a tap, a sheet or a disclosure, never more than two taps away.
  Dense web tables become rows between dividers. Everything sits inside the safe area.
- **iPad and Mac (regular width):** the website at Laptop L: its sidebar beside the workspace,
  one content column up to 1120 pt with gutters of 3.5% of the width (28 to 64 pt), reading
  surfaces up to 820 pt, side-by-side panels (the drill docks beside the question card).
- **Bottom edge:** composers ride above the keyboard in `.safeAreaBar(edge: .bottom)`; primary
  actions sit where a thumb reaches them, never under the tab bar.
- **Every change from the website's layout** is written in the screen file's header, and every
  navigation change in `Apple/docs/web-fixes.md`.

**The Real Container Rule.** A container marks a real object, boundary or state: the question card,
sheets, menus, charts. No panels inside panels, no boxed rows, no floating dashboard tiles. Home is
the one exception: a compact bento (owner, 2026-10-29, "make it bento style", replacing "Hero +
sections"). Every Home tile has 20 pt corners and no outline (owner, 2026-11-08: "all the corners
the same"). The first screen is blue ("a very light blue, some of them, and then some of them a
darker blue, like the jump back in"): Jump back in's deeper face (Prep Cyan at 16% over Surface) for
Your next step and Jump back in, Brand Soft for the shortcuts and Up next. Every tile under it is
white Surface (owner, 2026-11-08), and quiet: a tile with nothing to show yet (Score trend, Weak
spots, Mock interviews) is not drawn, a row says one thing, and a topic not started is its name and
a chevron (`homeGroupCard(.soft | .deep | .plain)`).
First the hero, Your next step, its
five stages as small icons with no line between them; then the weekly goal and the level as two
half tiles; then full-width tiles (Up next, Pick up where you left off, Upcoming dates, Score
trend, Weak spots, Mock interviews, By topic, Achievements). Every tile names itself
inside, Title 2 at its top with at most one action at the end; there are no headings between
tiles. List rows are words only (no row icons), and run to the tile's edges between hairlines. On
iPad and Mac a main column (the hero, Up next, Pick up where you left off, the progress tiles, By
topic) runs beside a 340 pt rail (the weekly goal and level, Upcoming dates, Achievements). Tiles
sit 12 pt apart on iPhone and 16 on iPad and Mac, with 16 pt inside; hierarchy comes from the
hero's ring and type size, never from shadows or eyebrows.

**The Whole Words Rule.** Text is never clipped by default (owner, 2026-10-23). On Home above all,
every line shows in full: no line limits, no "…", no scaling text down to fit. Words wrap and the
tile grows; if that makes the page longer, the page scrolls. Something too long for its place
moves to a page of its own behind a tap, never gets cut. Scroll areas end at a visible edge or a
fade, never mid-line.

**The First Screen Rule.** Always (owner, 2026-10-23): a dashboard's first screen, as it loads, is a
complete composition that fits the visible viewport on every device and orientation. It ends at a
natural stopping point, the end of a section, never with a tile or section cut off at the bottom
edge. Scrolling is fine once the student starts interacting; what lies below starts below the fold,
not half on screen. Get there with the initial layout, density and spacing (columns that suit the
width, sections sized to the screen), never by hiding content or clipping text (The Whole Words
Rule). Home does this by measuring the viewport and starting the next phase just below the fold;
that start closes up as the page scrolls (what follows rises twice as fast until it sits in place),
so no empty band ever shows once scrolling starts. On iPhone the first screen's tiles (Your next step, the
shortcuts, Up next) share the height left above the fold, as even space above and below what each
holds, so no empty band sits over the tab bar either (owner, 2026-11-17: "too much empty space");
nothing in a tile scales up to fill it. On iPhone, scrolling a long page down hides the
tab bar entirely and scrolling up brings it back (`hidesTabBarOnScroll`); never the minimized
bar's floating button over the page.

## Elevation & Depth

Two layers. The frame floats: the system's bars and sheets, with their buttons plain (the
Little-Glass Rule), and the website's menu panel with its `shadow-lg`. The desk is flat: depth on content is tonal (Paper, Surface, Row, Tab) with hairlines
where surfaces meet. The question card keeps the website's soft two-layer lift, and the AI Coach's
composer a faint one (after ChatGPT's, owner 2026-10-23); nothing else on the desk carries a resting
shadow.
The Duolingo lips (owner 2026-10-31) are not shadows: Home's Start mock, the Path nodes, and the
welcome's main button and choice cards sit on a darker lip of their own color and sink onto it while
pressed (`ChunkyButtonStyle`).

**The Little-Glass Rule** (owner, 2026-10-31: "I don't like the liquid glass", "limit the amount
of liquid glass", then "Yes, app-wide"). Liquid Glass stays only where Apple draws it and the app
can't sensibly replace it: the tab bar, the system back button, sheets, alerts, keyboard bars,
long-press context menus, date pickers and segmented controls. Everything else is the website's
flat look:
- **Bar buttons** in every toolbar are plain glyphs or words with no glass behind them
  (`.sharedBackgroundVisibility(.hidden)` on each `ToolbarItem`).
- **Menus and selects** are the website's own panel (`ActionMenu`: a Surface panel with a Card
  Border, 12 pt corners and `shadow-lg`, Icon Muted glyphs, Ink words, groups between hairlines,
  Delete in Weak red, the chosen option bold Prep Cyan on Brand Soft with no check), never a SwiftUI
  `Menu` or a menu `Picker`. A Form's select is `SelectRow` (or `MenuRow`), a select elsewhere
  `SelectButton`. It opens downward, scrolling the page to make room as the web's `dropDown.ts`
  does, or up from a button at the window's foot (a composer).
- **Content** uses the website's flat surfaces (Card with Card Border, `outlineButton`,
  `pillButton`): no `.glassEffect`, `GlassEffectContainer`, or `.glass` or `.glassProminent`
  button styles on cards, panels, rows, the composer or any button in the page, and never
  hand-rolled with blur.

## Shapes

The redesign's corners (`Corner` in Spacing.swift): 8 pt rows and their selection or hover
highlights, 10 pt controls, 12 pt menus, 14 pt fields and icon tiles, 20 pt cards (every Home tile
and the Home hero among them), 22 pt the student's chat bubble, 24 pt the question card, 26 pt the
composer. A "tile" at 14 pt is a field or an icon tile, never a Home card. Older screens still carry
the website's 6/8/12/16 pt literals (Placement test, the question page, Paper LBO, the Study lists);
they move to `Corner` as they are touched, never to new literals. Spacing is `Space`: 4, 8, 12, 16,
20 (the gutter), 24, 40. Every filled or outlined text button is a full pill. Hairlines are 1 pt;
the selected tab is a 2 pt Prep Cyan underline. System chrome keeps Apple's shapes.

**The Nesting Rule.** The corner radius of an outer container equals the inner element's radius plus
the spacing between them: `outer radius = inner radius + spacing`. Keep this relationship throughout
the interface, so nested corners stay concentric and read as one shape.

- The spacing is the gap from the outer edge to the inner element's edge: the padding between them.
  A hairline stroke does not count.
- It applies wherever an inner shape sits in the corner of an outer one, closer to it than the outer
  radius: a row in a menu, the chosen segment in a segmented bar, a cell in a boxed grid, a picture
  or boxed list at the edge of a card.
- Work the inner radius out from the outer one (`inner = outer - spacing`); never pick it by eye. A
  12 pt menu with 6 pt padding has 6 pt rows (`Corner.menu - 6`). The 12 pt topic bar with 4 pt
  padding has 8 pt segments. Paper LBO's 10 pt grid with 4 pt padding has 6 pt cells.
- The outer radius comes from the scale above. If the sum lands off the scale, change the spacing,
  not the scale.
- Where the spacing is as large as the outer radius or larger (a card's 20 pt padding around its
  content), the two corners are too far apart to read as nested, and the inner element keeps the
  radius of its kind: a row 8 pt, a field 14 pt.
- A pill or a circle inside a pill is already concentric when it is inset by the same amount on
  every side, and a pill button near a card's corner stays a pill.

## Motion

Calm, precise, fast, from `Motion.swift`: zero-bounce springs at the website's timings (feedback
120 ms, reveal 180 ms, disclosure 220 ms, morph 320 ms, grow 480 ms; navigation 0.35 s). Motion
explains a state change and never decorates, bounces, overshoots or loops; the voice orb is the
one ambient loop. In a List, what opens in a row (a question's answer or Details) opens its room at
once and drops into it (`dropReveal`): animating the row's height there draws the row half its
growth lower for a frame, with the rows under it gone.

- **Native touches:** zoom from a question row into its page (iOS); system pushes, sheets and
  back gestures; symbols
  that swap or draw in (star, crown and warning fill; Send to Stop); counts and scores roll with
  `.contentTransition(.numericText())`; the tab bar hides on scroll down and returns on scroll up,
  and its pill follows the finger across the tabs (the one spring with a little give, as the
  system's bar).
- **Haptics:** one per state change, through `.sensoryFeedback`: marks, reveal, option picks,
  submit, drill verdicts (success or warning), the weekly goal reached.
- **Reduce Motion:** `Motion.resolved` turns every spring into a short crossfade and
  `Motion.transition` stops anything from travelling; numbers change instantly.

## Components

**Goes native (Apple's control, the website's labels and copy):**

- **Tab bar** (iPhone, the app's own since 2026-11-01, `PhoneTabBar.swift`): Coach, Questions,
  Home, Explore, Search on a solid Surface capsule, the current tab on a Tab grey pill in Prep Cyan;
  press and slide across it as on the system's bar. Hidden on focus screens (question page, drill,
  study session, mock setup and interview, `tabBarHidden`), while the keyboard is up, and while a
  long page scrolls down. Every screen keeps room for it (`tabBarSpace`).
- **Navigation bars:** large titles on tab roots that collapse on scroll, using the website's page
  heading; the Wall Street Prep wordmark on Progress; inline titles on pushed screens. The system
  back button and edge swipe work at every depth.
- **Toolbars:** New conversation is its own button on AI Coach screens; a sheet's Cancel and its
  action sit in its toolbar (`.cancellationAction`, `.confirmationAction`).
- **Sheets** for the website's dialogs (Filters, Contents, Edit goals, Add to set, a note, Report
  a problem, your own question): medium and large detents on iPhone, popovers or form sheets on
  iPad and Mac. Confirmations are system alerts with the website's exact copy.
- **Form controls:** the app's menu (`ActionMenu`) for selects; one-of choices in a list are
  `ChoiceRow`s (the chosen one bold Prep Cyan on Brand Soft, never a check); the date picker, text
  fields, toggles.
- **Search:** the Search tab's own field in the bottom bar, focused when the tab opens; the
  website's ⌘K palette on iPad and Mac.
- **Empty and not-connected states:** `ContentUnavailableView` with the website's icon, copy and
  button. Books keeps its dashed outline, which is the website's.
- **Gestures and menus:** swipe actions (Star on the leading edge; Mastered and Weak trailing) and
  long-press menus with an answer preview, always next to the visible buttons.
- **Mac:** the sidebar runs the window's full height under the window controls; the window title
  names the page; menu commands and shortcuts (⌘K, ⇧⌘O, the question page's ← → Space); Settings
  (⌘,). iPad gets pointer hover and hardware-keyboard shortcuts.

**Stays the website's** (exact specs in `../DESIGN.md`, Components): the question card (study
card), question rows with their marks, chips, the underline tabs, the Chat/Study switch, the
practice grid, meters and charts, Your next step and the weekly goal ring, panels, the pill buttons
(`pillButton`: primary, brand, secondary, quiet, on the system's button styles; 44 pt on iPhone and
iPad, the system size on the Mac), the AI composer and messages, the voice orb, the logo.

**Focus:** the website's ring, 2 pt Prep Cyan outside the control, never animated, on every
control reachable by keyboard on iPad and Mac.

**Shared pieces (the one way; use these, never a copy):**

| Job | Use | Where |
|---|---|---|
| Text style | `.textStyle(.display … .caption)` | Typography.swift |
| Spacing, corners | `Space.*`, `Corner.*` | Spacing.swift |
| Motion | `Motion.*`, `Motion.resolved(_, reduceMotion:)` | Motion.swift |
| Buttons | `pillButton(_:)`, `outlineButton(_:)`, `ChunkyButtonStyle` | ButtonStyles.swift |
| A one-of choice in a list | `ChoiceRow` | Controls.swift |
| A menu or select | `.actionMenu(…)`, `SelectButton`, `SelectRow` | ActionMenu.swift |
| A sheet's close and header | `SheetClose`, `SheetHeader`, `CloseCircle` | Controls.swift |
| A card | `homeGroupCard()`, `HomeTile` | HomeSections.swift |
| A row that opens something | `HomeRow`, rows in `HomeRowGroup` | HomeCards.swift |
| The chevron at a row's or tile's end | `HomeChevron` | HomeGlance.swift |
| A meter | `MeterStyle`, `Bar` | MeterStyle.swift, DashboardView.swift |
| Tabs | `UnderlineTabs` | UnderlineTabs.swift |
| Empty and not-connected | `EmptyState`, `NotConnectedState` | Shared/Components |
| The iPhone tab bar | `phoneTabBar`, `tabBarHidden`, `tabBarSpace` | PhoneTabBar.swift |

Known duplicates still to fold in (2026-11-02 audit): three toasts (streak, badge, Resume), hand-rolled
chosen-option rows in the sidebar, filters, Paper LBO, Networking, Welcome and Report a problem,
chevrons outside Home, and type, spacing and corner literals in older screens.

## Do's and Don'ts

### Do:

- **Do** match the website at its reference size (375 px for iPhone, Laptop L for iPad and Mac):
  every function, piece of information, state and word, in light and dark.
- **Do** use Apple's control wherever this file says "goes native", and the website's component
  wherever it says "stays the website's".
- **Do** give every control a 44 pt hit area on iPhone and iPad, a VoiceOver label with the
  website's `aria-label` text, and a keyboard path on iPad and Mac.
- **Do** check each screen at the default text size and AX5, at 320 pt wide, in landscape, in dark,
  and with Reduce Motion on; take screenshots from the Simulator, never a browser.
- **Do** fix genuine website breakage at the reference size (clipping, overlap, targets under
  44 pt) with the smallest change that keeps the look, and list it in `Apple/docs/web-fixes.md`.

### Don't:

- **Don't** rebuild what Apple provides (back buttons, sheets, alerts, search fields) as
  web-shaped views, or hide the system back button. (Menus, selects and the iPhone tab bar are the
  exceptions: the Little-Glass Rule.)
- **Don't** put Liquid Glass, blur or glows on content, or use inset grouped cells for questions.
- **Don't** make a gesture the only way to do something.
- **Don't** add features the website doesn't have (widgets, quick actions, Spotlight, Shortcuts,
  sharing content) without the owner's yes, or show a control that doesn't work.
- **Don't** hard-code colors or font sizes, restyle the marks or difficulty colors, or use the
  old blue #0B8ECC.
- **Don't** bounce, overshoot or loop, or animate focus rings.
