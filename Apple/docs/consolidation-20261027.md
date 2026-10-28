# One native app: meeting consolidation, 2026-10-27

## Project to use

Branch `apple-native`, worktree `wall-street-prep-ios-port-af67db`, project
`Apple/WSPPrep.xcodeproj`, scheme `WSPPrep`. One shared SwiftUI app for iPhone,
iPad and Mac; the widget is an extension, not a competing version.

## Preservation and audit

Inspected all 178 local and saved remote branch references and every registered
worktree for modified or untracked files under `Apple/`. No uncommitted native
files were found before integration. Unrelated web changes in other worktrees
were not edited, staged or committed. No branches or worktrees were deleted.

Before integration, saved and verified `output/apple/meeting-20261028/before-consolidation.bundle`.
It contains 221 refs, complete reachable history, and no prerequisite commits.
This is a local recovery copy, not an external/cloud backup. It does not contain
uncommitted or ignored files from other worktrees.

The existing `output/apple/old-port-uncommitted-coach-edits.patch` remains intact,
with an identical tracked copy at `Apple/Archive/Coach-experiment-20261022.patch`.
SHA-256: `8f0ba575bf4d6d5d724b90b8f16f12704d1bc69aecefc82168ab7019ea7da5ee`.
It is an older Coach experiment, not a replacement for the later Coach redesign.

## Reconciliation

| Work | Integration decision |
| --- | --- |
| `apple-logic-port`, all 20 `apple/*` feature branches, iPad sidebar branch | Already ancestors of `apple-native` before this consolidation; retain their current integrated implementations. |
| `claude/product-knowledge-gaps-147973` | Only native delta is `fccad809`: remove two trailing blank lines. Apply those exact native changes without importing unrelated web work. |
| `wt/claude/project-thread-xino21`, `origin/claude/project-thread-xino21`, `native/bitip`, `native/breakit` | Merge the most complete saved test branch (`wt/claude/project-thread-xino21`), which contains the others. Preserve all 16 Break-it test files byte-for-byte in `Apple/Archive/BreakIt-20261016/`, with their original `web-reference/` evidence. These historical tests reference retired screens and older design rules; they are not added to today's executable test targets or claimed passing. No current product-source files replaced by this merge. |
| `urltest` (`93235a11`) | Equivalent URL-registration patch already integrated as `de675e7b`. Keep the current `wallstreetprep` URL scheme. |
| `clemente/pbxproj-edit`, `clemente/wip-20261016-2054` | Historical Xcode-save snapshots. Current project has the synchronized groups, iOS-only widget platform filters, privacy/network/file settings and widget runpaths; Xcode-save integration is `ff6e921e`. Preserve snapshots in their original refs and the bundle; do not replace the current project with an older one. |
| `wt/claude/project-thread-ank6sy` | Native product/design context and token-document test already present in the current files. Preserve newer design decisions. |
| `wt/claude/native-home-explore-ghcewh` (`bcd93448`) | Hides decorative weekday labels in the retired `PracticeView`. Current `HomeCards.swift` exposes each day's full accessibility label with children ignored. Preserve the old ref; do not resurrect the retired screen. |
| `wt/claude/question-sheet` (`b0edaac7`) | Alternative October 16 question-navigation experiment, not current navigation. Retain the newer integrated October 20 question-page fixes (`5cf4fb08`) and current routing; preserve the experiment in its original ref and the bundle. |
| Saved Coach patch | Preserve byte-for-byte. The current October 23 Coach drawer and composer supersede the older experiment. |

Preservation does not mean enabling conflicting historical UI variants at once.
The runnable app keeps the latest integrated behavior; alternatives remain recoverable.

## Verification

Build/test evidence belongs in `output/apple/meeting-20261028/`.
Dedicated simulator: `Wall Street Prep Meeting Demo`, iPhone 17e, iOS 27.0,
UDID `E362E3BB-F4AC-4BB1-B91D-6FAF2985BDC0`.

| Check | Result |
| --- | --- |
| Initial iPhone app compilation and unit suite | 967 tests in 151 suites passed; `iPhone.log`. |
| Initial launch smoke test | Failed because the old harness did not complete first-run onboarding; preserved in `iPhone.xcresult`. |
| Corrected iPhone launch smoke test | Passed: first-run setup, Home, Questions, All, open question, Reveal answer available; `iPhone-launch-final.log` and `.xcresult`. |
| Phone rendering | Reviewed the actual 390 × 844 simulator question-bank screenshot exported under `iPhone-verified-evidence/`. This is simulator evidence, not a real-device check. |
| Final iPhone build after shared-source compatibility fixes | `BUILD SUCCEEDED`, `iPhone-final-build.log`. |
| Mac compatibility | Xcode Run exposed two pre-existing compile failures: iOS-only list spacing in Resume Review and the shared Temporary chat toolbar item inside an iOS-only file. Guarded only the spacing and moved the toolbar item unchanged into shared `ChatActions.swift`; Xcode then built and ran the Mac app. Stopped that run when the owner clarified the iPhone must be displayed. |
| Mobile launch and visible window | Explicitly selected `Wall Street Prep Meeting Demo` in Xcode and pressed Run. Installed the verified mobile build on that simulator, relaunched without the debugger, entered the app with Let’s go, and visually reviewed Home in Device Hub's standalone compact iPhone window. Left the mobile app open there. Screenshot: `mobile-home-open.png`. |
| Preservation | All 16 archived Swift file blobs match the original branch hashes; saved Coach patch copies compare identical; no original source files, refs or worktrees deleted. |
| Diff | Source/merged-file whitespace check passes, excluding the byte-preserved Coach patch: its original diff-context lines intentionally retain whitespace. No web application source changed. |

Existing compiler warnings remain (actor isolation, closure environment entries
and a deprecated Text operation). The historical Break-it suite was preserved,
not ported or run. Live AI/voice, real-device signing, dark mode, enlarged text,
accessibility and the full iPad/Mac matrix were not revalidated in this consolidation.
