# Module lifecycle and Find jobs footer follow-up

Current working page49:6372 in file fN4MJtZkng1SjjqL1kOhQf contains99 states (77 laptop screens and22 overlays). All previous95 states are retained; baseline80 and sanitized WSMM reference unchanged.

| Source state | Native frame | Confirmation |
|---|---|---|
| Opening Books… |91:14749|Native export inspected; visible after actual Reconnect click, then automatic ready transition|
| Books is not connected |91:14939|Native export and live prototype inspected; Reconnect clicked|
| Opening Paper LBO… |91:15134|Native export and live prototype inspected after toolbar entry; automatic ready transition confirmed|
| Paper LBO is not connected |91:15328|Native export inspected; recovery destinations validated, not clicked in this bounded pass|

These states reuse the existing Coach status structure but use source-backed48px BookOpen/Calculator vectors,1.5stroke and muted icon color. Books has no Interview Coach mode bar; Paper LBO retains its72px Question Bank breadcrumb. Text and recovery instruction match src/components/coach/CoachWorkspace.tsx. No Coach PNG appears as the module status icon.

Sidebar Books entry and Question Bank Paper LBO toolbar enter the appropriate loading frame. Native AFTER_TIMEOUT0.6s advances to the existing loaded destination. This is a deliberately short prototype illustration, not a representation of real service readiness or the app's15second failure timeout. Failure states are independently addressable review frames; they do not randomly interrupt successful prototype navigation. Reconnect→loading→ready was actually exercised for Books.

Find jobs dark84:14985 / light84:14992 now has zero selected-tab strokes and zero effects: clean selection fill and brand text, no bottom line. Existing1440×900 native geometry remains. A third, long synthetic QA job row provides actual overflow in the176px list viewport (content312px); only that list scrolls. The fixed footer ends at589px within its614px dialog. Live dark prototype scrolling reached the long third row while the filters/footer stayed fixed, and Cancel still closed the dialog. Light native counterpart was visually inspected. The app's separate720/768height confirmation is owned by the implementation agent; no new responsive Figma frame was requested.

Evidence: evidence/books-loading.png, books-unavailable.png, paper-lbo-loading.png, paper-lbo-unavailable.png. Updated evidence/resume-color-find-jobs-dark.png and resume-color-find-jobs-light.png show the line-free selected fills. Scripts35-module-lifecycle.js and36-job-list-scroll.js record the native changes.

Bounded target audit in lifecycle-target-audit.json: loading frames have incoming connections, new outgoing targets all resolve; zero missing destinations. Books/Paper LBO failure frames intentionally have no automatic incoming success-path link and can be opened directly for recovery review. No application source/build changes, licensed book pages or private data uploads. Existing Figma simulation, font and backend limits remain.
