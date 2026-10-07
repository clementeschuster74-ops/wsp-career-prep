# Combined WSP interview preparation platform

## 2026-10-06 release handoff

2026-10-07 startup correction: a validated navigation acknowledgement from the retained editor now
clears the shell's loading overlay, even if the one-shot ready message was missed. Hosted timeout
recovery offers reconnect and the direct editor rather than Desktop launcher instructions. Both
regressions failed before the fix; 36 focused component/navigation checks and both app builds passed.
The reported Chrome hang was not reproduced in the fresh browser session; the live API and editor
loaded successfully during diagnosis. No browser data, provider settings or compute plan were changed.

The canonical directory is now the private `clementeschuster74-ops/wsp-career-prep` repository.
`career-workspace-release` is the release branch. The user confirmed replacing Render's existing
`resume-builder` service in “Muffin's workspace.” Its Source now points to this repository and branch;
URL, 512 MiB compute plan and provider settings were retained. There was no attached disk. Strong
workspace-login credentials were initially merged without replacing the existing environment. The initial
Linux build and live deployment passed. `render.yaml` remains an optional separate new free-service
Blueprint and must not be applied to perform this replacement.

The user subsequently requested no sign-in. `WORKSPACE_PUBLIC_ACCESS=true` explicitly disables the
browser Basic-auth challenge while preserving Host/Origin/path checks and server-only provider keys.
The application and AI endpoints are public; provider usage is billed to the service's accounts.
Saved resumes, contacts and conversations stay in each visitor's browser, not a shared server library.
Existing optional login credentials are retained for rollback; setting public access to false restores
that gate. Hosted Gmail remains disabled. No compute-plan change is part of this access change.

Live verification found a capacity blocker: native-document PDF rendering caused a confirmed
512 MiB OOM kill; standard PDF/DOCX exports and authenticated module routes passed. The instance
recovered, but no plan upgrade or lossy rendering fallback was applied. Native rendering capacity
must be resolved before claiming full production functionality.

The root cause of the disconnected modules was a file-origin shell plus an unrelated listener on
18897. Frame URLs now use the running origin. The launcher uses and persists18898 for this checkout,
without changing the unrelated process. Existing18895 libraries and hosted libraries remain separate;
use the existing backup/restore controls for intentional migration.

Study, mock and drill composers share neutral12px containers and one keyboard-focus treatment, without
the inner green outline. Coach/Resume adapters use the same typography/control geometry. The header
mode toggle is replaced by Start mock interview / Back to Coach actions with draft retention.
Report Card stages are Intern, Analyst, Associate and Managing Director; scoring thresholds are unchanged.

Resume Coach voice is explicitly opt-in. The idle cosmetic orb is hidden; Voice starts the existing
session with a compact orb above the same input bar, Mute/Unmute and End voice. End returns to text
with the draft retained; Voice starts a fresh session. The worklet URL now resolves relative to the
module under the embedded gateway, and a pending-permission mute applies to newly acquired tracks.
The focused voice regression passed default-off, startup/mute races, draft retention, cleanup,
restart and navigation with synthetic audio/provider responses, plus 390/1200 light/dark layouts.
Real microphone/provider playback was not used in these checks.

Verified on the current source:22 Vitest files,95 tests passed and2 skipped;15 gateway/launcher checks;
24 root composer theme/viewport cases and8 embedded composer cases; real PDF/DOCX export, DOCX import,
native Chromium PDF, save/reload, retained editor/CRM drafts, and validated Books publication/runtime.
Phone-width checks use the compact sidebar; they are browser emulation, not physical-device tests.
Live paid providers, successful Gemini speech, and conditional Book/Docs AI composer screens are not
claimed verified. Existing provider/billing limits require account configuration, not UI placeholders.

One current main HTML and required module assets remain. Old browser captures and generated Python
caches were moved to recoverable Trash at `wsp-interview-cleanup-20261006-zEdz7a`; saved data/source
and current verification captures remain untouched.

## Current navigation and behavior

The sidebar has seven destinations: **Question Bank, Interview Coach, Study Sessions, Report Card, Resume Builder, Networking, Books**. Navigation uses compact 40px rows with a consistent green palette, keyboard focus, and a 240px sidebar.

- **Interview Coach** combines the original Mock Interview engine and open Coach conversation in one workspace. A Start mock interview button opens setup (or returns to unfinished mock work); Back to Coach returns to the conversation. Navigation preserves mock setup and answer drafts, pauses existing audio, and retains a single pending scoring request. The landing shows two suggestions with the full catalog behind Browse all interviews. Coach’s “Run a mock drill” starter opens the original mock setup. Existing mock URLs, scoring, question selection and saved progress remain intact.
- **Mock interviews** own their transcript scroll area. The response box stays in view; completed setup history is available under “Show interview setup.” Advanced difficulty saves correctly and targets hard questions. “Standard length” explicitly names duration in the header/history, avoiding confusion with difficulty.
- **Question Bank** retains the original 2,020 questions and exposes Paper LBO as a secondary toolbar action. The original LBO calculations, estimates and feedback are preserved. Practice tools is removed from the main sidebar; old `/practice-tools` links redirect to Question Bank.
- **Study Sessions** retains guided lessons, search, topic and status filters, with readable wrapping cards. Filters now support keyboard entry and navigation correctly. The Role dropdown remains native.
- **Resume Builder and Networking** share one retained iframe. Networking opens Contacts, Firms and Follow-ups directly. Switching workspaces flushes the existing editor and preserves its DOM/document context. Unfinished forms block navigation with the original draft retained. Request IDs reject stale navigation replies. The duplicate Resumes/Networking inner switch is hidden.
- **Books** keeps the supplied reader, passage tools and Book Assistant. Cover and document colors are preserved.

## Source and runtime

This WSP directory is the new Git checkout. Its authoritative application source is `src/**`; rebuild generated output with `npm run build && npm run build:single && npm run build:api`. `runtime/manifest.json` records the compatible server snapshot and its narrow packaging adaptations.

The original Resume Builder checkout is `/Users/xebecd.joyboyshanks/Desktop/render-deploy-wsp`. `scripts/build-resume.mjs` copies only its public allowlist, approved assets and notices, then applies asserted integration transforms. There are 158 packaged public files; hashes are in `resume-builder/manifest.json`. Its original source, private files and browser data were not modified.

The Coach release is `/Users/xebecd.joyboyshanks/.codex/worktrees/4ae7/WSP - HTML`, revision `e99e7d79a6f07fd5727017e08e7309968c20a5ad`. `scripts/build-coach.mjs` verifies the keyless standalone artifact’s exact hash before packaging it with external adapters. The original source and private credential variant remain untouched. `coach/provenance.json` records hashes. Its 3,721-question corpus remains in the original package as preserved source functionality; it does not replace or remap the primary Question Bank.

Open `Start WSP Workspace.command`, then use **http://127.0.0.1:18897/WSP%20Interview%20Prep.html**. The launcher starts missing services without replacing running processes. Gateway18897 serves the compiled app and module folders, forwards Resume APIs to18895, and namespaced Coach APIs to4194. Host, Origin, traversal and same-origin framing restrictions remain enforced. Provider credentials stay in their original server configuration.

The main HTML is approximately4.6MB. The full platform also needs the packaged Resume/Coach folders and compatible local services; it is not an all-in-one offline replacement for their Python/Node runtimes. Direct `file://` supports the primary interview content; embedded modules require the local HTTP workspace and provide recovery actions.

Browser storage is origin-specific. Original18895 and4194 libraries/conversations remain unchanged;18897 has separate storage. Use existing export/import tools for intentional migration. No automatic private-data copy or overwrite is performed.

## Voice lifecycle and current provider limit

The original `GeminiLiveMicrophone`, PCM, transport, playback, transcript and Plasma visual are reused. A one-use short-lived Gemini token comes from the already-configured local issuer using its blank template; no private resume is read or sent for token issuance. Tokens are never persisted in HTML, browser storage or logs.

Leaving Coach removes its iframe. An explicit `pagehide` adapter invokes original voice-exit/response-stop controls, because document teardown does not run React unmount effects. Leaving Resume Builder, or entering Networking, cancels Resume voice while retaining the editor.

Live Coach text returned HTTP200 for a synthetic technical question. Voice token issuance succeeded, but Gemini rejected the connection with code1011 before setup completion because of account billing/quota. The UI explains the issue and offers Keep typing. No physical microphone or private audio was captured; successful live spoken conversation remains unverified until that provider limit is resolved. The original interview app still uses its existing static-build AI/voice fallbacks unless its separate Claude/ElevenLabs backend is configured.

## Verification

- TypeScript, production and standalone builds passed. Existing large-bundle and mixed static/dynamic-import warnings remain.
- 49 affected application checks passed across App/navigation, Mock setup/runner, Study Session, filters, Resume and Coach wrappers. Renamed sidebar expectations were updated to the intended Interview Coach label; the Advanced flow checks both saved difficulty and hard-question target.
- Gateway checks passed all158 public asset hashes, bootstrap/fonts, Host/Origin/private-input/path rejection, and same-origin framing. Malformed voice issuer responses return503 and close connections.
- Focused Voice checks cover token failures/cancellation, a single connection and unchanged original payloads. An isolated fake-device browser check verifies active voice → Question Bank ends the one track and closes its socket, and billing recovery returns to typing. No physical microphone or provider calls are made by these checks.
- Networking checks verify direct initial entry, request ordering, retained native Docs identity and immediate edits, and preservation of an unfinished contact form. Paper LBO checks verify original entry/back and no duplicate navigation. Coach’s mock starter dispatches to the main engine without creating a secondary chat.
- Laptop checks cover1440×900 and1366×768, including actual Technical-Heavy → Advanced → Start, current question visibility, pinned composer, setup disclosure, keyboard menus, collapsed sidebar controls, and no horizontal overflow. Parent additionally inspected the actual in-app browser at1280×720. User’s existing interview was not altered by testing.
- The original isolated Resume checks cover editing/save/reload, PDF/DOCX UI downloads/import and native Docs. Evidence remains in `resume-builder/evidence/`. Gmail/job actions were not sent or executed.
- Mobile/narrow layouts remain deferred. A720×450 CSS reflow probe (not native200% browser zoom) found6px Question Bank overflow; no real-device or complete accessibility certification is claimed.

Runnable focused checks: `coach/check.mjs`, `coach/check-api.py`, `coach/check-browser.mjs`, `coach/check-navigation.mjs`, `resume-builder/check.py`, `resume-builder/check-navigation.mjs`, plus the existing Vitest setup. Screenshot evidence is in `output/coach-polish/` and `output/interview-layout/`.

## Design and editable Figma

Impeccable critique/distill, layout, harden and polish guided simplification and bounded review. The generated Coach emblem is the transparent PNG `src/assets/coach-mark.png`, created with built-in ImageGen (not SVG). Prompt: a single rounded conversation bubble with three voice bars, mint and deep forest, subtle enamel depth, transparent background, no text/face/sparkles. The original generated image remains in the tool output directory.

Editable Figma: https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf. `figma-coverage.md` and `docs/figma/final-audit.json` record actual native frames, reviewed states, prototype flows and limitations. Legacy Practice frames are reference-only, outside the simplified navigation. Book body text and personal resumes are not uploaded; sensitive design examples are synthetic. The resume paper font has the documented Tinos substitution where original fonts are unavailable.

Relevant design guidance: [WAI keyboard interfaces](https://www.w3.org/WAI/ARIA/apg/practices/keyboard-interface/) and [Figma Auto Layout](https://help.figma.com/hc/en-us/articles/360040451373-Explore-auto-layout-properties). Gemini authentication uses its [Live WebSocket reference](https://ai.google.dev/api/live.md) and [ephemeral-token guidance](https://ai.google.dev/gemini-api/docs/live-api/ephemeral-tokens).

Previous phase artifact: 4601275 bytes; SHA256 `7ad73a0693bd0b5988c40209f88500c57b6c87e1cb719a6106a7ba49e5977e44`. HTTP bytes matched the compiled file. The collapsed main navigation reserves its own56px rail so its Expand control cannot overlay any embedded workspace.


## 2026-10-06 refinement plan and progress

The active goal preserves the interview engine and green identity while reducing initial choices and connecting the two Interview Coach modes. The laptop scope remains1440×900 and1366×768; mobile redesign and provider billing changes are outside this pass.

1. **Baseline — complete.** Preserve all80 native Figma states on page0:1; duplicate into working page49:6372. Inspect all seven WSMM route snapshots without executing captured scripts. Create sanitized native editable references with synthetic personal examples; leave supplied HTML untouched.
2. **Critique and distill — complete.** Independent visual and mechanical/state assessments found too many mock entry choices, mode-switch draft loss, a17×24 stretched square icon, native triangle affordances and default empty history clutter. The implementation uses one main action, two initial suggestions and a searchable complete catalog.
3. **Implementation and hardening — complete.** Retain the Mock subtree across Coach mode switches, freeze its route while hidden, pause its existing audio, guard hidden shortcuts and late focus/navigation callbacks, preserve drafts and keep pending scoring single. Correct icon geometry; preserve closed Coach history across outer sidebar resize. Role-aware Coach starter uses the existing draft owner.
4. **Adversarial review — first batch closed.** Parent inspected the actual in-app browser. Independent laptop and state reviews passed; the review-found history re-expansion defect was fixed and independently confirmed. A stale sidebar selection in one screenshot was recaptured after settling; no routing defect reproduced.
5. **Animation and copy — complete.** User clarified Ideal answer reveal and sidebar expansion/history. Apply Impeccable Animate: menus180ms, disclosures/navigation220ms, controls120ms; immediate dismissal and keyboard focus, reduced-motion static geometry. Rename the existing essential-tier display label to Frequently asked without changing tier IDs, rankings or question content.
6. **Final confirmation — complete.** Production and standalone builds passed. Focused browser checks verify native Role selection, menu focus/Escape/rapid toggles, answer/sidebar/history stable nodes and inert hidden descendants, retained mock drafts and single pending scoring, and native Resume document identity. Reduced-motion checks report zero spatial animations. The parent visually inspected fresh in-app output; the editable working Figma page covers89states, with zero missing or cross-page prototype targets. See `figma/redesign-coverage.md` and its state-by-state review ledger for fresh and retained evidence.

Quality rubric: one obvious next action; compact typography with readable measure; consistent green controls and square art; complete hidden/empty/error recovery; preserved datasets and drafts; immediate keyboard focus with no hidden tabbable controls; restrained interruptible motion; no overlap or unintended horizontal scroll at target laptop sizes. No unsupported perfect score or production/backend certification is implied.

Research/decision evidence: `ui-research.md`; independent functional review: `coach-unification-review.md`; sanitized WSMM inventory: `output/wsmm-reference/inventory.json`; native reference coverage: `figma/wsmm/coverage.md`. Native WSMM is a sanitized layout reference with font substitutions, not a functioning clone. [NN/G progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/) informed the default-vs-catalog split; [WAI interaction-animation guidance](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions) informed the reduced-motion alternative.


### Final application verification for this refinement

- Latest rebuilt HTML: 4623477 bytes; SHA256 `21d62b7dbebb07f07895b96a05651f03dc8dd124c67775f858308479b2dd2001`. Gateway18897 returned byte-identical content.
- App integration:27checks initially passed;2checks exposed a missing optional matchMedia fallback and an old removed-DOM assertion. The fallback was added and the retained-content assertion now checks inaccessible/inert state; both failing checks passed on rerun. All29App cases are covered. Separate Mock catalog9, Coach wrapper1, mode/activity/scoring/navigation10, readiness3, and new answer/sidebar2 checks passed across the affected runs. Existing unrelated study-session-link tests remain intentionally skipped.
- `output/motion-check.mjs` passed at1366×768 with0page errors and0provider requests. It actually opens the Chromium native Role picker, selects/restores by keyboard, interrupts root/submenus and disclosure/sidebar motion, and verifies reduced-motion static geometry. `output/motion-check.json` records exact computed motion values. No microphone or paid provider was used.
- `coach/check-navigation.mjs` passed Paper LBO and primary mock handoff, role-aware prep drafting, empty-history collapse and explicit history preference across responsive width changes. `resume-builder/check-navigation.mjs` passed retained native Docs and CRM draft/navigation behavior.
- Independent1440×900/1366×768 visual checks: square24pxCoach icon; two default mock suggestions; searchable complete catalog and empty results; current mock question and composer visible; native setup Show/Hide; compact closed answer row; main56↔240pxsidebar and zero-height closed histories; coherent light/dark states. Final evidence: `output/coach-unification/`, `output/answer-motion/`, `output/motion-*.png`.
- Impeccable mechanical review retained two intentional busy-indicator findings; reduced-motion now disables them. Focused lint has two state-in-effect heuristic warnings at the mode boundary where existing external speech/recognition is synchronized before paint. No lint errors. Existing large-bundle/mixed-import build warnings remain.
- Primary mock provider fallback and Gemini quota/billing limits described above remain unchanged. This is a verified local UI/integration result, not a claim of restored provider quota or deployed production service. The original supplied WSMM file and source question IDs/content remain unchanged; only frequency display wording changed.


Final focus confirmation: the parent reproduced a cross-iframe focus jump when Coach automatically closed history after the main sidebar changed width. The adapter now restores the original host control only when the original Coach close action focuses its own history toggle; real subsequent input cancels that restoration. The focused navigation check passed, and a fresh in-app browser confirmed `Expand sidebar` remains the active button after collapse. No artificial timers or additional audio pipeline were introduced.

Final select contrast correction: both embedded adapters now reuse the primary shell's existing Pencil geometry/tint instead of the dark-only source icon. The measured contrast spans3.11–5.20:1 across the checked light/dark control surfaces; the fresh in-app Networking dialog rendered the new icon at4.52:1. Both external CSS files match their gateway responses; original packaged assets remain unchanged. This external CSS correction does not change the compiled HTML hash.

## Question list interaction update

Question text and the eye share a single inline answer reveal; the right arrow is a keyboard-accessible button that opens the full question. Expanded answers stay in document flow and push later rows down. The shared220ms grid/140ms opacity transition respects reduced motion. No outside-pointer dismissal can collapse the list before another click. Back retains the expanded answer and exact scroll position; Escape/Hide restore the originating trigger, including a visible fallback after remount. Existing question content and saved stars are unchanged.

Seven focused navigation/disclosure cases passed; the expanded regression also verifies Back/focus restoration. Production and standalone builds passed. Fresh in-app browser inspection at1456×849 and1366×768 showed no horizontal overflow; ACC-6 arrow/back preserved scroll342.5px and its open answer. Independent sidebar sampling confirmed240↔56px interpolation over220ms, with immediate reduced-motion geometry.

The sidebar keeps the existing Coach PNG; inactive navigation desaturates it and selection restores its original green, matching the other icons' state convention. Resume color refinement and the corresponding Figma update are tracked in their review documents.

Latest compiled HTML: 4624384 bytes; SHA256 `16af7ede278409ef5548c60194d23ba6871b26ef8a6659c2a4f56043d9b09928`. Both module CSS adapters match served content. Latest hosted-reference comparison: `hosted-reference-review.md`. Current Resume runtime reports Gemini configured:false following restart; the earlier successful token/quota observation is historical, not the current service configuration.
