# Coach integration adversarial review

## Status

Updated integration review completed for the initial Coach implementation; the final user-directed information architecture consolidation is reflected in native Figma and reviewed against the updated source/screenshots. Baseline observations below are historical, not acceptance of later UI changes. Original Mock Interviews remain the priority.

Method: independent reviewer within the parent’s supervised team. Impeccable critique’s recursive dual-assessor recipe is not used because this child was explicitly instructed not to delegate recursively. No application files modified. Questions skipped: product direction and implementation are already authorized by the user; parent owns outstanding design decisions.

## Baseline evidence and constraints

- Source inspected: `src/App.tsx`, `src/components/sidebar/Sidebar.tsx`, `src/components/resume/ResumeBuilder.tsx`, `src/lib/router.ts`, `src/lib/routes.ts`, `src/lib/speech.ts`, `src/components/mock/InterviewRunner.tsx`, `src/lib/interviewAI.ts`, `src/lib/sessionAI.ts`, `src/data/progress.ts`, `resume-builder/server.py`, `resume-builder/embedded.mjs`.
- Existing source directory is not a Git checkout. Concurrent source edits are preserved.
- Original iframe Resume Builder stays mounted after first visit; hiding it preserves editing state.
- Original `InterviewRunner` invokes `hushAll()` on unmount and the speech hook aborts its recognizer on cleanup. Preserve that behavior.
- Current `question-progress` localStorage key holds original question marks, drills, sessions, conversations and mocks. Theme uses `theme`.
- Existing Figma baseline is file `fN4MJtZkng1SjjqL1kOhQf`, 51 reviewed native frames/overlays. Do not recreate unrelated screens.
- New baseline browser inspection was attempted at `http://127.0.0.1:18897/WSP%20Interview%20Prep.html#/mock-interviews`; Chrome reported `ERR_BLOCKED_BY_CLIENT`. The in-app browser provider had become unavailable. No security protections changed. Visual baseline evidence from the prior completed pass remains available, but it is not new-build acceptance.

## Integration risks to verify on the actual new build

These are concrete architectural risks, not asserted regressions.

| Priority | Risk / source evidence | Smallest appropriate safeguard / check |
| --- | --- | --- |
| P1 | A hidden, retained Coach iframe can continue microphone capture, playback, WebSocket and pending responses offscreen. Resume’s retention pattern is inappropriate without active-state handling. | Send explicit visibility/suspend message and stop audio/stream on exit, or unmount Coach while persisting conversation/draft. Verify rapid Coach → Question Bank → Coach and pagehide. |
| P1 | A second WSP app may use the same `question-progress` schema/key on the shared origin. | Namespace Coach storage; preserve existing interview/resume keys and origin. Compare keys/schema before serving it. |
| P1 | Existing gateway forwards all `/api/*` to Resume backend18895. Original `/api/interview`, `/api/session`, `/api/drill` are absent there; clients deliberately use fallback replies/scoring. New Coach APIs must not capture Resume APIs or pretend to repair original LLM paths. | Explicit namespaced API dispatch for Coach. Keep mock fallback behavior and report original AI boundary truthfully. |
| P2 | Existing Page key `coaching` means Study Sessions at `/sessions`. Reusing it for Coach breaks links and lesson history. | Separate Coach page key and route; exercise existing direct URLs and browser Back/Forward. |
| P2 | Parent and embedded app each own theme, navigation and focus. Duplicated sidebars or a stale dark/light view create discontinuity. | Parent owns global navigation/theme; authenticated source+origin checked bridge applies theme and focus without altering saved draft. |
| P2 | Child-only dialogs or voice controls may trap keyboard focus or obscure global navigation. | Tab through entry, composer, send/voice, close and sidebar; verify visible focus and Escape behavior where supported. |
| P2 | Reconnect or retry can generate multiple streams/handlers after a late ready event. | Bound pending request/session by attempt identity; ignore stale messages, cancel prior work, keep draft. |

## Original bounded updated-build acceptance plan (completed by the split evidence method below)

- Inspect new Mock landing/start control and six-item sidebar at 1440 × 900, light and dark.
- Exercise existing question detail/answer/back, study lesson/back, Report Card, Resume library/editor/back without modifying personal records.
- Exercise Coach text composer, loading, response/error recovery, draft preservation, new-session behavior and return navigation using synthetic text only.
- Exercise voice availability/blocked/recovery and navigation cleanup; no microphone permission escalation or actual private audio upload.
- Inspect keyboard entry and dialog focus, reduced-motion behavior, long message wrapping and scroll ownership.
- Run one deterministic detector pass after final changed sources exist, then one confirmation pass for concrete fixes.
- Update native Figma Coach states and changed shared components only after parent supplies final UI/assets. Visually inspect new frames and exercise important prototype flows. Record exact limits separately from tested outcomes.

## Exact Coach source follow-up

Source confirmed by parent: `/Users/xebecd.joyboyshanks/.codex/worktrees/4ae7/WSP - HTML`, handoff commit `e99e7d79`. No source-local AGENTS.md exists at its root.

- Storage collision concern is reduced by exact readback: Coach DB `wspCoach.v1`, drafts `wspCoachDrafts.v1`, review state `questionBankReviewState.v2`, theme `questionBankTheme.v1`, Paper LBO `wspPaperLbo.v1`. These differ from existing interview `question-progress`/`theme`; no collision was observed in inspected constants.
- `CoachProvider.tsx` cleanup at lines 865–918 stops text transport attempts, clears bookkeeping, aborts title requests and unsubscribes store callbacks.
- `useCoachVoiceSession.ts` unmount at line 1184 calls `releaseResources()`: increments epoch, clears timers, ends live transport, interrupts playback, stops microphone and closes player. These React cleanup hooks are not sufficient evidence for iframe removal: parent controlled testing found the microphone track ended but the retained mocked WebSocket did not close. The integrated adapter now explicitly invokes the original voice-exit and text-stop controls during pagehide; the parent independently reran the real outer-route controlled test and confirmed both track ended and socket closed. CSS hiding alone does not invoke either transition.
- Parent expanded scope to eight destinations: original five plus Coach, Books and Practice tools. Books designs will use synthetic body copy only; actual proprietary text is not uploaded to Figma.
- Parent reports a working IAB provider in its context and will supply fresh screenshots if this reviewer’s provider remains blocked. Such image review will be labeled independent visual review of parent evidence, not direct live interaction by this child.

## Confirmed baseline lifecycle defect to close in integration

**P1 — Resume voice can remain active after leaving the hidden retained iframe.** Source: `src/App.tsx:145` retains ResumeBuilder and sets `active=false`; `ResumeBuilder.tsx` only hides its section. `resume-builder/app/app.js:5978–5979` cancels voice on pagehide and ends it on document visibility change. A CSS-hidden iframe does not receive either lifecycle transition merely because the parent changes route. Impact: existing Resume dictation/live audio could continue while the user enters Coach, Mock Interviews or another destination, conflicting with audio ownership and user expectation. This is source-confirmed baseline architecture, not runtime microphone evidence. Smallest fix: explicit parent active-state message connected to the existing voice cancel/end function while retaining document/editor state. Parent notified; resolved and confirmed as recorded below.

## Adapter review findings before parent wrapper lands

**P2 — Inner navigation can disagree with outer destination.** `coach/embedded.js` updates `desiredView` and hides the inner header when a Practice tools user clicks inner Coach or Learn/Books; it does not notify the parent route. That can leave Practice tools selected while displaying Coach/Books and remove the inner navigation back. This was source-confirmed adapter behavior before the integrated wrapper landed. This initial-adapter finding was addressed; final IA removes Practice tools from the main navigation and maps its Paper LBO tool into Question Bank.

**P2 — Standalone file-origin bridge compatibility.** Adapter accepts parent messages only when `event.origin === location.origin` and targets ready messages to the child HTTP origin. A `file://` parent has opaque/null origin and cannot complete that handshake. Existing Resume adapter explicitly allows a local file parent. Fix either the bridge with source/referrer checks and intentional opaque-origin handling or make the HTTP launch contract explicit; do not claim direct-file Coach functionality without checking it.


## Updated source review and closure (2026-10-06)

- **Resume active-state cleanup: resolved.** Parent activeRef messaging validates current child and origin; retained Resume iframe receives wsp-workspace-active=false and its adapter dispatches wsp-workspace-inactive. Deterministic copied-source build transform calls existing voiceSession.cancel(), preserving document/editor state. Parent focused test checks the inactive message and iframe retention.
- **Coach transport cleanup: resolved by explicit pagehide, not assumed React cleanup.** coach/embedded.js invokes original .coach-voice-exit and .coach-stop controls. Parent independently ran coach/check-browser.mjs with controlled microphone/WebSocket fixtures, navigated the actual outer route to Question Bank, and observed exactly one track end plus WebSocket close.
- **Storage isolation: no collision observed in inspected constants.** Existing question-progress remains separate from wspCoach.v1, wspCoachDrafts.v1 and questionBankReviewState.v2. Parent exercised synthetic unsent draft continuity across Coach → Report → Coach and removed it afterwards.
- **Voice gateway boundary reviewed.** POST-only small empty JSON request, Host/Origin/fetch checks, synthetic blank resume only, one-use ephemeral auth_tokens response, no token persistence or credential upload to Figma. Bridge handles abort, timeout, late events and leaves unrelated WebSockets alone. Original Coach owns PCM, microphone, playback and tools; no second microphone pipeline added.
- **Encoded book dot-segment escape: fixed.** Review identified regex admission of dot/parent segments before upstream URL normalization. Implementation rejects decoded dot segments. Parent independently ran coach/check-api.py and received403 for encoded traversal.
- **Malformed issuer response: fixed.** Null/list/invalid blankResume shapes now fail503 with connection cleanup. Parent independently reran the controlled issuer cases in coach/check-api.py; no provider requests made by that test.
- **Inner route continuity: fixed for initial integration.** Adapter distinguishes hostView from desired inner view, keeping secondary navigation available when entered through Practice tools. Latest user request removes that primary destination and consolidates Coach/Mock; final mode tabs, original Mock starter handoff, direct Networking and Paper LBO were verified by the parent and reflected in Figma.
- **HTTP contract explicit.** Coach, Books and Resume modules are supported through the local gateway. file:// cannot provide same-origin module/backend services; the compiled HTML is served by18897. Direct-file module operation is not claimed.
- **Real provider boundary.** Parent received a valid token, then Gemini closed1011 billing_or_quota before setup. No actual microphone session was performed. Figma active Voice state is illustrative; unavailable/retry/type recovery is represented and controlled cleanup checks pass.
- **Existing interview AI boundary.** Original interview/session/drill fallback behavior remains distinct from Coach provider capability; this review does not claim those original endpoints gained live model services.

## Evidence method and limits

This child independently inspected updated source plus parent/shell rendered1440×900 screenshots for all initial eight destinations, dark/light Coach history, Books reader, Practice Track/Resources/Settings/Paper LBO. Actual runtime interactions and focused tests were exercised by the parent and implementation agents. Chrome localhost remains blocked in this reviewer's browser provider; no protections were weakened. Parent supplied current IAB proof and passed controlled cleanup/gateway results. Figma visual inspection and prototype exercises are this child's own; see figma-coverage.md for exact state status. No private resumes, keys, conversations, or licensed book passages were uploaded.


## Final consolidated UI confirmation

Final seven destinations: Question Bank, Interview Coach, Study Sessions, Report Card, Resume Builder, Networking and Books. Practice tools is not a global destination. Interview Coach owns Mock interview/Ask Coach modes under a72px shared bar; the Coach mock starter reaches the original coordinator. Parent verified this bridge and the original Paper LBO calculation/result. Networking keeps the same Resume iframe/editor and rejects leaving unfinished contact forms rather than silently losing drafts (implementation-agent controlled navigation checks passed).

Independent source/screenshot review used output/interview-layout/study-1440.png, study-dropdown-1440.png and final mock-active-1440.png plus output/coach-polish/networking-direct-final.png. A computed-width conflict was identified between the generic list max-width and Mock's820px stage; parent fixed the specific selector and the fresh screenshot confirms the820px stage. Final Mock header uses Standard length, preventing difficulty/length label ambiguity; composer and collapsed setup disclosure remain visible. Direct CRM navigation uses208px sidebar, with header focus artifacts removed by a narrow focus rule. The requested collapsed-host overlap is fixed by a reserved56px rail rather than a zero-width floating button; parent verified Coach and Networking and supplied final screenshots. Figma frame46:6316 independently exercises collapse/expand and keeps the inner Coach toggle below the72px modebar.

Final design-file structure and all state/interaction evidence are in docs/figma-coverage.md and docs/figma/review-ledger.json. No app source was changed by this reviewer. The only remaining limits are actual Gemini billing/quota, unperformed physical microphone testing, HTTP module launch requirements, and the explicitly documented Figma simulation/font/fidelity boundaries. These are not claimed as passing live services.
