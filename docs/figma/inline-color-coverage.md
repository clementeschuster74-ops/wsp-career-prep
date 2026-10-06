# Inline answers, status controls and Resume palette — bounded update

Editable working page: https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf?node-id=49-6372

The existing89 working states remain. Six native states were added, for95:73 laptop screens and22 overlays. The80-state baseline and seven WSMM reference screens were not edited. No application source or builds were changed by this workstream.

| State | Native ID | Review / prototype |
|---|---|---|
| Question Bank closed |49:6422|Viewed; row text and eye clicks exercised|
| ACC-1 inline |76:14301|Viewed and clicked|
| ACC-6 inline |76:14561|Viewed; scroll, Hide answer, eye toggle and arrow exercised|
| ACC-6 detail |76:14834|Viewed; arrow entry, Show answer and Back exercised|
| ACC-6 full answer |76:14980|Viewed; exact answer and four key points; Back exercised|
| Find jobs dark |84:14985|Viewed; library entry, Create new job and Close flow exercised|
| Find jobs light |84:14992|Viewed; library entry and Close exercised|

The ACC-6 inline answer uses the exact approved source record in src/data/variants/acc-statements.json. It is an Auto Layout sibling below the question and above ACC-7, increasing the list height by204px. The1440×900 prototype has independently scrollable main content and a fixed sidebar. Arrow→detail→Back preserved the expanded list and its scroll position in the actual Figma player. ACC-6 metadata says Asked3ways. Selected eye is a transparent32px control with mint EyeOff, matching the corrected app. Native node evidence is in33-inline-answers.js.

Weak/Starred/Mastered is a six-variant native interactive component,80:14757: All/off80:14667, All/starred80:14682, Weak/off80:14697, Weak/starred80:14712, Mastered/off80:14727, Mastered/starred80:14742. Clicks verified Weak→Starred→Mastered clears Weak and retains Starred. This models selection, not actual dataset filtering. Representative inline behavior is wired for ACC-1 and ACC-6; the full question dataset is not duplicated in Figma.

Inactive Coach sidebar PNG image paints use saturation−1; selected Interview Coach and header marks remain original green.24px square FIT geometry and the approved image hash remain. Working sidebar masters and detached history example were updated; baseline assets unchanged.

Resume semantic collection VariableCollectionId:84:14877 has13 role variables and Dark84:2 / Light84:3 modes. Exact source roles from docs/resume-color-review.md were applied to31 existing Resume/Networking states. Global WSP variables and document paper variables were not overwritten. The library has three cards with readable action labels, aligned footer actions and no redundant Resumes/Networking inner switch. Modal palette reviewed in both themes; library dark/light, editor, Networking and the existing tailoring dialog were visually reviewed. Remaining color-only dependents were checked through shared roles, not claimed as fresh individual screenshots.

Find jobs uses synthetic QA catalog entries, native text/Auto Layout fields, original public control labels, inset fields, raised surface and mint selection underline. The source-faithful dialog is centered in the1200px workspace while the240px sidebar remains undimmed. New dialog authoring and corrective evidence is in34-resume-color.js. Live dark flow reached the existing illustrative tailoring overlay; no real jobs were searched or saved through the Figma prototype.

Native exports in evidence/: inline-acc6-full-scroll.png (expanded scroll-content export, not a laptop viewport), inline-question-bank.png, inline-coach-selected.png, inline-acc6-detail.png, resume-color-find-jobs-dark.png, resume-color-find-jobs-light.png, resume-color-library.png, resume-color-editor.png, resume-color-networking.png.

Latest native target audit:1,252 reactions with destinations, zero missing and zero cross-page targets. All six new native states were visually inspected and their listed flows actually clicked. The status component was exercised for selection only. Current styling was compared with parent output/coach-unification/inline-answer-1456.png and final output/resume-color screenshots. The parent owns actual application tests and data/backend verification.

Limits:220ms Smart Animate approximates the app's grid/opacity reveal; Figma cannot prove inert/focus behavior or OS reduced-motion. The previously provided explicit instant catalog pair remains the reduced-motion reference. Status toggles do not run filters; Find jobs search/refresh/scopes are editable visual controls, with entry/close/continuation prototypes only. Existing tailoring remains a schematic continuation. AI, voice, persistence, real document editing/export and provider data are application responsibilities. Tinos document font substitution and native Docs schematic limits remain.
