# Wall Street Prep Interview Prep for Apple devices

A native SwiftUI app for iPhone, iPad, Mac, Apple Vision Pro and Apple Watch, rebuilt from the web
app in `src/` (the same app that `WSP Interview Prep.html` bundles). Mobile first, as smooth as a
first-party Apple app, built in Xcode 27 with Claude, and set up so an agent can run long stretches
of it without supervision.

Original status (2026-10-14): plan, not started. Source of truth for behavior: `career-workspace-release` (`9381912`).

## Status note, 2026-11-08 (against `03e13f09`)

The rest of this document is the original plan, left as written. What `Apple/` actually contains
now, and where it differs:

- **Built:** a working SwiftUI app, `Apple/WSPPrep.xcodeproj`, with 134 files in `Apple/Tests/`.
  `Apple/Features/` has Applications, BrainTeasers, Coach, Drill, Home, Mock, More, Networking,
  Progress, Questions, Resume, Search, Study and Welcome; `Apple/Widgets/` has a daily-question
  widget. Per-feature status is tracked in `Apple/FEATURES.md` and `Apple/STATUS.md`, not here.
- **Devices:** iPhone, iPad and Mac only. The project has four targets (WSPPrep, WSPPrepTests,
  WSPPrepUITests, WSPPrepWidgets) and builds for iphoneos, iphonesimulator and macosx. There is no
  visionOS or watchOS target; `Apple/STATUS.md` records the owner's scope as iOS, iPadOS and macOS.
- **Content:** 1,852 questions, not 2,104 (`Apple/Tests/RelevanceParityTests.swift`).
- **Persistence:** local files and UserDefaults (`Apple/Shared/Persistence/ProgressStore.swift`).
  There is no SwiftData or CloudKit, so no cross-device sync and no sync test.
- **Navigation:** pages are Home (the web's Progress, renamed), Path, Questions, Coach, Resume
  Builder, Networking, Applications and Books (`Apple/Platform/Nav.swift`). The iPhone bar is drawn
  by the app (`Apple/Platform/PhoneTabBar.swift`), with Explore and Search added to the page tabs
  (`Apple/Platform/AppShell.swift`); iPad and Mac use a `NavigationSplitView` sidebar.
- **Design:** the tokens follow the current web redesign, not section 2's: page `#f6f8f9` light and
  `#0f1216` dark, Prep Cyan `#0b8ecc`, no Liquid Glass (`Apple/Shared/Design/Tokens.swift`,
  `Apple/DESIGN.md`). Inter mapped to Dynamic Type is as planned.
- **Resume Builder, Networking, Books:** Resume Builder and Networking are native
  (`Apple/Features/Resume/`, `Apple/Features/Networking/`), and Applications was added. Books is a
  page in the navigation (`Nav.swift`); its contents were not checked here.
- **Voice:** live voice exists through a web bridge (`Apple/Shared/Voice/LiveVoice.swift`,
  `LiveVoiceWebView.swift`, `live.html`) and dictation goes through the gateway's
  `/api/voice/transcribe` (`Apple/Shared/Speech/Dictation.swift`); on-device recognition uses
  `SFSpeechRecognizer`, not `SpeechAnalyzer`.
- **Checks:** `Apple/scripts/check.sh` and `check.py` run the matrix. `Apple/UITests/` holds only
  `LaunchTests.swift`; the planned accessibility audit, scroll-hitch and launch-metric tests, and
  the screenshot matrix are not in the repo (only in earlier docs and `Apple/Archive/`).
- **Not rechecked:** section 7 (workspace readiness, 2026-10-14) is a host snapshot, not verified
  here; `Apple/STATUS.md` now says the Xcode bridge is connected. `PRODUCT.md` at the repo root
  now points to `Apple/PRODUCT.md` for the native app.

---

## 1. What we want

A candidate opens the app on whatever Apple device is closest and practices **saying** interview
answers. They pick up exactly where they left off, on any device.

**Mobile first, free to redesign, no feature deleted.**

- Every screen is designed for iPhone first, and the other devices adapt from it.
- Layout, navigation and interactions may change freely to suit the device. The web layout is not a template.
- Every feature in `PRODUCT.md` and the web app must still exist somewhere. `Apple/FEATURES.md` tracks each feature from the web app to its native home, marked planned, built, or verified.
- Features can be merged, moved, or hidden behind progressive disclosure. Dropping one requires the user's sign-off.

The features (where they live is open to redesign):

| Surface                           | Web today                                                                        | Native                                                               |
| --------------------------------- | -------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| Progress (landing)                | practice grid, next step, weekly goal, level, trends, weak spots                 | same, plus widgets and a Watch complication for streak and next step |
| Questions                         | Your list / All / My questions / Sets, filters, Weak · Starred · Mastered, drill | same; drill by voice is the main action                              |
| AI Coach                          | Chat \| Study switch; Study starts a Study session or a Mock interview           | same, with native speech in and out                                  |
| Resume Builder, Networking, Books | embedded web modules                                                             | phase 5 decision (section 6)                                         |

These rules from `CLAUDE.md` carry over unchanged:

- The 2,104 questions, their IDs and their classifications are locked, and are never edited or invented.
- Study states are Mastered, Starred and Weak. Flag reports a problem.
- App AI is DeepSeek only, behind the gateway. No provider keys go in the app, and no Anthropic keys anywhere.
- Visible text and AI replies always say "Wall Street Prep", never "WSP".
- Red Book and Blue Book text is never bundled or sent anywhere.

### Devices

All devices share one multiplatform SwiftUI codebase. Each gets a layout made for it, not a stretched phone layout.

| Device                | Role                                                | Layout                                                                                                                                   |
| --------------------- | --------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| iPhone (design-first) | the main practice device                            | tab bar: Progress, Questions, Coach, More; full-screen drill and mock                                                                    |
| iPad                  | study desk                                          | `NavigationSplitView` sidebar (mirrors the web sidebar); question list plus detail side by side; keyboard shortcuts; Stage Manager sizes |
| Mac                   | laptop users (the web app's biggest audience today) | native macOS target (not Catalyst): sidebar, menus, ⌘K search, multiple windows                                                          |
| Apple Vision Pro      | focused mock-interview room                         | native visionOS window with glass materials; same views as iPad                                                                          |
| Apple Watch           | companion only                                      | today's next step, streak, and a one-question spoken drill; no browsing                                                                  |
| Apple TV              | **excluded**                                        | typing- and speech-heavy product with no good input on TV; revisit only if asked                                                         |

## 2. The vibe

The design brief is "The Analyst's Desk" (`DESIGN.md`) translated to native. The app should feel calm, precise and serious, the way a Wall Street Prep instructor's desk does. It is not a game.

- **Quiet paper, dark ink, one highlighter.** Use the design tokens from `src/index.css`: faintly green paper (`#fafbfa`), near-black ink (`#0f1318`), and Bankers' Green (`#236747`) only for what is selected, current or improving. Dark mode uses the existing `-dark` tokens.
- **The question and the next action outrank everything.** Rows sit between dividers rather than inside boxed cards. Badges, helper text and decoration are rare.
- **Liquid Glass only on system chrome** (tab bar, toolbars, sheets, Vision windows). Content stays on paper.
- **Inter for brand fidelity, mapped to Dynamic Type** with `relativeTo:` so it scales like system text. Numbers use tabular figures.
- **Motion that explains, never decorates.**
  - System springs (`.smooth` for navigation, `.snappy` for controls) that can be interrupted.
  - A zoom transition from a question row into its drill.
  - Scores that count up (`contentTransition(.numericText())`).
  - Haptics on submit, on scoring, and on mastering a question.
  - One `PhaseAnimator` "listening/thinking" indicator, adapted from `open-swiftui-animations` (`AIThinkingAnimations/Thinking.swift`).
  - With Reduce Motion on, everything becomes a crossfade.
- **Speech is the hero.** The microphone is the main action in the drill and the mock. Your answer appears immediately, AI replies stream in, and drafts are never lost.

## 3. How we know it worked

Every criterion has a check that an agent can run. "Done" means these checks pass and there's evidence for each one, not that it looks right in one screenshot.

| Area          | Bar                                                                                                            | How it's checked                                                                                                                            |
| ------------- | -------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| Parity        | the same inputs give the same lists, tiers, scores, readiness and next steps as web                            | Swift Testing parity tests ported from `src/**/*.test.ts` and `server/*.test.ts`, fed the same fixtures                                     |
| Content       | all 2,104 questions load with unchanged IDs and classifications                                                | a test compares the bundled JSON hash and counts to `src/data/questions`                                                                    |
| Smoothness    | no hitches while scrolling the full bank, opening a drill, or submitting                                       | XCUITest with `XCTOSSignpostMetric.scrollDecelerationMetric` and hitch-ratio baselines; an Instruments Hitches run before each phase closes |
| Launch        | interactive in under 400 ms warm, on simulator; device numbers recorded separately                             | `XCTApplicationLaunchMetric`                                                                                                                |
| Layout        | no clipping or overlap at the smallest and largest size of each device, Dynamic Type up to AX5, light and dark | a screenshot test matrix (section 5) reviewed against `DESIGN.md`                                                                           |
| Accessibility | VoiceOver labels and order, 44 pt targets, Reduce Motion, keyboard and pointer on iPad and Mac                 | `XCUIApplication.performAccessibilityAudit()` in UI tests, plus a manual VoiceOver pass                                                     |
| Data safety   | progress, drafts and mock history survive app kill, update and device change                                   | UI test: answer, kill, relaunch, verify; a sync test across two simulators                                                                  |
| AI            | drill, session, mock and plan calls work against the gateway; offline fallback matches web                     | integration tests against a local gateway on spare ports                                                                                    |

Anything that can only be confirmed on a real device (thermal behavior, actual 120 Hz, the microphone in a noisy room, the Watch) is listed as unverified until someone runs it on a device.

## 4. Architecture

```
Apple/                         (new folder in this repo; web app untouched)
├─ WSPPrep.xcodeproj           targets: WSPPrep (iOS, iPadOS, macOS, visionOS), WSPPrepWatch, Widgets
├─ Shared/
│  ├─ Content/      ContentStore actor: decodes bundled JSON once, off the main thread, into indexes
│  ├─ Logic/        Swift ports of src/data (relevance, readiness, focus, forYou, drill, mock, plan…)
│  ├─ Persistence/  SwiftData models + CloudKit sync (progress, role, goals, drafts, mocks, sets)
│  ├─ Networking/   APIClient: async/await URLSession, timeouts, one retry, cancellation, typed errors
│  ├─ Speech/       SpeechAnalyzer/SFSpeechRecognizer in, AVSpeechSynthesizer or /api/voice out
│  └─ Design/       tokens from src/index.css, Inter + Dynamic Type, Motion.swift, row components
├─ Features/        Progress, Questions, Coach (Chat, Study, Mock), More; one view model per screen
├─ Platform/        per-device navigation shells only (TabView vs NavigationSplitView, Watch UI)
├─ Tests/           parity, content, persistence, API (Swift Testing)
├─ UITests/         flows, performance metrics, accessibility audits, screenshot matrix
└─ scripts/sync-content.sh   copies src/data JSON into the bundle; fails if counts or IDs change
```

- **One source of content:** the web repo's JSON, copied in at build time and never hand-edited in Swift.
- **Progress moves from `localStorage` to SwiftData plus CloudKit.** That gives cross-device sync with no new server. Importing an existing web export (the JSON shape in `src/data/progress.ts`) is a one-time convenience.
- **AI goes through the existing gateway endpoints:**
  - `/api/drill`, `/api/session`, `/api/interview`, `/api/plan` and `/api/plan/next`
  - Chat through `/coach-api/coach`

  The app only needs a base URL. The hosted gateway's access gate needs a decision for native clients (section 7).

- **Voice:**
  - Phase 2 uses on-device speech recognition plus the existing spoken-reply path (`/api/voice`, otherwise the system voice). That already matches the web fallback.
  - Live GPT voice needs WebRTC or a WebSocket client, which means a new dependency. It's a separate decision in phase 4.
- **No third-party packages** unless a phase proves it needs one (Inter is bundled as a font file, OFL).

## 5. Phases

Each phase ends with its checks green and a short evidence note in `Apple/STATUS.md`: what changed, what passed, screenshots, and what's unverified.

| #   | Phase                                                                                                                                      | Done when                                                                                         |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------- |
| 0   | Foundation: Xcode project with all destinations, design tokens, Inter, `sync-content.sh`, ContentStore, CI-style `scripts/check.sh`        | the app builds for iOS, iPadOS, macOS and visionOS; all 2,104 questions load; content test passes |
| 1   | Questions on iPhone, then adapted for iPad and Mac: lists, search, filters, tiers ("Always asked" / "Usually asked"), detail, study states | relevance and matching parity tests pass; scroll metric baseline set; screenshot matrix is clean  |
| 2   | Drill with voice and text, scoring through the gateway, offline fallback, drafts                                                           | drill parity and persistence tests pass; kill-and-relaunch test passes                            |
| 3   | Progress (landing), placement test and plan, CloudKit sync                                                                                 | readiness, focus and plan parity tests pass; two-simulator sync test passes                       |
| 4   | AI Coach: Chat, Study sessions, Mock interviews and debrief; live voice decision                                                           | full mock runs end to end on iPhone, iPad and Mac                                                 |
| 5   | Vision Pro polish, Watch companion, widgets; Resume Builder, Networking and Books decision                                                 | Watch and widgets show real next steps; module decision recorded                                  |
| 6   | Release: Instruments pass on device, VoiceOver pass, App Store metadata, TestFlight                                                        | device evidence recorded; TestFlight build installed (needs the Apple account, section 7)         |

Screenshot matrix: iPhone 17e (smallest) and iPhone 18 Pro Max; iPad mini and iPad Pro 13-inch; Mac at 1280×800 and full screen; Vision Pro default window. Each in light and dark, at default text size and AX5.

## 6. Running it solo

The working loop for an agent on each screen:

1. Read the React component and its tests.
2. Write the Swift logic port and its parity test.
3. Build the SwiftUI view.
4. Run `scripts/check.sh`.
5. Capture the screenshot matrix and review it against section 2.
6. Commit to the feature branch and update `Apple/STATUS.md`.

The agent stops and asks only when it hits one of the decisions in section 7, a blocked check, or a change that would touch the web app or locked content.

Rules for an unattended run (from `CLAUDE.md` and memory):

- Work on branch `apple-native` only. Commit locally after each green phase step.
- Never push, never merge into `career-workspace-release`, never deploy. A push to that branch deploys Render.
- Never stop the user's processes or use ports 18895, 18896 or 4195. Test against a local gateway on spare ports, passing all four port flags.
- Leave the `ios-simulator-html-d148c5` worktree alone. It has uncommitted mobile work.
- Subagents: Opus 5.5 at high effort, with non-overlapping file ownership. The main thread integrates and verifies.

## 7. Workspace readiness (checked 2026-10-14)

| Item                                                                  | State                                | Needed for solo run                                                                                                           |
| --------------------------------------------------------------------- | ------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------- |
| Xcode 27.0, Swift 6.4, macOS 27.0.1                                   | ✅ installed                         | none                                                                                                                          |
| iOS 27 simulators (iPhone 17e … 18 Pro Max, iPad mini … iPad Pro 13") | ✅ available                         | none                                                                                                                          |
| macOS destination                                                     | ✅ native                            | none                                                                                                                          |
| visionOS and watchOS simulator runtimes                               | ❌ not installed                     | download in Xcode › Settings › Components (several GB each)                                                                   |
| Disk space                                                            | ⚠️ 21 GB free (95% full)             | free about 30 GB first; runtimes, DerivedData and test results will fill the rest                                             |
| Xcode MCP bridge (`xcrun mcpbridge`)                                  | ✅ present, ❌ not connected         | register it with Claude Code (below), then open the project in Xcode and allow the connection                                 |
| Claude in Xcode                                                       | ❓ not checked                       | Xcode › Settings › Intelligence                                                                                               |
| Code signing                                                          | ❌ no identities                     | simulators and Mac "Sign to Run Locally" work without one; real devices, CloudKit and TestFlight need an Apple Developer team |
| Claude Code permissions                                               | ⚠️ only `WebSearch` allowed          | without an allowlist for `xcodebuild`, `xcrun simctl` and `swift`, every build prompts                                        |
| node 22, uv, gh                                                       | ✅                                   | local gateway for AI tests                                                                                                    |
| Project instructions                                                  | ⚠️ `PRODUCT.md` says `Platform: web` | update when phase 0 lands                                                                                                     |

Commands to connect Xcode (run once):

```bash
claude mcp add --transport stdio xcode -- xcrun mcpbridge
```

## 8. Decisions needed before an unattended run

1. **Apple Developer team:** is there one? CloudKit sync, devices and TestFlight depend on it. Without one, phases 0–2 still run on simulators and the Mac.
2. **Gateway access for native clients:** the hosted gateway sits behind a shared login. Choose one: per-user accounts, an app token, or a local gateway only during development.
3. **Commits:** OK to commit locally on `apple-native` without asking each time? Pushing stays off.
4. **Permissions:** OK to add an allowlist to `.claude/settings.local.json` for `xcodebuild`, `xcrun simctl`, `swift` and `scripts/check.sh`?
5. **Live voice:** add a WebRTC dependency for GPT-Live in phase 4, or ship with on-device speech plus spoken replies?
6. **Resume Builder, Networking and Books:** native rebuild, hosted web view, or leave them out of v1?
7. **Apple TV:** confirm it's excluded.
