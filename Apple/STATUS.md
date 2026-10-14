# Native app status

Updated 2026-10-14. Worktree: `wsp-swiftui-native-3cf977`, branch `apple-native`.

## Outcome

Foundation verification runner added and its safety behavior tested. Phase 0 is **not closed**;
phase 1 is **not implemented**. Native verification is blocked by host capacity.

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
| Actual native gate | Blocked before Xcode/simctl | `Apple/scripts/check.sh` exited 1: load 749.4 on 10 CPUs, 7.7 GiB free. Initial `uptime` was 803.02 / 843.67 / 816.79. |
| Swift build, unit/UI tests | Not run this session | No fresh app validation claimed. `Apple/UITests` currently has no tests. |
| Screenshots, accessibility audit, scroll baseline | Not captured/run | No simulator was started. No phase 1 UI exists yet. |
| Xcode / attached simulator panel | Unverified | Xcode MCP bridge tools are not exposed to this Codex session. No launch attempted during overload. |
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
