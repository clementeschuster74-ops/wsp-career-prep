# Project prompts

Run these one at a time, as new threads in the project, in order. Start every prompt with the
shared header below.

## Project fields

- **Name:** Wall Street Prep native app
- **Goal:** Ship the native SwiftUI app for Wall Street Prep Interview Prep on iPhone, iPad and
  Mac, phase by phase per docs/swiftui-plan.md, with every web feature tracked in
  Apple/FEATURES.md and none dropped. Repo: cs4652-cl/wall-street-prep-native-app, branch
  apple-native.
- **Context:** Apple/HANDOFF.md, docs/swiftui-plan.md, Apple/FEATURES.md,
  Apple/docs/questions-spec.md, CLAUDE.md, PRODUCT.md, DESIGN.md, docs/CURRENT_STATE.md.

## Shared header

```
Repo: cs4652-cl/wall-street-prep-native-app, branch apple-native (clone it if it isn't local). Read Apple/HANDOFF.md and everything under its "Read first" before you write code. Commit locally after each green step and push only to that repo. Never push to or deploy from clementeschuster74-ops/wsp-career-prep. Never touch ports 18895, 18896 or 4195, or simulators and processes you didn't start. No third-party packages, fake data or stubs; say "Wall Street Prep", never "WSP". Final report, outcome first: a table of what was built, checked and left unverified; screenshots; the commit list; the next step.
```

## 1. Machine setup (one time)

```
Set up this Mac for the project: add an allowlist to .claude/settings.local.json for xcodebuild, xcrun simctl, swift and Apple/scripts/check.sh. Register the Xcode bridge with `claude mcp add --transport stdio xcode -- xcrun mcpbridge`. Create simulators named "WSPPrep iPhone 17e", "WSPPrep iPhone 18 Pro Max", "WSPPrep iPad mini" and "WSPPrep iPad Pro 13" on iOS 27 if they're missing. Report free disk space, and whether the visionOS and watchOS runtimes are installed.
```

## 2. Finish phase 0

```
Finish phase 0. Write Apple/scripts/check.sh: it builds every available destination (iOS Simulator, iPad, macOS, and visionOS when its runtime exists) and runs all unit and UI tests. Write Apple/STATUS.md with evidence for each phase 0 check. Update PRODUCT.md's Platform line to include Apple. Re-check Apple/FEATURES.md against every file in src/components/, src/data/nav.ts, PRODUCT.md and docs/CURRENT_STATE.md, and add any missing rows.
```

## 3. Phase 1a: logic ports

```
Port relevance, matching, questionMeta, questionOrder, normalize/search and lastScore to Apple/Shared/Logic. Write Swift Testing parity tests in Apple/Tests with the same inputs and outputs as src/**/*.test.ts. Where no web test exists, generate goldens from the web code with the main checkout's vitest (spec §11 of Apple/docs/questions-spec.md). Run check.sh on macOS.
```

## 4. Phase 1b: persistence

```
Add SwiftData persistence, ready for CloudKit later, for stars, Mastered/Weak tags (mutually exclusive), notes, My questions, Sets and the activity log, following Apple/docs/questions-spec.md §1.5. Store role, depth and theme as settings. Keep the web backup format importable. Add tests for toggleTag, setNote, saving and deleting own questions (deleting cascades), and sets.
```

## 5. Phase 1c: Questions on iPhone

```
Build the Questions surface for iPhone first, from Apple/docs/questions-spec.md:
- Your list / All / Mine / Sets, with role tiers
- search, and filters and sort in a sheet
- marks through swipe actions and context menus, with the answer as a context-menu peek
- question detail with answer reveal, key points, notes, wordings and Previous/Next
- a zoom transition from row to detail
- haptics
Use the Impeccable critique, adapt and polish skills. Screenshot on the WSPPrep iPhone 17e and check against DESIGN.md.
```

## 6. Phase 1d: iPad and Mac

```
Adapt Questions for iPad (NavigationSplitView: sidebar, list, detail) and Mac (sidebar, ⌘K search, menu commands, and the ← → Space Esc shortcuts). Check the iPad mini, the iPad Pro 13 and a 1280×800 Mac window.
```

## 7. Phase 1e: verification

```
Add the UI tests:
- a scroll-performance baseline with XCTOSSignpostMetric on the full bank
- performAccessibilityAudit with no failures
- a screenshot matrix: iPhone 17e, iPhone 18 Pro Max, iPad mini, iPad Pro 13 and Mac at 1280×800, each in light and dark, at default text size and AX5
Fix what you find, mark the verified rows in FEATURES.md, and update STATUS.md.
```

## 8. Phase 2: drill

```
Phase 2: drill with voice (on-device speech) and text, scoring through /api/drill on a local gateway on spare ports (pass all four port flags), the offline rule-based fallback, drafts, and Report a problem. Port the parity tests from drill.test.ts and the DrillPanel tests. Pass a kill-and-relaunch test.
```

## 9. Phase 3: Progress

```
Phase 3: Progress landing (practice grid, next step, This week, level, trends, weak spots), placement test and study plan (/api/plan, /api/plan/next), welcome and onboarding, and progress export/import/reset. Port the readiness, focus, nextStep, placement and plan parity tests. CloudKit only if a developer team exists; otherwise note it as blocked.
```

## 10. Phase 4: AI Coach

```
Phase 4: AI Coach with Chat (/coach-api/coach), Study sessions (/api/session) and Mock interviews (/api/interview) with the debrief. Use the shared bottom composer and native speech in and out. Ask me the live-voice decision (plan §8 item 5) before adding WebRTC.
```

## 11. Phase 5: other devices and modules

```
Phase 5: Vision Pro window, Watch companion, and widgets showing the real streak and next step. Ask me the Resume Builder, Networking and Books decision (plan §8 item 6). Needs the visionOS and watchOS runtimes; stop and ask if they're missing.
```

## 12. Phase 6: release

```
Phase 6: an Instruments pass and a VoiceOver pass, App Store metadata, and TestFlight. List everything that needs my Apple Developer account or a real device and mark it unverified until done.
```

## 13. Reviews (after any phase)

```
Run an adversarial review of the latest phase. Check parity with the web for the same inputs, that FEATURES.md has no dropped features, DESIGN.md fidelity in light and dark, Dynamic Type at AX5, and accessibility. Fix confirmed issues, then rerun check.sh.
```
