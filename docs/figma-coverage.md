# WSP Career Prep laptop — Figma coverage
## Current redesign

The current99-state working page and review ledger are documented in [redesign coverage](figma/redesign-coverage.md). [Open the current editable page](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=49-6372). The80-state inventory below is the preserved baseline, not the latest working page.

[Editable Figma file](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf) · [Start prototype](https://www.figma.com/proto/fN4MJtZkng1SjjqL1kOhQf?node-id=4-69&scaling=scale-down&content-scaling=fixed)

## Scope and status

80 native frames and overlays now cover seven top-level destinations and their main workflows; seven of the frames are clearly labeled legacy Practice reference states, outside the final navigation. The current destinations are Question Bank, Interview Coach, Study Sessions, Report Card, Resume Builder, Networking and Books. The prior 51-frame pass below is retained as historical evidence; the Coach/consolidation addendum records the latest delta. The laptop canvas is 1440 × 900. Mobile and narrow side panels were explicitly deferred by the user. This is a design and interaction model; the application remains the authority for content, persistence, document generation and AI behavior.

Status is deliberately separated: **Created** means native frame exists and structural readback ran; **Reviewed** means its Figma composition was actually viewed; **Exercised** means the listed interaction was clicked in the live Figma presentation UI. A link or reaction count is not a passed interaction test.

## Native structure evidence

- 32 components, 4 component sets, 723 instances, and 2105 Auto Layout containers.
- 2309 editable text nodes and 3457 vector nodes; 59 theme/primitive variables.
- 93 image-filled nodes are the approved generated Coach mark and its component instances. No full UI screenshots, private resumes, or licensed book pages are image layers.
- 1009 nodes have reactions, including inherited instances. This is a graph count, not an interaction test count.
- Inter shell, editable original SVG logo, and Tinos substitution within synthetic resume paper. Final exact node inventory is in figma/final-audit.json.

## Coverage checklist

| State / destination | Native node | Created | Reviewed | Prototype exercised |
| --- | --- | --- | --- | --- |
| Question Bank / questions | [4:69](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-69) | Yes | Yes | Yes — see flow below |
| Question Bank / questions-light | [4:328](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-328) | Yes | Yes | Not exercised |
| Question Bank / questions-empty | [4:511](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-511) | Yes | Yes | Not exercised |
| Accounting / question-detail | [4:639](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-639) | Yes | Yes | Yes — see flow below |
| Accounting / question-answer | [4:738](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-738) | Yes | Yes | Yes — see flow below |
| Accounting / question-drill | [4:841](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-841) | Yes | Yes | Not exercised |
| Interview Coach / mocks | [4:947](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-947) | Yes | Yes | Yes — see flow below |
| Interview Coach / mock-setup | [4:1140](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-1140) | Yes | Yes | Yes — see flow below |
| Interview Coach / mock-ready | [4:1240](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-1240) | Yes | Yes | Yes — see flow below |
| Mock Interview / mock-live | [4:1328](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-1328) | Yes | Yes | Yes — see flow below |
| Study Sessions / sessions | [4:1423](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-1423) | Yes | Yes | Yes — see flow below |
| Study Sessions / sessions-all | [4:1616](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-1616) | Yes | Yes | Yes — see flow below |
| Financial Statements / session-live | [4:1750](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-1750) | Yes | Yes | Yes — see flow below |
| Report Card / report | [4:1845](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-1845) | Yes | Yes | Yes — see flow below |
| Report Card / report-populated | [4:2038](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=4-2038) | Yes | Yes | Not exercised |
| Resume Builder / resumes | [7:1363](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-1363) | Yes | Yes | Yes — see flow below |
| Resume Builder / resumes-empty | [7:1634](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-1634) | Yes | Yes | Not exercised |
| Resume Builder / resumes-light | [7:1737](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-1737) | Yes | Yes | Not exercised |
| Resume Builder / resume-editor | [7:1932](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-1932) | Yes | Yes | Yes — see flow below |
| Resume Builder / resume-coach | [7:2102](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-2102) | Yes | Yes | Not exercised |
| Resume Builder / resume-design | [7:2263](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-2263) | Yes | Yes | Not exercised |
| Resume Builder / resume-review | [7:2428](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-2428) | Yes | Yes | Not exercised |
| Resume Builder / resume-preview | [7:2585](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-2585) | Yes | Yes | Not exercised |
| Resume Builder / resume-docs | [7:2709](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=7-2709) | Yes | Yes | Not exercised |
| New resume / resume-new | [9:2350](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2350) | Yes | Yes | Not exercised |
| Upload resume / resume-import | [9:2370](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2370) | Yes | Yes | Yes — see flow below |
| Upload resume / resume-importing | [9:2384](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2384) | Yes | Yes | Not exercised |
| Upload resume / resume-import-error | [9:2400](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2400) | Yes | Yes | Not exercised |
| Download resume / resume-export | [9:2417](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2417) | Yes | Yes | Yes — see flow below |
| Download complete / resume-exported | [9:2427](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2427) | Yes | Yes | Not exercised |
| Resume actions / resume-actions | [9:2437](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2437) | Yes | Yes | Not exercised |
| Rename resume / resume-rename | [9:2463](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2463) | Yes | Yes | Not exercised |
| Version history / resume-versions | [9:2477](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2477) | Yes | Yes | Not exercised |
| Save named version / resume-save-version | [9:2487](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2487) | Yes | Yes | Not exercised |
| Tailor for a job / resume-tailor | [9:2502](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2502) | Yes | Yes | Not exercised |
| Filters / filters | [9:2518](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2518) | Yes | Yes | Not exercised |
| Search history / search | [9:2556](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2556) | Yes | Yes | Not exercised |
| Resume Builder / resume-loading | [9:2571](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2571) | Yes | Yes | Not exercised |
| Resume Builder / resume-unavailable | [9:2654](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2654) | Yes | Yes | Not exercised |
| Resume Builder / resume-ai-error | [9:2740](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2740) | Yes | Yes | Not exercised |
| Study Sessions / session-error | [9:2826](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2826) | Yes | Yes | Not exercised |
| Question Bank / drill-error | [9:2912](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2912) | Yes | Yes | Not exercised |
| Contacts / resume-networking | [9:2998](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-2998) | Yes | Yes | Not exercised |
| Firms / resume-firms | [9:3103](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-3103) | Yes | Yes | Not exercised |
| Follow-ups / resume-followups | [9:3196](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-3196) | Yes | Yes | Not exercised |
| Add contact / network-contact | [9:3289](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-3289) | Yes | Yes | Not exercised |
| Add firm / network-firm | [9:3327](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-3327) | Yes | Yes | Not exercised |
| Add follow-up / network-followup | [9:3353](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-3353) | Yes | Yes | Not exercised |
| Manage data / network-data | [9:3379](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-3379) | Yes | Yes | Not exercised |
| Personal information / resume-fields | [9:3395](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=9-3395) | Yes | Yes | Not exercised |
| Ideal answer / quick-view | [13:3085](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=13-3085) | Yes | Yes | Not exercised |

## Flows actually exercised

In the authenticated Figma presentation, at a 1280 × 720 browser viewport with Fit width and height enabled:

1. Question Bank → Resume Builder sidebar navigation changed the visible frame to 7:1363.
2. A resume library card opened editor frame 7:1932.
3. Download opened the native overlay 9:2417 above the editor.
4. Closing Download returned to the underlying editor; Back to resumes returned to the library.
5. Upload opened native overlay 9:2370 above the library.

The bounded completion pass used Chrome after the in-app browser provider became unavailable. Its presentation showed the 1440 × 900 design fitted within the 1512 × 768 browser surface. The following additional flows were clicked and their destinations visually confirmed:

6. All five sidebar destinations: Question Bank 4:69 → Mock Interviews 4:947 → Study Sessions 4:1423 → Report Card 4:1845 → Resume Builder 7:1363 → Question Bank 4:69.
7. Question ACC-1 → detail 4:639 → Show answer 4:738 → Hide answer 4:639 → Back to questions 4:69.
8. Mock Interviews → Start a Mock Interview 4:1140 → Full Interview 4:1240 → Start interview 4:1328 → Exit interview 4:947.
9. Study Sessions → The Three Financial Statements 4:1750 → Back to sessions 4:1616. The All sessions destination showed the source-aligned lesson titles and topic counts.

The Download PDF/DOCX controls are prototype navigation only. No file is generated by Figma. Import conversion and AI calls are likewise simulated UI states; functional verification belongs to the running app.

## Original 51-frame visual pass

All 51 frames/overlays were viewed as rendered Figma images. Fourteen previously accepted compositions were retained as evidence; the other 37 were exported and visually inspected in batches of at most four. Full laptop frames were viewed at 0.7 scale; dialogs at 1.0 scale. This checked readable copy, hierarchy, clipping, overlap, alignment and source labels. The shared sidebar and light/dark variables were reviewed on Question Bank and Resume Builder in both modes rather than multiplying every theme permutation.

One correction pass fixed source-derived lesson counts and titles in All sessions, changed Mock readiness to Adaptive, matched the empty resume wording, and hid search glyphs in ordinary form fields/composers. Corrected All sessions, lesson, readiness and empty-resume compositions were viewed again. The shared field change was visually confirmed with both Default (Add contact) and Focus (Rename resume) instances, plus Mock setup/live composers; final API readback found zero visible search glyphs in non-search inputs. Repeated fields use these same instances and were individually inspected before the shared correction.

The native frame inventory stayed at 51. No accepted destination was redesigned and no application files changed in this pass. `review-ledger.json` maps every frame to its visual evidence and marks the exact prototype flows exercised.

## Source alignment and synthetic content

- Question list ACC-1 through ACC-6 wording, difficulty and variant counts were read from src/data/variants/acc-statements.json. Frequency labels were reconciled with the user-provided original screen and source role mapping. ACC-6 is the $100 PP&E question; Goodwill is not mislabeled ACC-6.
- Study Session counts were read from src/data/chapters/*.ts and use lessons rather than question totals; the accounting lesson names match accounting.ts.
- Full topic labels are preserved. Quick view eye precedes Star, as in QuestionRow.tsx. Its ACC-1 exemplar uses a native ideal-answer overlay; other question rows are not individually answer-prototyped.
- Sidebar uses the final 240px width, 44px navigation rows, 17px Lucide icons, original SVG logo, and current WSP theme tokens. Resume Builder is below Report Card.
- Resume library, editor, Coach, Design and Review were inspected in the running local app at port 18897. Native Docs chrome was revised against resume-builder/evidence/native-docs-dark.png, including Done editing, Download and formatting tools.
- Resume and contact designs use the fictional Jordan Avery, example.com contact details and synthetic content. The populated Report Card is explicitly illustrative. No personal resume, credential, conversation or full proprietary question corpus was uploaded.

## Known fidelity and verification limits

- **Paper font:** Tinos substitutes only within editable synthetic paper text. The application uses local Garamond/Times-family assets unavailable in the Figma cloud font list. Inter shell text is exact. The application font files were not changed.
- **Native Docs:** the Figma editor is a schematic interaction model with source-aligned toolbar chrome and editable synthetic paper. Rich-text selection, toolbar edits, pagination and real document export are not implemented in the prototype.
- **Verification scope:** the original 51 and all newly created compositions were visually inspected. Shared seven-item navigation and theme changes were confirmed on representative updated screens, and the active Mock transcript/disclosure were individually inspected. Only the explicitly listed live prototype flows were exercised; this is not a claim that every control, data permutation or backend behavior was tested.
- The full question corpus, every resume template/field expansion, live Coach waveform/orb animation, authenticated AI success responses, every networking record state and every secondary menu permutation are not represented exhaustively.
- Figma focus/disabled/loading appearances are component variants. The specific host-sidebar collapse/expand regression is exercised; the prototype is not an accessibility audit and does not simulate every keyboard or theme-toggle behavior.
- Final application verification and persistence/export checks are recorded by the parent implementation workstream, not inferred from this file.

## Evidence files

- [drill-error.png](figma/evidence/drill-error.png)
- [filters.png](figma/evidence/filters.png)
- [import-dialog.png](figma/evidence/import-dialog.png)
- [mock-interviews.png](figma/evidence/mock-interviews.png)
- [mock-live.png](figma/evidence/mock-live.png)
- [mock-ready.png](figma/evidence/mock-ready.png)
- [mock-setup.png](figma/evidence/mock-setup.png)
- [native-docs.png](figma/evidence/native-docs.png)
- [network-contact.png](figma/evidence/network-contact.png)
- [network-data.png](figma/evidence/network-data.png)
- [network-firm.png](figma/evidence/network-firm.png)
- [network-followup.png](figma/evidence/network-followup.png)
- [question-answer.png](figma/evidence/question-answer.png)
- [question-bank.png](figma/evidence/question-bank.png)
- [question-detail.png](figma/evidence/question-detail.png)
- [question-drill.png](figma/evidence/question-drill.png)
- [questions-empty.png](figma/evidence/questions-empty.png)
- [questions-light.png](figma/evidence/questions-light.png)
- [quick-view.png](figma/evidence/quick-view.png)
- [report-card.png](figma/evidence/report-card.png)
- [report-populated.png](figma/evidence/report-populated.png)
- [resume-actions.png](figma/evidence/resume-actions.png)
- [resume-ai-error.png](figma/evidence/resume-ai-error.png)
- [resume-coach.png](figma/evidence/resume-coach.png)
- [resume-design.png](figma/evidence/resume-design.png)
- [resume-editor.png](figma/evidence/resume-editor.png)
- [resume-exported.png](figma/evidence/resume-exported.png)
- [resume-fields.png](figma/evidence/resume-fields.png)
- [resume-firms.png](figma/evidence/resume-firms.png)
- [resume-followups.png](figma/evidence/resume-followups.png)
- [resume-import-error.png](figma/evidence/resume-import-error.png)
- [resume-importing.png](figma/evidence/resume-importing.png)
- [resume-library-light.png](figma/evidence/resume-library-light.png)
- [resume-library.png](figma/evidence/resume-library.png)
- [resume-loading.png](figma/evidence/resume-loading.png)
- [resume-networking.png](figma/evidence/resume-networking.png)
- [resume-new.png](figma/evidence/resume-new.png)
- [resume-preview.png](figma/evidence/resume-preview.png)
- [resume-rename.png](figma/evidence/resume-rename.png)
- [resume-review.png](figma/evidence/resume-review.png)
- [resume-save-version.png](figma/evidence/resume-save-version.png)
- [resume-tailor.png](figma/evidence/resume-tailor.png)
- [resume-unavailable.png](figma/evidence/resume-unavailable.png)
- [resume-versions.png](figma/evidence/resume-versions.png)
- [resumes-empty.png](figma/evidence/resumes-empty.png)
- [search.png](figma/evidence/search.png)
- [session-error.png](figma/evidence/session-error.png)
- [session-live.png](figma/evidence/session-live.png)
- [sessions-all.png](figma/evidence/sessions-all.png)
- [study-sessions.png](figma/evidence/study-sessions.png)

## Guidance applied

- [WCAG Focus Visible](https://www.w3.org/WAI/WCAG22/Understanding/focus-visible.html): preserve focus appearance as a distinct state.
- [Figma Auto Layout](https://help.figma.com/hc/en-us/articles/360040451373-Guide-to-auto-layout-in-Figma): related controls and text are arranged as native layout groups with text reflow.
- Apple HIG Sidebars and Material navigation documentation were consulted, but their pages exposed JavaScript-only text through the research tool; no unsupported recommendation is attributed to them.

## Reproduction

Authoring scripts and IDs are retained in docs/figma/. final-audit.json is the authoritative final structural snapshot. The early state.json records incremental IDs and some superseded nodes; use final-audit.json for current frame IDs.


## Coach and consolidated navigation update — 2026-10-06

The new work adds native Coach empty, light/expanded history, device-local consent, loading/unavailable, synthetic conversation/working/error, history, voice consent/active/unavailable, access overlay, Books library/reader/Coach-panel, Paper LBO input/result, and one active Mock setup disclosure. Seven Practice/Track/Resources/playlist/legacy mock/settings frames remain explicitly labeled **Legacy reference** and are not reachable from global navigation. They document preserved source features rather than proposing a duplicate application section.

All25 initially added states were visually inspected in batches; one correction pass fixed Book label sizing, reader hint/dock clipping, Settings label clipping, Mock card fill, missing history controls, stopped-response icon and disabled-send/close prototype targets. Corrected compositions were viewed again. A live prototype check found history footer overlap; a dedicated Auto Layout footer fixed it and was then visually and interactively confirmed. The final seven-item navigation,72px Interview Coach modebar, Paper LBO relocation and both active Mock disclosure states were separately inspected. Final Study cards/dropdown, direct Networking and active Mock were reconciled with fresh parent/shell1440px evidence and authoritative source. Mock uses the final820px measure and Technical · Advanced · Standard length metadata, with the source buyback prompt and1 of15 progress. Networking uses its actual208px inner sidebar and centered empty collections. The specific collapsed-host regression is represented by a56px native rail and linked collapse/expand state; outer and inner toggles occupy distinct columns/rows.

### Added state coverage

| State | Node | Created / visually reviewed | Live prototype exercised |
| --- | --- | --- | --- |
| Interview Coach / coach | [22:3671](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=22-3671) | Yes / Yes | Yes — listed flow |
| Interview Coach / coach-light | [22:3820](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=22-3820) | Yes / Yes | Not exercised |
| Interview Coach / coach-consent | [22:3969](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=22-3969) | Yes / Yes | Not exercised |
| Interview Coach / coach-loading | [22:4095](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=22-4095) | Yes / Yes | Not exercised |
| Interview Coach / coach-unavailable | [22:4192](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=22-4192) | Yes / Yes | Not exercised |
| Books / books | [23:4195](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=23-4195) | Yes / Yes | Yes — listed flow |
| Books reader / books-reader | [23:4311](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=23-4311) | Yes / Yes | Yes — listed flow |
| Books reader / books-reader-coach | [23:4444](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=23-4444) | Yes / Yes | Yes — listed flow |
| Interview Coach / coach-conversation | [24:4489](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=24-4489) | Yes / Yes | Yes — listed flow |
| Interview Coach / coach-working | [24:4646](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=24-4646) | Yes / Yes | Not exercised |
| Interview Coach / coach-error | [24:4788](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=24-4788) | Yes / Yes | Not exercised |
| Interview Coach / coach-history | [24:4935](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=24-4935) | Yes / Yes | Yes — listed flow |
| Voice Coach / coach-voice-ready | [25:5005](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=25-5005) | Yes / Yes | Yes — listed flow |
| Voice Coach / coach-voice-active | [25:5139](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=25-5139) | Yes / Yes | Not exercised |
| Voice Coach / coach-voice-unavailable | [25:5267](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=25-5267) | Yes / Yes | Yes — listed flow |
| Coach access / coach-access | [25:5401](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=25-5401) | Yes / Yes | Yes — listed flow |
| Legacy reference / tools | [26:5351](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-5351) | Yes / Yes | Not exercised |
| Legacy reference / tools-answer | [26:5520](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-5520) | Yes / Yes | Not exercised |
| Legacy reference / tools-progress | [26:5691](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-5691) | Yes / Yes | Not exercised |
| Legacy reference / tools-resources | [26:5829](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-5829) | Yes / Yes | Not exercised |
| Legacy reference / tools-playlists | [26:5976](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-5976) | Yes / Yes | Not exercised |
| Legacy reference / tools-mocks | [26:6106](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-6106) | Yes / Yes | Not exercised |
| Legacy reference / tools-settings | [26:6237](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-6237) | Yes / Yes | Not exercised |
| Question Bank / tools-lbo | [26:6371](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-6371) | Yes / Yes | Yes — listed flow |
| Question Bank / tools-lbo-result | [26:6507](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=26-6507) | Yes / Yes | Yes — listed flow |
| Interview Coach / mock-live-setup | [39:6071](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=39-6071) | Yes / Yes | Yes — listed flow |

### Prototype flows actually exercised in this update

- Seven global destinations; Interview Coach defaults to Mock interview. Mock↔Ask Coach mode switching preserves the shared identity.
- Original Start a Mock Interview→setup→ready→active transcript. The configuration screen is a representative flow model, not every setup permutation. Show interview setup→expanded→collapsed.
- Question Bank→Paper LBO→Show solution→result→Question Bank. This is navigation between illustrative native states, not a calculating Figma form.
- Networking→Contacts→Firms→Follow-ups; Resume Builder remains separately reachable.
- Books→editable synthetic reader→Coach panel→Close→reader→Back to Books.
- Coach composer voice→Book-grounding consent→unavailable→Keep typing→synthetic text conversation; history expansion→Coach access overlay→close.
- Coach Run a mock drill→original Mock setup was clicked and confirmed after consolidation.

### Inherent limits

Coach text and active voice are clearly illustrative design states. No live provider response, real microphone conversation, streaming PCM or animated PlasmaOrb shader is performed by Figma. The voice orb is a native editable static gradient approximation. The actual provider closed for billing/quota before setup during parent verification; no claim of real voice connection is made. Book covers and body copy are synthetic, not licensed book reproductions. Access toggles/session-key input, all field typing, arbitrary data permutations, full question/book corpora and legacy source submenus are not interactive backend simulations. Original Native Docs and Tinos limits above remain. The application runs the actual preserved workflows; parent runtime/cleanup verification is documented separately in coach-integration-review.md.


### Final regression additions and verification

| State | Native node | Created | Reviewed | Prototype exercised |
| --- | --- | --- | --- | --- |
| Study Sessions / sessions-filter-menu | [44:6187](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=44-6187) | Yes | Yes | Yes |
| Study Sessions / sessions-filtered-empty | [44:6412](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=44-6412) | Yes | Yes | Yes |
| Interview Coach / coach-host-collapsed | [46:6316](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=46-6316) | Yes | Yes | Yes |

Study All sessions→Filters/Status submenu→In progress→empty state with active chip→Clear filters was clicked in the live Figma presentation. The displayed long role is a visual state; these native frames do not persist all role/configuration values as an application does. Networking's corrected inner Contacts/Firms/Follow-ups navigation was re-exercised after replacement. Host sidebar collapse→56px reserved rail→Expand was exercised; the inner Coach rail begins below the72px modebar and does not overlap the outer toggle.

**Final coverage:**80 native frames/overlays,73 current-workflow states plus7 explicitly named Legacy reference states. Every created composition was visually viewed; the original51-state review is reused where body content did not change. Updated shared navigation/theme components were confirmed on dark/light representative frames, with individually reviewed active Mock, grouped Study, direct Networking and collapse regression states. Only ledger entries marked prototypeExercised represent clicks in the live presentation. No pending source-alignment work remains for this bounded scope.

**Newest review exports:** final-interview-mock.png, final-interview-ask.png, final-mock-live.png, final-mock-live-setup.png, final-study.png, final-study-filter-menu.png, final-study-filtered-empty.png, final-networking.png, final-networking-firms.png, final-networking-followups.png, final-paper-lbo.png, final-interview-light.png, final-voice-unavailable.png and final-coach-host-collapsed.png under docs/figma/evidence/.

## AI Coach mode slider iteration — 2026-10-07

This later request covers the mode-control component, not a re-verification of every
historical screen above. Existing pages and source records were preserved. New native,
editable component sets reuse the file's theme variables, typography and WSP colors.

| Component | Native node | Created / visually reviewed | Prototype exercised |
| --- | --- | --- | --- |
| Soft slider, three 600×54 states (selected) | [106:6397](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=106-6397) | Yes / Yes | Yes, Study → Ask Coach → Mock |
| Outlined comparison, three 600×54 states | [106:6422](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=106-6422) | Yes / Yes | Reactions authored, not clicked |
| Dark phone slider, three 296×54 states | [106:6447](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=106-6447) | Yes / Yes | Reactions authored, not clicked |

[Selected interactive prototype](https://www.figma.com/proto/fN4MJtZkng1SjjqL1kOhQf?node-id=108-6372&scaling=scale-down&content-scaling=fixed)
uses native Change To / Smart Animate at 180 ms. Equal mode targets are 44 px high;
the phone label wraps rather than clips. Only nonsensitive control labels were added.
The application was separately verified for rapid interruption, alignment and reduced
motion. Prototype clicks do not establish application data, voice or accessibility behavior.

Exports inspected: `output/coach-loading/figma-soft-slider.png`,
`figma-outline-slider.png`, `figma-phone-slider.png`.
