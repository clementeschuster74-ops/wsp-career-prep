# Swift architecture contract

Every agent that ports a web file follows this. It exists so ~95 files written in parallel, by
agents that can't compile, fit together the first time Xcode builds them. `Apple/docs/port-map.md`
says which web file becomes which Swift file; the web file is the spec for behavior and copy.

## 1. Ground rules

- **Read first:** your web file and its tests, its rows in `Apple/FEATURES.md`, `Apple/DESIGN.md`
  (the native look; it points into `DESIGN.md` for each web component), `DESIGN.md`,
  `Apple/docs/questions-spec.md` for anything in Questions, and the Swift files of everything your
  web file imports (port-map's "Imports" column). Those Swift files exist when your wave starts;
  read them and call what they actually declare.
- **Write only your own target files** (port-map "Swift target") and your parity test. Never edit
  another agent's file, `Apple/FEATURES.md`, `Apple/STATUS.md`, `Apple/scripts/`, the
  `.xcodeproj`, `.claude/` or anything outside `Apple/`. If you need something another file
  doesn't offer, say so in your report; integrators add it.
- **Never commit or push.** The coordinator commits each wave.
- **Swift can't be compiled here.** Write code you'd bet compiles: Swift 6 language mode, strict
  concurrency, approachable concurrency on, iOS 26 and macOS 26 deployment targets, one
  multiplatform target. No third-party packages; system frameworks only (SwiftUI, Observation,
  Foundation, Charts, Speech, AVFoundation, Security).
- **Locked content:** never edit, invent or re-word questions, IDs, classifications, topics or
  lessons. Read them from `Catalog` (`@Environment(\.content)`). Never invent metrics or progress.
- **No fake data or stubs.** No placeholder screens, TODO bodies, sample students or canned AI
  replies. If a piece can't work yet (it needs a gateway route that doesn't exist), don't show its
  control, and report it. Previews use the real bundled catalog and empty stores.
- **Copy:** visible text is the web's exact strings. Say "Wall Street Prep", never "WSP".
- **Same app as the web, adapted the way Instagram's app differs from instagram.com** (owner,
  2026-10-15; section 7, "Visual fidelity"): functions, content, copy, states and visual identity
  match the web; the shell, interaction and information layout follow the platform; genuine
  breakage at a size is fixed and listed in `Apple/docs/web-fixes.md`. No other ad-hoc changes,
  even where the web looks weak.

## 2. Folders and names

| Folder | Holds | Isolation |
|---|---|---|
| `Shared/Content` | `Catalog` (done) | Sendable |
| `Shared/Logic` | pure ports of `src/data` and pure `src/lib` | nonisolated, Sendable values |
| `Shared/Persistence` | stores: progress, role, goals, learner, appearance, drafts, chats | `@MainActor @Observable` |
| `Shared/Networking` | `APIClient` and one file per gateway route family | actor / Sendable |
| `Shared/Speech` | speech in and out, waveform, orb pacing | `@MainActor @Observable` |
| `Shared/Design` | tokens, type, motion (done), button styles | — |
| `Shared/Components` | views used by more than one feature | `View` |
| `Features/<Area>` | one folder per area: Questions, Drill, Progress, Welcome, Coach, Study, Mock, Search, More | `View`, view models `@MainActor @Observable` |
| `Platform` | `Navigation.swift` (done), shell, sidebar, routes, deep links | |
| `Tests` | Swift Testing parity tests, `<Name>Tests.swift` | |

**Web module → Swift namespace.** `src/data/foo.ts` and pure `src/lib/foo.ts` become
`enum Foo { … }` in `Shared/Logic/Foo.swift` (UpperCamel of the file name; `nextStep.ts` →
`NextStep`, `planSchema.ts` → `PlanSchema`). Exported functions and constants keep their web
names as `static` members (`Focus.weakConcepts(…)`, `QuestionMeta.SORTS`). Exported types are
nested with their web name (`Mock.Setup`, `Plan.Reply`) unless section 3 or the content model
names them. String unions become `enum X: String, Codable, CaseIterable` with the web's strings
as raw values. Records the web stores keep the web's JSON keys (`Codable`, no custom keys unless
a key isn't a valid Swift name). Phase 1a's files (`Relevance`, `Matching`, `QuestionMeta`,
`QuestionOrder`, `Questions`, `Utils`, `Drill`, `Progress`, `Curriculum`, `StableSort`) follow
this already; extend them in place when port-map says **extend**.

**Plain strings, as phase 1a:** role (`"Investment Banking"`, curriculum `ROLES`), depth
(`"focused"` / `"comprehensive"`), topic (= `Chapter.name`), section, lesson and question IDs,
question numbers (`"ACC-12"`). Timestamps are `Double` milliseconds since 1970, as the web stores
them. Functions that need content take `in catalog: Catalog` as the last parameter.

**Don't shadow SwiftUI.** `Shared/Content` declares `Section`, so in views write
`SwiftUI.Section` for list sections. Never declare types named `Tab`, `Menu`, `Label`, `Text`,
`Group`, `Form`, `Grid`, `Table`, `Link`, `ProgressView`, `Toggle` or `Picker`. The Progress page
is `ReportCardView`.

## 3. State

**Stores are the web's module-level stores.** Each is `@MainActor @Observable final class` with
`static let shared`, injected once by `RootView` with `.environment(X.shared)` and read in views
with `@Environment(X.self) private var x`. Web hooks like `useProgress()` / `useRole()` become
reading the store; Observation re-renders.

**Except `Router`, `CoachBridge`, `ChatModel`, `ResumeEditor` and `MockRetention`: one per
window, never `.shared`.** Mac ⌘N and iPad Stage Manager open several windows of one app; a shared router would
move every window at once and its per-window restored place (DeepLinks `restoresNavigation()`)
would fight. `RootView` owns them as `@State` (`Router()`, then `CoachBridge(router:)` and
`ResumeEditor(router:)` with it, `ChatModel`, and `MockRetention()`, its
kept mock setup and interview models) and injects them with `.environment`. Stores hold the student's data, so they stay shared
across windows.

| Store | Web | File | Persists to |
|---|---|---|---|
| `ProgressStore` | `data/progress.ts` | `Shared/Persistence/ProgressStore.swift` | `Application Support/<bundle id>/question-progress.json` (`StoreFiles.folder`), the web's `question-progress` JSON exactly |
| `RoleStore` (`role`, `depth`, `roleChosen`) | `lib/role.ts` | `RoleStore.swift` | UserDefaults keys `role`, `depth` |
| `GoalsStore` | `lib/goals.ts` | `GoalsStore.swift` | UserDefaults `goals` (the web's JSON) |
| `LearnerStore` | `lib/learner.ts` | `LearnerStore.swift` | UserDefaults `learner` |
| `AppearanceStore` | `lib/theme.ts` | `AppearanceStore.swift` | UserDefaults `theme`; applied with `.preferredColorScheme` |
| `DraftStore` | `lib/composerDraft.ts` | `DraftStore.swift` | UserDefaults, the web's keys |
| `ChatStore` | `data/coachChats.ts` + Chat | `ChatStore.swift` | `Application Support/<bundle id>/coach-chats.json` |
| `Router` | `lib/router.ts`, `lastPlace.ts` | `Platform/Navigation.swift` (done) | `SceneStorage` (deep-link agent) |
| `CoachBridge` | `lib/coachBridge.ts` | `Features/Coach/CoachBridge.swift` | memory only, one per window |

- **ProgressStore** holds `private(set) var state: Progress.State` (the web's `Progress` type, in
  `Shared/Logic/Progress.swift`, all fields with the web's keys and defaults so an old or partial
  file still decodes). Every web mutation (`toggleStar`, `toggleTag`, `recordDrill`, `setNote`,
  `saveMine`, `deleteMine`, `saveSet`, `toggleInSet`, `saveConversation`, `saveMock`,
  `savePlacement`, `savePlan`, `resetProgress`, `restoreBackup`, …) is an instance method with
  the web's name and arguments, keeps the web's validation and limits (`Progress.LIMITS`), checks only the entry it
  changes, and hands a Sendable snapshot to `StoreWriter` (a serial background writer that keeps
  only the latest save). `flush()` writes now; RootView calls it when the scene leaves `.active`. `backupText()` / `readBackup(_:)` produce and read
  the web's backup JSON byte-compatible, so a web export imports. Pure readers that take a
  `Progress` on the web (`setsByDate(p)`, `mocksByDate(p)`) are `static` on `enum Progress` and
  take `Progress.State`. Readers of the web's module global (`drillHistory(id)`, `noteOf(id)`,
  `ownQuestion(id)`) are instance methods.
- **Decision to flag:** the plan said SwiftData; this round uses the web's own JSON in one file
  behind `ProgressStore`, so backups stay identical and nothing else depends on storage. Moving
  to SwiftData + CloudKit later changes only `ProgressStore`'s internals.
- **View-local state** is `@State`; a screen with real logic (drill, session, mock, placement)
  gets a `@MainActor @Observable final class <Screen>Model` in the same feature folder, owned
  with `@State private var model = …`.
- **Drafts are never lost:** anything the web saves as a draft goes through `DraftStore`.

## 4. Navigation

`Platform/Navigation.swift` defines `Page` (destinations), `Route` (pushed screens),
`QuestionView` (the Question Bank's list state) and `Router`. Use them; don't declare others.

- Go somewhere: `router.open(.question(number: x.number, list: view))`, `router.open(.studySession(lesson: id, from: x.id))`.
  Change destination: `router.select(.questions)`. Replace (web `replace: true`):
  `router.replace(with:)`. Filters change `router.questionView`, they don't push.
- Each destination's root is a `NavigationStack(path: router.path(for: page))` with
  `.navigationDestination(for: Route.self)` that the shell (App.tsx's agent) owns; feature views
  never create their own `NavigationStack` for routes.
- Sheets, alerts and menus are local view state, not routes (the web's dialogs).
- If your screen needs a `Route` case that doesn't exist, report it; the shell integrator adds it.
- **Opening a question** pushes its page on every device, as the web does at both sizes
  (FEATURES Q-27, Q-28: the list and its scroll are kept on return). On iPad and Mac the drill's
  Coach panel docks beside the card, as the web's does at Laptop L (D-01).
- **Zoom into a question** (plan §2, iOS only): each destination root declares `@Namespace` and
  sets `.environment(\.questionZoom, ns)`; question rows add `.matchedTransitionSource(id: number,
  in: ns)` when it's set, and the shell's `.question` destination adds
  `.navigationTransition(.zoom(sourceID: number, in: ns))`.
- **Menu commands and shortcuts** act on the focused window: `RootView` adds
  `.focusedSceneValue(router)`; `WSPPrepApp`'s `.commands` read `@FocusedValue(Router.self)`
  (⌘K search, ⇧⌘O new conversation, the question page's ← → Space). ⌘N stays the system's New
  Window; the shell publishes New conversation with `.focusedSceneValue(\.newConversation, …)`.
  The Mac also gets a `Settings` scene (⌘,) with More's settings (FEATURES SD-01).
- **The shell adapts per platform, like Instagram's app vs instagram.com** (owner, 2026-10-15).
  - Compact width (iPhone): a bottom `TabView` with Progress, Questions, AI Coach, Search
    (`Tab(role: .search)`) and More, in place of the web's phone top bar and menu. Each tab is a
    `NavigationStack` with the system navigation bar (back button and title in place of the
    web's breadcrumb). The Search tab holds the web's search plus the Chats group's Pinned and
    History; New conversation is the AI Coach tab's toolbar button; More holds the profile and
    settings (the web's profile card content). Native sheets, swipe actions, context menus and
    pull to refresh where they fit, full-width screens.
  - Regular width (iPad, Mac): the web at Laptop L. The web's sidebar drawn by
    `Platform/Sidebar.swift` beside the workspace (an `HStack`, not `NavigationSplitView`, so it
    keeps the web's look, width and 56 pt icon rail when collapsed, SH-08), with its Chats group,
    flyouts as popovers and profile footer; the web's breadcrumb on AI Coach pages; search is the
    web's palette (⌘K). The Mac also keeps its Settings scene (⌘,). iPad keeps every visited
    destination's stack alive while hidden; the Mac builds only the destination showing (its
    toolbar and title are the window's), so what the web keeps mounted lives outside the views,
    one per window: the mock models (`MockRetention`), the Resume/Networking editor
    (`ResumeEditor`) and the Chat (`ChatModel`: the open chat, the held request and each chat's
    staged files and answer switch; drafts are in `DraftStore`).
  - All six destinations are shown (owner, 2026-10-15). On iPhone, Resume Builder, Networking
    and Books are rows under More; on iPad and Mac they are sidebar rows in the web's order. Each
    shows the web's real state: Resume Builder and Networking open the gateway's editor
    (`Features/Resume/ResumeBuilderView.swift`) or show "… is not connected" with a working
    Reconnect (re-probes the gateway) and "Open the full local workspace" (opens the gateway's
    workspace in the default browser); Books is the web's placeholder ("No books loaded").
    A control that can't work natively is left out and listed as an owner question, never faked.
    The Demo flask and Live voice stay deferred.
- **Native chrome, web content** (owner, 2026-10-15: clemente chose "Native controls", the
  senior review's recommendation). The system owns the
  frame around the app, in Liquid Glass: the tab bar (minimized on scroll; hidden on focus
  screens: the question page, the drill, a study session, mock setup and interview), navigation
  bars, back buttons and toolbars, sheets (detents on iPhone, popovers on iPad and the Mac),
  confirmations as system alerts with the web's copy, menus, pickers and other form controls
  (selects, the role and depth choices, dates, text fields, with the web's labels), search
  fields, and empty and not-connected states (`ContentUnavailableView` with the web's icon, copy
  and button). On the Mac the sidebar runs the window's full height under the window controls.
  Everything that carries the student's information or the brand stays the web's component, in
  its colors and copy (section 7): the question card, question rows and study marks, chips, the
  underline tabs, the Chat/Study switch, the practice grid, meters and panels, pill buttons, the
  composer and messages. Liquid Glass is for chrome only, never cards or panels (the web's
  Flat-At-Rest rule). Motion stays calm: Motion.swift's zero-bounce springs, symbols that swap or
  draw in and never bounce (the web's motion "never decorates, bounces, overshoots or loops").
  No gesture is the only way to do something.
- **Navigation may follow Apple's guidelines** (owner, 2026-10-15: "if the navigation is
  different because Apple iOS guide and it improves the flow of the app you should do that").
  The features are the web's: every function, piece of content and state, nothing dropped or
  added. How the student moves between them (push or sheet, where an action lives, back behavior,
  tab bar or toolbar or inline, how a flow starts and ends) may differ where the HIG calls for it
  and it flows better. Each change goes in the screen file's header and in the "Navigation
  changes" table of `docs/web-fixes.md`, and every web feature stays reachable. The HIG's system
  features (widgets, quick actions, Spotlight, Shortcuts, activity views) are not built.

## 5. Networking (the gateway)

- `Shared/Networking/APIClient.swift` (aiTransport.ts + ownerFetch.ts): `actor APIClient` with
  `static let shared`. `func post<Body: Encodable & Sendable, Reply: Decodable & Sendable>(_ path: String, _ body: Body, timeout: Duration, validate: @Sendable (Reply) -> Bool = { _ in true }) async -> Reply?`
  mirrors `aiPost`: nil on no gateway, non-2xx, timeout, cancellation, bad JSON or failed
  validation, never throws. Also `get` for status routes. Paths are the web's (`/api/drill`,
  `/api/session`, `/api/interview`, `/api/plan`, `/api/plan/next`, `/api/voice`,
  `/coach-api/coach`, `/coach-api/question-reports`, `/coach-api/study-playlists/generate`).
- The base URL comes from settings: `GatewaySettings.baseURL` (UserDefaults `gatewayURL`, set in
  Profile › Gateway). No base URL means every call returns nil at once and the web's offline path
  runs (rule-based drill scoring, local next step, and so on). The optional owner key lives in
  the Keychain and is sent as `X-WSP-Owner` only to the gateway's paid paths, with redirects
  refused, as `ownerFetch` does.
- One file per route family (`DrillAI`, `SessionAI`, `InterviewAI`, `CoachAPI`, plan calls inside
  `Plan`/`NextStep`): request and reply types are `Codable` with the server's exact field names
  (read `server/<name>.ts` and `api/<name>.ts` for the contract, `data/aiReplies.ts` for reply
  checks). Same deadlines as the web. App AI is DeepSeek behind the gateway; no provider keys in
  the app; never Anthropic. Red Book / Blue Book text is never sent.
- Cancel with Swift task cancellation (the web's `AbortSignal`): calls run in `.task` or a stored
  `Task` the model cancels when its screen goes away.

## 6. Speech

`Shared/Speech/Speech.swift` (speech.ts): `@MainActor @Observable final class SpeechRecognizer`
(SFSpeechRecognizer + AVAudioEngine, on-device when available, partial results, the web's states)
and `@MainActor @Observable final class SpeechVoice` (spoken replies: `/api/voice` audio when the
gateway says it's ready, otherwise `AVSpeechSynthesizer`). Microphone and speech-recognition
usage strings belong in the target's Info.plist, which the Mac thread owns: list the keys and text
you need in your report. Live voice (GPT-Live) is deferred.

## 7. Views

- **Visual fidelity (owner, 2026-10-15, binding; "The function should be more or less the same,
  think about how Instagram differ on Mobile and on Web"):** each screen does what the web does
  (same features, flows, content, copy and states, nothing dropped or invented) and keeps its
  visual identity. Keep the React file's layout, hierarchy, order, copy, colors, typography (sizes,
  weights, tracking), spacing, radii, borders, shadows, icons and every state, read from the
  React markup, its Tailwind classes and `src/index.css` (component rules included), mapped to
  `Token` colors and `TextStyle`, or an exact `Font.custom` size where no style matches. The
  reference, constantly, is the web's rendered HTML: on iPhone, the web at Mobile width (375 px,
  its `max-sm` / phone rules); on iPad and Mac, the web at Laptop L (1440 × 900). What adapts is
  the shell and interaction (section 4: the iPhone tab bar and navigation bar, native sheets,
  swipe actions, context menus, pull to refresh, full-width screens, the keyboard) and how
  information is laid out per device (next bullet), the way Instagram's app differs from its
  website; the screen's own components (the web's tabs with
  their underline, chips, buttons, rows, cards) stay the web's, and the chrome, form controls,
  dialogs and empty states are the system's (section 4, "Native chrome, web content"). Never "improve" on
  the web on your own initiative. Two exceptions only: genuine breakage (next bullet) and
  something that genuinely can't work natively, which gets the closest match and goes in your
  report as a question for the owner. Icons: the web's Lucide or Phosphor glyph, or the closest SF Symbol at the same size and stroke weight. Decisions the
  owner already made still stand (one continuous question list, Q-29).
- **How information is displayed adapts to the device** (owner, 2026-10-15: "I am more talking
  about information is displayed"). The web screen at each size is the reference for what
  information and functions exist and for the look; how it is laid out follows the device, the
  way Instagram shows the same posts and data differently in its app and on its website.
  - iPhone: one column, the most important information first (the question and the next action
    outrank everything); secondary details behind a tap, a sheet or a disclosure; dense web tables
    and grids become lists (rows between dividers) or the web's cards.
  - iPad and Mac: the web's wider Laptop L presentation is the guide (columns, side by side).
  - Nothing is dropped: every piece of information and every function stays on the screen or one
    tap away (two at most), with the web's copy.
  - Decide each screen's iPhone presentation deliberately, and write it in the file's header
    comment: what moved compared with the web at 375 px (hidden behind what, reordered, turned
    from a table into a list) and why. The reviewer checks the header against the screen.
- **Genuine breakage is fixed and listed** (owner, 2026-10-15). Where the web at the reference
  size is actually broken (content clipped or cut off, elements overlapping, tap targets under
  44 pt, text that wraps badly or overflows, a control that can't be reached), fix it natively
  with the smallest change that keeps the look, and list it in your report under "Web fixes"
  (screen, web file:line, size, reference shot, what breaks on the web, what native does
  instead). Taste is not breakage. The
  integrator copies every fix into `Apple/docs/web-fixes.md`, which the owner reads.
- **Reference shots:** `/mnt/project-files/web-reference/` (README maps each shot to its route):
  `mobile/` is the web at 375 px, `laptop-l/` at 1440 × 900, each light and dark. Match them.
- **Checks:** reviewers check every view against the React file and `src/index.css`; the Mac
  thread compares running screens with the web side by side and reports mismatches and web
  breakage.
- **Look:** `Apple/DESIGN.md`, which is `DESIGN.md` translated to native. Paper background
  (`.page`), ink text, Bankers' Green (`.brand`) only for selected, current or improving.
  Colors only through the `Token` `ShapeStyle`s (`.ink`, `.muted`, `.brand`, `.cardBorder`, …),
  never literals. Text through `.textStyle(.title)` etc. (Inter scaled with Dynamic Type);
  numbers `.monospacedDigit()`. Rows between dividers, not boxed cards. Liquid Glass only on
  system chrome.
- **Motion:** `Motion.navigation`, `.control`, `.reveal`, `.disclosure`, `.morph`, `.grow` via
  `.motion(_:value:)` or `withAnimation(Motion.resolved(…, reduceMotion:))`; transitions via
  `Motion.transition(reduceMotion:)`. Read `@Environment(\.accessibilityReduceMotion)`. Scores
  count with `.contentTransition(.numericText())`. Haptics with `.sensoryFeedback` on marks,
  reveal, submit, scoring and mastering.
- **Accessibility:** every control has a label (the web's `aria-label` text), 44 pt minimum hit
  area (`.contentShape` + frame), works at AX5 (stack vertically with `ViewThatFits` or
  `@Environment(\.dynamicTypeSize)`), keyboard and pointer on iPad and Mac
  (`.keyboardShortcut` for the web's shortcuts, `.focusable`, `.hoverEffect` on iOS), VoiceOver order
  and grouping (`.accessibilityElement(children: .combine)` on rows), light and dark.
- **Platforms:** one source. Wrap iOS-only API in `#if os(iOS)`, macOS-only in `#if os(macOS)`.
  iOS-only, so they break the Mac build unwrapped: `.hoverEffect`, `.keyboardType`,
  `.textInputAutocapitalization`, `.textContentType(.URL/.password…)`,
  `.navigationBarTitleDisplayMode`, `.fullScreenCover`, `EditButton`, the `.topBarLeading`,
  `.topBarTrailing` and `.bottomBar` placements, `AVAudioSession`, `UIApplication` and other UIKit
  types, and `horizontalSizeClass`. Prefer cross-platform placements (`.primaryAction`,
  `.automatic`, `.cancellationAction`, `.confirmationAction`). For iPhone vs iPad and Mac layouts
  read `@Environment(\.isRegularWidth)` (Navigation.swift).
- **Lists:** rows are the web's row markup with its visible controls (Star, Mastered, Weak, the
  row's … menu), dividers and spacing. A list with many rows or swipe actions (the bank, Your
  list, Sets, chats) is a `List` styled to look like the web's (`.listStyle(.plain)`, hidden
  scroll background, page-colored rows, the web's row insets and `.cardBorder` separators):
  `.swipeActions` does nothing in a `ScrollView` or `LazyVStack`. On iOS, question rows also get
  Star on the leading swipe, Mastered and Weak on the trailing one, and the same marks in
  `.contextMenu` with a `preview:` showing the answer (the peek); the visible marks stay.
  Refreshable screens use `.refreshable`.
- **Sheets** (the web's dialogs; not routes): native sheets with the web dialog's content, copy
  and buttons. A sheet may have its own `NavigationStack` for its title and toolbar. Every sheet
  has Cancel (`.cancellationAction`) and its action (`.confirmationAction`): a Mac sheet can't be
  swiped away. Size forms with `.presentationSizing(.form)`. Full-screen drill and mock use
  `.fullScreenCover` on iPhone only.
- **Composers** (drill, Chat, study, mock) sit in `.safeAreaInset(edge: .bottom)` so they ride
  above the keyboard, with `.scrollDismissesKeyboard(.interactively)`; never an overlay.
- **Impeccable:** its context for the native app is `Apple/PRODUCT.md` and `Apple/DESIGN.md`
  (platform `ios`, so its iOS rules apply), which it reads when the target is under `Apple/`.
  Before you finish, run the critique, adapt and polish passes in your head against your
  screen: hierarchy (the question and the next action outrank everything), one primary action,
  nothing decorative, every state (empty, loading, error, offline, long text, AX5, dark)
  handled.
- Give each screen a `#Preview` that loads the real catalog:
  `.environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))`
  plus the stores it reads (`.environment(ProgressStore.shared)`).

## 8. Tests

Port your web file's `*.test.ts` to `Apple/Tests/<Name>Tests.swift` with Swift Testing
(`import Testing`, `@testable import WSPPrep`, `@Test`, `#expect`), the same inputs and expected
outputs. Phase 1a's `*ParityTests.swift` show the pattern. Store tests use a store pointed at a
temporary file, never the real one. React-only assertions (DOM, focus rings) are listed in your
report instead.

## 10. Lessons from the wave 1 review (binding)

- `horizontalSizeClass` doesn't exist on macOS: read `@Environment(\.isRegularWidth)`.
- A `static func` on a `View` is `@MainActor`. If a test or nonisolated code calls it, mark it
  `nonisolated static func`.
- `@Environment(Store.self)` traps when nothing injects it. `RootView` injects every store,
  `Router` and `CoachBridge`. Previews inject what they read, using test instances that don't
  write the real UserDefaults or files.
- Never delete the student's data to make room. An unreadable file goes aside under a unique
  name (`<name>.unreadable-<ms>.json`), never with `removeItem`. Records that fail to decode are
  kept aside before the next save rewrites the file.
- Main-actor work stays small: no whole-state encode, parse or compare on every keystroke or tap.
  Persist a Sendable snapshot on a background writer that coalesces to the latest save, and flush
  when the scene goes inactive.
- Audio sessions end. Observe interruptions, route changes and engine configuration changes, and
  finish or rebuild through the normal end path, so no state stays "listening" or "speaking".
- Gateway URLs: `http` only for `localhost`, `127.0.0.1` and `::1`, `https` otherwise. Keychain
  writes update first, then add, and never delete before a successful write.
- Tests that use a UserDefaults suite remove it with `defer { removePersistentDomain(forName:) }`.
  A test of cancellation or timing must be able to fail: deliver the late reply, then expect nil.
- Parse the web's formats the way the web does: URLSearchParams decodes each valid `%XX` on its
  own, and JSON from the web may hold lone surrogate escapes.
- Store everything the web stores, field for field, even fields this screen doesn't read
  (`Mock.Setup.count`, `whole`): a backup round trip must not lose data.
- Only take keyboard focus when nothing else has it, and give focus back to the control that
  opened a dialog when it closes.
- From the Mac compile of wave 1: an `init` with default arguments on a `@MainActor` class whose
  `static let shared` calls it must be `nonisolated init` (it only stores its arguments). Never
  nest `#require` inside `#require` or `#expect`: unwrap into a `let` first.
- A goldens file whose base case the web rejects proves nothing. Check each golden set has both
  accepted and rejected cases; if the web rejects real data, say so in your report, don't copy it.

## 9. Your report

Return: the files you wrote; FEATURES.md row IDs you built; anything you couldn't do and why;
every symbol you call from another file that you couldn't confirm exists (name and expected
signature); new `Route` cases or store methods you need; Info.plist keys; and any web behavior you
changed for the platform, with the reason.
