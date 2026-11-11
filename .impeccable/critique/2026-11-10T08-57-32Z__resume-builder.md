---
target: Resume Builder (resume-builder/ embedded in the Wall Street Prep app)
total_score: 21
max_score: 40
na_heuristics: 
p0_count: 1
p1_count: 3
timestamp: 2026-11-10T08-57-32Z
slug: resume-builder
---
Method: dual-agent (A: a9db9ccf11eb753ea · B: ab4ddd99c703547a8)

Target: Resume Builder (resume-builder/ embedded in the Wall Street Prep app): library, editor, Coach, Design, Review, job match, export. Light and dark, 1440 / 1280x720 / 375 / 320. Checked on the live Render site at commit c666acae.

## Design Health Score

| # | Heuristic | Score | Key issue |
|---|---|---|---|
| 1 | Visibility of System Status | 2 | "to fix" counts change silently when the AI grade lands; job match sat on "Loading openings…" for over 17 s |
| 2 | Match System / Real World | 2 | "Judged as" offers Marketing, Design and Software engineering in a banking product; three different scores for one resume |
| 3 | User Control and Freedom | 3 | Undo, versions and Escape work; Review does not toggle closed, and toggling Edit document adds a phantom Undo step |
| 4 | Consistency and Standards | 2 | "Judged as" opens upward while every other picker opens down; check icon on the selected Finance template |
| 5 | Error Prevention | 2 | Restore backup overwrites everything with no confirm; Download from the library preview skips the export checks |
| 6 | Recognition Rather Than Recall | 2 | Six unlabeled icons per bullet; a pencil click is needed before typing |
| 7 | Flexibility and Efficiency | 2 | No shortcuts for the common bullet actions; every edit is click-heavy |
| 8 | Aesthetic and Minimalist Design | 2 | 88 controls in Design; three nested boxes per bullet; about 12 controls and three scores in a 360px column |
| 9 | Error Recovery | 2 | "The objective score is capped at 59" gives no action; startup failure says only "could not open" |
| 10 | Help and Documentation | 2 | Score parts show earned/max but drop their explanation |
| **Total** | | **21/40** | **Acceptable** |

## Design Specificity Verdict

LLM assessment: the shell is this product (navy dark theme, Prep Cyan, house focus ring, safe AI). The inside is a generic resume builder not cut down for a banking student: non-finance fields in "Judged as", 24 colour swatches, a numeric score that does not match the app's bands.

Deterministic scan: resume-builder/app/index.html 0 findings (degraded run, HTML parser modules missing, undercount); src/components/resume/ResumeBuilder.tsx 0; src/components/coach/ResumePicker.tsx 2 advisory font-size notes (lines 25, 74), both false positives inside DESIGN.md ranges.

Visual overlays: none; the site's CSP (script-src 'self') blocks injection.

Measured and clean: 0 text contrast failures in either theme, no horizontal overflow at 375 or 320, no side stripes, no visible "WSP", all menu items 44px, visible focus on every stop.

## Priority Issues

1. [P0] Review's issue list is unreachable on a laptop. At 1280x720 `#review-detail-scroll` is 0px tall with 1,034px of content; `#panel-score` and `#inspector` are overflow hidden; the wheel scrolls nothing. At 1440x900 the list is 120px. Fix: make the panel one scrolling column with a compact score header and the list taking the rest (through scripts/resume-app.patch or resume-builder/embedded.css). Command: /impeccable layout.
2. [P1] The score does not add up. Ring 71, parts sum to 70, AI quality grade 69 (79 earlier with no edits). Rows come from analysis.issues, not the banker findings that set 80% of the score. "Judged as" lists non-finance fields. Fix: one score, parts that sum to it, rows from the rules that set it. Command: /impeccable clarify.
3. [P1] Editor column too narrow and nested. 347px panel, 185px bullet text, three nested boxes, six icons per bullet, pencil click before typing. Fix: flatten to one level, click text to edit, fold bullet actions into one menu. Command: /impeccable distill.
4. [P1] Design panel overloaded. 88 controls, 12 accent + 12 link colours; swatches under 3:1 against the panel (dark: Ink 1.29, Navy 1.46, Slate 1.41, Purple 2.99; light: Teal 2.06, Amber 2.03, Green 2.57). Fix: template, font, accent, density first; rest under Advanced; outline swatches. Command: /impeccable distill.
5. [P2] Job tailoring slow and inconsistent. "Loading openings…" over 17 s with no way forward. Fix: cached openings at once, clear failure state, retry. Command: /impeccable harden.

## Persona Red Flags

- Jordan (first-timer, 13-inch laptop): opens Review, sees 71 and "Fix resume with AI", cannot find what is wrong.
- Alex (power user): each bullet needs a pencil click; no shortcut for hide, copy or rewrite.
- Casey (phone): bullet text wraps in about 60% of the card; "Judged as" opens upward at 375 wide.

## Minor Observations

- "Judged as" opens upward at 1440 (about 300px free below) and at 375.
- Coach starters fill the composer instead of sending.
- Skeleton loaders on startup (resume-builder/app/styles.css:176-179).
- Selected picker options are weight 600, not bold.
- Library card titles clamp to two lines (styles.css:2495-2497, 2457-2458); no overflow with current data.
- Coach change card truncates bullet text with a literal "…"; Coach focus chip clips (styles.css:2759).
- Email and address values scroll inside a 153px input at 1440.
- Library buttons and search 40px tall; pane resizers 8px wide; 32x32 font controls in the Edit document toolbar.
- No aria-expanded on library card and section action buttons; no aria-pressed on Preview and Review.
- Mid-word break at 720 wide.
- Reported by assessor B twice, not reproduced by the lead in one try: Escape on a library card menu also closes the library dialog.
- Startup waits on requestAnimationFrame with a 20 s timeout (startup.mjs), so the app can fail to open in a hidden tab (seen by assessor B; lines 19 and 25 confirmed in code by the lead).

## Questions to Consider

- Should the Resume score be a band like every other result in the app?
- Does a banking student need 24 colours, or three good templates?
- What if Review were the list of fixes, with the score as a small header?
