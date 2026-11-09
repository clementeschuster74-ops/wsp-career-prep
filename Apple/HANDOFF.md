# Handoff: native app, phases 0–1

Current consolidation: [2026-10-27 branch and file audit](docs/consolidation-20261027.md).
The phase notes below are historical, not the current app's feature status.

Where the native SwiftUI app stands and how to resume it. The plan is `docs/swiftui-plan.md`; the
web app in `src/` is the spec.

## Read first

`docs/swiftui-plan.md`, `CLAUDE.md`, `Apple/PRODUCT.md` and `Apple/DESIGN.md` (the native app's
Impeccable context), `PRODUCT.md`, `DESIGN.md`, `docs/CURRENT_STATE.md`,
`docs/SYSTEM_DESIGN_PRINCIPLES.md`, `Apple/FEATURES.md`, `Apple/docs/questions-spec.md` (the
phase 1 spec; it replaces reading the React Questions code).

## Decisions made by the owner (2026-10-14)

| Question | Answer |
|---|---|
| Apple Developer team | None. Simulators plus Mac "Sign to Run Locally"; CloudKit later. Run Xcode and the iOS Simulator locally, with the simulator panel attached so the owner can watch. |
| Gateway access for native clients | A local gateway on spare ports during development (never 18895, 18896, 4195). Phases 0–1 need no AI. |
| Commits | Commit locally after each green step. |
| Permissions | Build-tool allowlist (`xcodebuild`, `xcrun simctl`, `swift`, `Apple/scripts/check.sh`) and the Xcode MCP bridge (`claude mcp add --transport stdio xcode -- xcrun mcpbridge`) are approved; re-add them on a new machine. Research and online access are allowed. |
| Platforms this round | iOS, iPadOS and macOS. visionOS and watchOS wait until about 30 GB is freed and their runtimes are installed. |
| Out of scope this round | Live voice, Resume Builder, Networking, Books, Apple TV (still listed in FEATURES.md). |
| Subagents | Opus 5.5 at high effort, non-overlapping files. Agents that build use their own git worktree: a shared tree breaks each other's compiles. |

Repo rules that bite most often: the 1,852 questions, IDs and classifications are locked; app AI
is DeepSeek only behind the gateway, never Anthropic; visible text says "Wall Street Prep", never
the abbreviation; no third-party packages, fake data or stubs.

## Done

- **Phase 0 foundation** (`2edd802`):
  - `Apple/WSPPrep.xcodeproj`: one multiplatform target plus unit and UI test targets, with
    file-system-synchronized groups (`App`, `Shared`, `Features`, `Platform`, `Tests`, `UITests`).
  - The "Sync content" build phase runs `Apple/scripts/sync-content.sh`, which checks
    `src/data/manifest.json` and calls `export-content.mjs`. That script reuses the web's
    `scripts/question-data.mjs` and `src/data/curriculum.ts` to write `content.json` (1,852
    questions, 107 lessons, tiers, concepts) and fails if counts or IDs differ. It needs node 22.
  - The model is `Catalog` (not `Content`, which clashes with `ViewModifier.Content`).
    `actor ContentStore` decodes it in about 90 ms in a Debug build.
  - `Tokens.swift` mirrors `src/index.css` light and dark, `Typography.swift` bundles Inter
    (`InterVariable` PostScript names, OFL), and `Motion.swift` names the springs (no overshoot;
    crossfade under Reduce Motion).
  - `ContentTests` and `TokenTests` pass on macOS, and the app builds for the iOS Simulator.
- **Web icons** (`Apple/scripts/make-symbols.py`): the Lucide and Phosphor icons no SF Symbol
  matches are custom symbols in `Assets.xcassets/Lucide` and `/Phosphor`, generated from the web's
  pinned icon packages; never hand-edit them. Use `Image(icon: "lucide.save")`. Their licenses ship
  in `Apple/App/THIRD_PARTY_NOTICES.md`. The Mac icon sizes (`AppIcon-mac-*.png`) are
  `AppIcon.png` on Apple's macOS grid (824 pt rounded square in 1024).
- **`dfedb16`**: `Apple/FEATURES.md` is a draft; its completeness pass was stopped, so re-check it
  against `src/components/`. `Apple/docs/questions-spec.md` is the Questions spec.
- **Simulators**: "WSPPrep iPhone 17e", "WSPPrep iPhone 18 Pro Max", "WSPPrep iPad mini" and
  "WSPPrep iPad Pro 13" were created for the screenshot matrix (local to this Mac).

## Still to do for phase 0

- `Apple/scripts/check.sh`: builds every available destination and runs all tests.
- `Apple/STATUS.md`: evidence per check.
- `PRODUCT.md`'s `Platform: web` line, once phase 0 lands.
- The app icon is upscaled from `public/icon-512.png`; it needs a 1024 px master.

## Phase 1 plan (Questions)

1. Port relevance, matching, questionMeta, questionOrder, normalize/search and lastScore to
   `Apple/Shared/Logic`, with Swift Testing parity tests. Use the same inputs and outputs as
   `src/**/*.test.ts`, and goldens generated from the web code where no test exists (spec §11).
   Roles are plain Strings; use `Sequence.stableSorted` wherever the web sorts; `normalize` needs
   JavaScript's ASCII `\b`.
2. Add SwiftData persistence (CloudKit-ready: optional or defaulted properties, no unique
   constraints) for stars, Mastered/Weak tags (mutually exclusive), notes, My questions, Sets and
   the activity log. Keep the field rules and the web backup format from spec §1.5.
3. Build the iPhone-first UI:
   - a tab bar with Questions, Search (tab role `.search`) and More (role, depth, appearance)
   - Your list / All / Mine / Sets with role tiers
   - search, and filters and sort in a sheet
   - marks through swipe actions and context menus, with the context-menu preview as the
     answer peek
   - question detail with answer reveal, key points, notes, wordings and Previous/Next, reached
     through a zoom transition from the row
   - haptics on marks and reveal
   Then adapt it for iPad (`NavigationSplitView`) and Mac (sidebar, ⌘K, menu commands and
   keyboard shortcuts).
4. Checks: the content test, a scroll baseline with `XCTOSSignpostMetric`,
   `performAccessibilityAudit` with no failures, and the screenshot matrix: iPhone 17e,
   iPhone 18 Pro Max, iPad mini, iPad Pro 13 and Mac at 1280×800; light and dark; default text
   size and AX5. Drive themes with launch arguments and capture screenshots as XCTest
   attachments.

Report a problem, Ask Coach and the drill need networking or the Coach, so they wait for phases
2 and 4. Don't show controls that don't work yet.

## Pitfalls seen

- Other sessions boot many simulators; the load average reached about 900 and slowed tests about
  100×. Check `uptime` before heavy runs, and never stop simulators you didn't start.
- `simctl launch` can hang while a new simulator finishes its first boot; wait and retry.
- Only about 21 GB of disk is free. Keep DerivedData under `Apple/build/` (git-ignored) and delete
  it when space runs low.

## References

- Animation techniques only (never copy its demo views):
  https://github.com/amosgyamfi/open-swiftui-animations (`AIThinkingAnimations/Thinking.swift`,
  PhaseAnimator, KeyframeAnimator, symbol effects).
- Inter 4.1: https://github.com/rsms/inter (the license is bundled as `Apple/App/Fonts/Inter-OFL.txt`).
- Apple: Human Interface Guidelines, SwiftUI (`PhaseAnimator`, `NavigationSplitView`),
  SwiftData, Speech, `XCTOSSignpostMetric`, `performAccessibilityAudit`; WCAG 2.2.

## Resume prompt

> Resume the native SwiftUI app on branch `apple-native`. Read `Apple/HANDOFF.md` and everything
> it lists under "Read first", then finish phase 0 (`check.sh`, `STATUS.md`) and build phase 1
> following its plan. Commit after each green step. Never push to or deploy from the web app's
> repo (`clementeschuster74-ops/wsp-career-prep`, where every push to `career-workspace-release`
> deploys Render). Never touch ports 18895, 18896 or 4195, or processes you didn't start. Final
> report, outcome first: a table of what was built, checked and left unverified; screenshots; the
> commit list; the next phase's first step.
