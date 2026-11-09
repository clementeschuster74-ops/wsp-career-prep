# Native app status

> Historical: this is the 2026-10-14 phase 0 snapshot. For the app as it stands, the code and `FEATURES.md` (each row built or still planned) are the current record; `docs/consolidation-20261027.md` covers the later merge.

Updated 2026-10-14. Worktree: `wsp-swiftui-native-3cf977`, branch `apple-native`.

## Outcome

First real Xcode runs pass on macOS and the iPhone 17e simulator (unit and UI tests), and the app
launches on iPad Pro 13. The full `check.sh` matrix has not completed: host load and free disk keep
crossing its gate. Phase 1 is **not implemented**.

## Scope confirmed by the owner

- iOS, iPadOS and macOS only. No Developer team; simulator signing and Mac Sign to Run Locally.
- CloudKit and AI through a local gateway come later. No live voice, Resume Builder, Networking,
  Books, Apple TV, visionOS or watchOS work in this session.
- Local commits on `apple-native` only; never push/deploy or change `career-workspace-release`.
- Do not use ports 18895/18896/4195, the `ios-simulator-html-d148c5` worktree, or other sessions'
  processes/simulators.
- Requested Opus 5.5 high subagents are unavailable in this Codex runtime; no substitute spawned.
- Questions behavior comes from `Apple/docs/questions-spec.md`, not a fresh React UI port.

## Evidence

| Item | Result | Evidence / limit |
|---|---|---|
| Existing foundation | Present | `2edd802`: Catalog, content export, tokens, Inter, shell, Xcode targets. Earlier passing builds/tests are owner-reported; not rerun here. |
| Feature/spec draft | Present | `dfedb16`. Feature map remains a draft; all statuses must reflect actual verification. |
| `scripts/check.sh` | Added | Python stdlib runner; serial Mac + four iOS/iPad matrix destinations; one build job; all scheme test targets; timestamped logs/xcresults under ignored `output/apple`. |
| Runner safety | Passed | `python3 -m unittest discover -s Apple/scripts -p test_check.py -v`: 4 tests, 2026-10-14. Wrong branch, overload/low disk, missing/ambiguous devices, and failed-run cleanup ownership. No real simulator operations in these tests. |
| Shell syntax | Passed | `sh -n Apple/scripts/check.sh`. |
| macOS build + tests (2026-10-14 18:14) | Passed | `xcodebuild test`, platform=macOS, Xcode 27.0 (27A266a): ContentTests + TokenTests (4 tests) and `LaunchTests` pass. First run failed only because `Apple/UITests` was empty (no test executable); `LaunchTests` fixes that. |
| iPhone 17e build + tests (18:17) | Passed | Same command on "WSPPrep iPhone 17e", iOS 27.0: 4 unit tests and `LaunchTests` pass, so content loads in the simulator. |
| iPad Pro 13 launch (18:16) | Launches, not tested | Installed and launched on "WSPPrep iPad Pro 13"; screenshot shows the chapter list. No test run. |
| Screenshots (18:15) | Captured | iPhone light/dark, iPad light, Mac window; posted to the project thread. Shell only: chapter list with counts. |
| Full `check.sh` matrix (2026-10-14 20:05, `8bed9ce` + phase 1a) | Passed | macOS, iPhone 17e, iPhone 18 Pro Max, iPad mini, iPad Pro 13: 33 Swift tests (11 suites, 19–28 s) and `LaunchTests` on each. Logs in `output/apple/20261014-200507-709801/`. The runner now waits up to 15 min between legs for its own simulator's load spike and disk release. |
| Phase 1a logic ports (`7886707`) | Passed | Relevance, matching, questionMeta, questionOrder, normalize/search, lastScore parity tests against web goldens. One test decode fix (`48b749e`). The order test over 5,040 sorts takes 4–5 s. |
| Sandbox and privacy settings | Built, entitlements checked | Network client, audio input, user-selected files read-write; microphone and speech usage strings. Verified with `codesign -d --entitlements` and the built Info.plist; Mac and iPhone 17e tests pass after. No network or microphone code exists yet to exercise them. |
| Actual native gate (earlier) | Blocked before Xcode/simctl | `Apple/scripts/check.sh` exited 1: load 749.4 on 10 CPUs, 7.7 GiB free. Initial `uptime` was 803.02 / 843.67 / 816.79. |
| Screenshots, accessibility audit, scroll baseline | Not captured/run | No simulator was started. No phase 1 UI exists yet. |
| Xcode / attached simulator panel | Working | Xcode bridge connected (`xcrun mcpbridge`); simulator panel attached to WSPPrep iPhone 17e with the app running. |
| Interrupted logic-port worktree | Inspected, clean | `wf_6ae1fae8-fae-1`, `apple-logic-port`, `2edd802`; no uncommitted changes to recover. |
| Feature map coverage spot check | Partial | 58 non-test TSX components; 55 named in FEATURES. `AnswerText.tsx` and `YourList.tsx` are covered by Questions spec sections 1.1/3/5; `shared/LiveVoice.tsx` is an out-of-scope adapter covered by live-voice rows. File-reference coverage is not behavioral completeness. |
| App icon | Still pending | Existing 1024 image is an upscale per owner; genuine 1024 master not created or verified. |

## Running the gate

From this worktree: `Apple/scripts/check.sh`. It refuses any branch other than `apple-native`,
load above twice the logical CPU count, or less than 10 GiB free (a conservative operational
headroom check, not a guarantee of sufficient space for the whole matrix). It rechecks capacity
before each destination. It discovers the four existing `WSPPrep …` devices only as type/runtime
references, creates a new empty simulator for each run, and removes only that newly created
simulator afterward. No existing simulator is booted, shut down, cloned, erased or deleted.
One simulator runs at a time. visionOS/watchOS are deliberately excluded.

`xcodebuild test` builds the app and runs all tests selected in the shared WSPPrep scheme.
The runner's Xcode command and full matrix still need a real run on a healthy host.
Existing content tests read source files using `#filePath`; verify simulator access during that run.

## Next steps

1. Once host load subsides and disk headroom is available, run the gate and resolve any actual
   build/test failures. Other sessions must manage their own processes; no cleanup is authorized
   by this native-app task. Open the native Xcode project and attach the simulator panel through
   an available UI integration before claiming the user can watch it.
2. Finish the feature-map behavioral completeness review and replace the upscaled icon master.
3. Phase 1's first implementation step: port relevance, matching, questionMeta, questionOrder,
   normalization/search and lastScore to `Shared/Logic`, with Swift Testing parity inputs and
   web-generated goldens. Then SwiftData, Questions UI, and the full verification matrix.

Do not label phase 0 or 1 complete based on the runner's mocked safety tests.
