---
target: Resume Builder library and editor chrome
total_score: 21
max_score: 40
na_heuristics: 
p0_count: 0
p1_count: 3
timestamp: 2026-10-10T16-59-18Z
slug: resume-builder-embedded-css
---
Method: dual-agent (A: design review · B: detector + measurements). Browser overlay blocked by the page CSP (script-src 'self'); the skill's bundled detect.mjs lacked its parser modules, so B reran it with a full-parser copy (25 static findings, upstream index.html without embedded.css).

## Design Health Score (before fixes)
| # | Heuristic | Score | Key issue |
|---|---|---|---|
| 1 | Visibility of system status | 3 | Tab count stays "20" on an empty search; disabled AI buttons render at full opacity |
| 2 | Match system / real world | 2 | Every select shows a pencil; "×" as the line-height unit |
| 3 | User control and freedom | 2 | Download switches to preview and collapses the editor pane |
| 4 | Consistency and standards | 1 | Three tab treatments, 22/12/10/8px button radii, Delete red in one menu and ink in the other |
| 5 | Error prevention | 2 | Card More menu focuses "Delete resume" on open (Default resume is disabled) |
| 6 | Recognition rather than recall | 3 | Section rows: 4 icon-only actions |
| 7 | Flexibility and efficiency | 2 | 12-item More menu repeats actions found elsewhere |
| 8 | Aesthetic and minimalist design | 1 | Green fills, boxed section cards, 16px chrome type, blue-tinted shadows |
| 9 | Error recovery | 3 | Empty search offers Clear search; honest AI-unavailable copy |
| 10 | Help and documentation | 2 | No inline help for Design controls |
| **Total** | | **21/40** | **Acceptable** |

## Priority issues
- [P1] Large green fills: New resume, Download, Create blank resume, Create new job all inherit --button-primary-bg = green --color-action.
- [P1] Pencil arrow on 32 of 34 selects (embedded.css select rule); Design-tab selects have no boundary.
- [P1] Card More menu focuses Delete on open; editor Delete is ink, library Delete is red.
- [P2] Editor chrome: blue-tinted resting shadows (.workspace-bar, selected tab), upstream blue-grey fills (#f0f4f6, #f1f4f6, rgba(234,240,243,.7), #E5ECEF), boxed section rows, 16px chrome type.
- [P2] Library header/layout off-sibling: no page icon, 1480px column, 48px buttons, 3px green tab bar, borderless search, green "Tailor for job" on every card.
- Token drift: library/editor :root diverged from src/index.css (ink, ink-strong, muted, borders, row, brand-soft, focus, control border, dark brand/soft/focus); only #crm-workspace mirrored the app.

## Persona red flags
- Alex: 12-item More menu, Download collapses the editor, Review and editor mutually exclusive.
- Sam: focus lands on Delete; editor More menu doesn't move focus in; 3px off-token focus ring; disabled AI buttons not dimmed.
- Casey: library header ~220px before search at 390; dark back button a white disc; Download a mint circle.

## Questions
- Does the Design tab need a number field beside every slider inside one 1,338px card?
- Is there a real "key action in a flow" here that earns Bankers' Green, or was green inherited from upstream's mint?
