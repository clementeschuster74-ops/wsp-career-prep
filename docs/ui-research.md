# Interview Coach simplification research — 2026-10-06

## Method and scope

Independent visual/IA Assessment A, produced before seeing mechanical findings. Parent owns the separate mechanical review; this child did not recursively delegate. This is a proposal handoff, not an assertion that changes are implemented. Laptop1440×900 is the research viewport; existing1366×768 acceptance remains required.

Inspected the supplied `WSMM - All Sections.html` read-only. Actual current format is `script#pages` JSON with seven route snapshots (not the older `originals.pages` format). Source:11,503,073 bytes. No original captured scripts ran. Privacy-safe reference: `output/wsmm-reference/`; see inventory.json and sanitize.mjs. Removed scripts, resource URLs, images, metadata, form values and event attributes; retained reviewed public control/topic/resource labels; replaced other text with synthetic examples and numeric values with12. Each page uses a restrictive CSP. Seven outputs checked:0scripts,0external resource attributes,0filled fields,0email matches. This is a static reference reconstruction with approximate text density and fallback fonts, not a functional clone or exact pixel reproduction. Authentication overlays in captured DOM cannot establish intended live behavior.

Routes: Overview `/portal`; Networking `/`; Behaviorals `/behavioral-engine`; Technicals `/technical-engine`; Resources `/resources`; Jobs `/jobs`; Settings `/settings`.

## Evidence and useful patterns

- WSMM Technicals: top global navigation plus a second mode strip; a centered three-column/two-row topic grid. Each card keeps subject, inventory, mastery and progress together. Borrow the grouping principle when WSP needs topic progress; preserve WSP's green sidebar and typography. Do not import the second global navigation or six new modes.
- WSMM Resources: a learning sequence appears before the full catalog—industry, resume/story, technicals, networking, interviews. Borrow contextual next steps linking existing WSP tools, not an additional dashboard or artificial progress model.
- WSMM Behaviorals: category, firm and view selectors sit in one large filter area above topics. This exposes power but spends much of the first viewport on configuration. WSP should reveal advanced filters on request.
- WSMM palettes switch blue, purple and green across destinations. WSP's unified green world provides stronger continuity. Preserve it.
- WSP baseline screenshots `wsp-mock-baseline-1440.png` and `wsp-coach-baseline-1440.png`: Mock has a primary CTA, one recommendation, five visible suggested cards and More interviews. Ask Coach has a320px empty history panel beside the240px outer sidebar, an open composer and three competing starters. The two modes visually and conceptually feel separate.

## Ranked recommendations

1. **P1 — One Interview Coach entry, progressive intent.** Default to one calm conversation surface with at most two explicit intents: ask for help or practice an interview. After interview intent, use the existing coordinator to ask one setup decision at a time. Put all existing presets behind one labeled secondary action. Keep actual mock scoring, question selection, report output and resume behavior; do not simulate a mock in the generic Coach engine.
2. **P1 — Preserve session identity.** Active mock, free chat and saved history must retain their true routes, drafts and progress. State which activity is active. Returning to a mock should restore it, not restart the setup. Keep end/exit actions reachable and test reload/back behavior.
3. **P2 — Remove default empty-history clutter.** With no Coach conversations, collapse its inner history panel. Keep one labeled History entry. Avoid exposing Clear conversations for an empty history. Preserve user expansion preference for populated history.
4. **P2 — Replace tiny disclosure triangles.** Use visible Show/Hide labels or plus/minus paired with the existing label. Preserve keyboard activation, expanded state and focus. Native role selection remains a real select with a visible edit affordance.
5. **P2 — Keep Coach art square.** Fixed square image box, object-fit:contain and flex-shrink:0. Match surrounding navigation alignment; do not force a24px asset into17×24px geometry.

## Current primary research

- [Careerflow workflow](https://www.careerflow.ai/how-it-works): organizes resume, job tracking, networking and interviews as related stages. Inference: shared context and clear next actions matter more than presenting every tool at once. Public marketing evidence only; no authenticated UI claim.
- [IB Vine](https://ibvine.io/): public sample places topic/difficulty, answer reveal and previous/next around one question; public feature description covers filters, notes and saved/mastery tracking. Inference: keep the practice object primary while supporting detail is nearby. Do not copy its counts, provenance claims or content into WSP.
- [NN/G progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/): put common choices first and disclose specialized ones on request. Applied to presets, setup options and history, not essential end/submit controls.
- [WAI disclosure pattern](https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/): disclosure uses keyboard-operable button semantics and expanded state. A triangle is conventional, not required. Replacing its decoration must retain the behavior.

## Acceptance criteria

One primary next action; no more than two initial intent choices; all existing presets and settings still reachable; keyboard-visible focus; truthful mock/chat activity state; unchanged datasets/scoring/storage; no destructive actions in empty-history state; square Coach imagery;1440×900 and1366×768 screenshots with current question and composer visible. Questions skipped: user direction and parent ownership already resolve the design choices.

## Requested motion extension — answer and navigation

Motion thesis: reveal content from its existing control and preserve position through navigation-width changes. Operate mode; no page-load choreography. The answer body and sidebar history stay mounted in a single grid row transitioning0fr↔1fr over220ms with140ms opacity feedback. Content becomes inert and aria-hidden immediately on close; the same Show/Hide button retains keyboard focus, including interrupted toggles. The answer preference and drill engine are unchanged. The sidebar reserves56↔240px and animates only its bounded width over220ms; its fixed-width contents cannot overlap the workspace. It clips only while resizing/collapsed and restores overflow for existing menus after settling. Reduced motion uses immediate static geometry; transition cancellation when preference changes clears the temporary clip state.

Focused verification:4tests passed covering retained DOM identity, focus, inert/hidden semantics, preserved history state, original arrow navigation and Always show answers persistence; typecheck and focusedlint passed. Browser checks are run on the rebuilt artifact by the parent integration review; code checks alone do not establish motion quality.
