# Interview Coach unification: functional audit and Assessment B

Read-only baseline, 2026-10-06. No application source was changed for this review. Scope: current combined gateway18897, 1366×768 laptop, isolated browser storage. Parent owns Figma approval and synthesis with an independent visual assessment. This child did not recursively delegate. Impeccable critique is therefore an isolated Assessment B contribution, not a claim of a complete dual-agent critique.

## Verified findings

- **P1 — switching modes discards unfinished Mock work.** `App.tsx` renders MockInterviews and CoachWorkspace as mutually exclusive branches. `MockCoordinator.tsx` stores role, setup, filled fields, step, topics, turns and text only in component state. Browser reproduction: type `Unsaved setup draft` at `/mock-interviews/new`; click Ask Coach then Mock interview; textarea is empty. This matched an older documented deliberate leave/discard behavior, but does not satisfy the new expectation that these are switchable modes of one workspace.
- **P1 — pending scoring has no workspace-level owner.** `InterviewRunner.tsx` keeps busy/draft locally, but `interviewAI.ts` requests continue until response or30s timeout. Leaving/remounting can lose busy state while the earlier request is still resolving against a cloned interview snapshot. Duplicate submission/stale writes are a source-grounded risk, not exercised with a real provider. Persisted submitted turns, answer scores and Report Card updates must remain governed by the existing engine.
- **P2 — stretched Coach icon is reproducible.** Source PNG1254×1254. Sidebar computes17×24 with `object-fit:fill`: a `size-6` image is inside a17px wrapper and global image max-width compresses width alone. Header28×28 and CTA20×20 remain square. Preserve the supplied asset; give wrapper and image the same square dimensions with `object-fit:contain`, `aspect-ratio:1`, and non-shrinking sizing.
- **P2 — unified header still sits above two different workspaces.** Mock home has one recommendation plus five visible suggestions and a Start CTA; Ask Coach has a second history rail, large empty prompt and three starters. The new user request calls for one entry/mode selection and progressively disclosed presets, not just shared branding. Mock setup already progresses one question at a time; retain that logic.
- **Existing lifecycle boundary matters.** Coach stores drafts through its existing draft-storage owner; whole-iframe teardown calls original voice-exit and response-stop from `pagehide`. Primary Mock speech hooks abort browser recognition and stop TTS on unmount. Any retained hidden pane must explicitly deactivate those resources; CSS hiding alone regresses cleanup. Existing fake-media route-away evidence already verifies Coach release and should be retained.

## Smallest robust proposed architecture

Keep one Interview Coach workspace owner and the existing URL aliases. Preserve `MockCoordinator`→`InterviewRunner` as the sole mock setup/scoring engine and Coach's existing provider/draft owner as chat mode. Do not combine datasets, replace the mock scorer with general chat, or imply Gemini and primary interview AI share a working backend.

The owner should remember the last mock route and switch modes without erasing setup or unsubmitted answers. Two bounded options: lift/serialize the coordinator and answer draft state into the owner (with schema validation and storage-failure fallback), or retain the active Mock subtree while explicitly deactivating speech and preventing hidden input. In either case pending answer jobs need a stable owner or switch blocking until the in-flight answer settles, so remount cannot resubmit. Keep Coach iframe teardown unless an explicit suspend/ack protocol reliably stops voice and streaming before hide. Existing chat draft persistence can restore on remount.

Entry should offer the two modes consistently, then one primary action/current conversation. Put interview presets behind a labeled disclosure or secondary action rather than rendering the full grid upfront. Keep resume, Networking and Books boundaries unchanged. Route the existing Coach mock starter through the primary setup, as already implemented. No conversation-content transfer between engines is implied or required.

## Triangle / disclosure inventory

- Native disclosure triangle: `InterviewRunner.tsx` setup history `<details><summary>Show interview setup</summary>`. Replace only the visual marker with a restrained plus/minus or text Show/Hide affordance; preserve summary keyboard behavior and open state.
- Native select arrows: Question Bank page-size select and Question Detail Contents topic select. RolePicker already uses appearance-none plus a Lucide chevron. A non-triangle replacement can be a line-only disclosure affordance or existing labeled options; retain native select keyboard behavior and visible focus.
- Custom chevrons: sidebar study/mock history toggle; Mock home More interviews; role/filter menus; Question Bank/detail navigation. These are line chevrons, not filled triangles. Clarify visual treatment consistently with the user's dislike without deleting expandability or label/aria-expanded.
- Semantic warning: QuestionDetail TriangleAlert is a warning symbol, not a disclosure. If triangles are removed literally, replace with a circle-exclamation while retaining the warning text; do not hide the warning.
- Embedded Resume/CRM includes native summaries and selects (startup recovery, section controls, Gmail request details, filters/forms); scope changes to adapter chrome and do not alter the document's content or mathematical symbols. Coach has existing context summary styles with hidden WebKit markers; audit actual expanded state before blanket CSS.

## Backend honesty

Primary Mock uses `/api/interview`, whose existing fallback returns rule-based scoring when unavailable. Gateway18897 currently forwards the legacy `/api/` namespace to Resume18895, not the original interview AI service. Coach text uses `/coach-api/`→4194. Gemini speech previously authenticated then encountered provider billing/quota before setup. Unifying UI does not fix those provider boundaries; preserve visible truthful capability/recovery and make no billing changes.

## Assessment B evidence

Fresh screenshots inspected: `/tmp/wsp-audit-_mock-interviews.png`, `/tmp/wsp-audit-_mock-interviews_new.png`, `/tmp/wsp-audit-_coach.png`. Browser dimensions1366×768. The draft-loss reproduction used isolated synthetic input and no provider call or physical microphone. Existing app instance and user storage were unchanged.

Bundled detector narrowed to `src/App.tsx`, mock, coach, sidebar and shared: two warning findings, `animate-bounce` in InterviewRunner.tsx:356 and MockCoordinator.tsx:537. This is a busy indicator rather than gratuitous entrance motion, but reduced-motion behavior should be checked; no general design score is inferred. Raw output `/tmp/wsp-coach-detector.json`.

No live detector overlay was injected. This was a read-only architecture assessment; source scan, computed DOM geometry and fresh rendered screenshots are the concrete fallback evidence. No critique-only server was started. Questions skipped: the parent is gathering the independent assessment and Figma baseline before assigning implementation.

## Acceptance checks for implementation

1. Mock setup text, chosen options and current step survive Mock→Chat→Mock.
2. Running answer draft survives mode switching; an in-flight answer cannot be submitted twice or overwritten by a stale completion; existing scoring and Report Card tests still pass.
3. Leaving either active voice mode releases the existing track/recognizer, playback and transport; no simultaneous second pipeline.
4. Chat draft/history survive mode return, with provider errors preserving user input.
5. Icon remains square at laptop widths and disclosure replacements keep keyboard behavior, accessible names and expanded state.
6. Current route aliases, sidebar history, original mock starter, Paper LBO return and data stores remain intact.

## Approved implementation follow-through

After the parent preserved the Figma baseline, the primary Mock subtree was retained only while the user remains in the Interview Coach workspace. It freezes its last mock route while Chat is active. Explicit activity props pause the original speech hooks, preserve dictation in the existing draft, disable the hidden QuestionCard window shortcuts, and prevent late callbacks from starting audio, navigating or taking focus. Pending scoring keeps one busy owner; End interview and between-round actions are guarded until it settles. The existing scorer, question selection and Report Card writes are unchanged. A completed last answer now awaits the final summary before releasing the busy lock.

The sidebar remembers the last Interview Coach mode independently of the last mock URL. Leaving Interview Coach entirely still unmounts the mock and runs its original cleanup; this change does not introduce new durable setup storage. Chat continues to use its existing persisted draft/history and pagehide cleanup.

Focused regression sources: `src/components/mock/ModeRetention.test.tsx` (retained setup/current step, sidebar return mode, late setup completion and single pending scoring) and `MockActivity.test.tsx` (fake speech pause, dictation retention, hidden keyboard handler, silence timer cancellation and late voice callback). Existing InterviewRunner scoring/follow-up and navigation tests remain in the focused check. The parent owns the final build and rendered confirmation.
