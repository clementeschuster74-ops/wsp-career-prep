---
target: Home screen
total_score: 27
max_score: 40
na_heuristics: 
p0_count: 0
p1_count: 2
timestamp: 2026-11-09T21-55-15Z
slug: src-components-home-home-tsx
---
Method: dual-agent (A: design-review sub-agent · B: detector sub-agent), plus a parent layout pass at 1440x900.

## Design Health Score

| # | Heuristic | Score | Key issue |
|---|---|---|---|
| 1 | Visibility of System Status | 3 | Level, streak, bands clear; ~2s blank on reload |
| 2 | Match System / Real World | 3 | "Start mock" under "Your Story" is vague; "1 session" unlabelled |
| 3 | User Control and Freedom | 3 | Fine |
| 4 | Consistency and Standards | 2 | "Analyst" overall vs "Managing Director" per topic; mocks listed under "Study" |
| 5 | Error Prevention | 3 | Little to break |
| 6 | Recognition Rather Than Recall | 3 | Fine |
| 7 | Flexibility and Efficiency | 3 | Whole-row targets, deep-linked stats |
| 8 | Aesthetic and Minimalist Design | 2 | 10 sections, repeated actions, empty tiles, 205px dead band |
| 9 | Error Recovery | 3 | "Interview has passed / Update the date" is good |
| 10 | Help and Documentation | 2 | The level (i) is the only help |
| **Total** | | **27/40** | Good, with real issues |

## Design Specificity Verdict

LLM: the top is authored (mascot hero, 3D cyan button, level bar, bands). The middle tiles (Quick actions, Upcoming, Achievements, Weekly goal) and the lower half read as a generic analytics dashboard.

Deterministic scan: layout scope clean (0). 21 advisory `design-system-font-size` findings (14/17/19/26/32px off the DESIGN.md type ramp) in Home.tsx (218, 458, 469, 583, 585, 654, 660, 724, 748, 759, 805), PathMap.tsx (135, 140, 285), Upcoming.tsx (152, 162, 199, 202, 271, 311, 325). Browser overlay: 2 anti-patterns ("ai color palette", "Cyan neon text on dark background"): false positive, Prep Cyan is the approved palette.

## What's Working

- One dominant hero action at every width.
- "Your progress" never peeks in cut off (min-height at Home.tsx:171).
- Weak spots pair a concept with one fix verb; results are bands.

## Priority Issues

- [P1] Four "next step" lists (hero, Quick actions 3, Study 5; mocks launchable from 4 places). ~25 targets on the first screen. Fix: one hero + one "Up next" queue; mocks only in the hero. Command: /impeccable layout, /impeccable distill.
- [P1] Six equal tiles in two rows of three: the hero is no bigger than Quick actions, no reading order after it. Fix: asymmetric grid, hero leads, narrow rail supports. Command: /impeccable layout.
- [P2] First screen ends at 695 of 900px, then 205px empty. Fix: bring Weak spots (now at y=976) into the first screen. Command: /impeccable layout.
- [P2] Achievements and Weekly goal stretched to 310px for "11 of 26" and a "0 of 20" ring. Fix: compact both into a rail or the stat strip. Command: /impeccable layout.
- [P2] Mobile ~3650px, weak spots ~1800px down; score-trend bars and By topic rows under 44px. Fix: reorder hero, Up next, Weak spots, rest; 44px rows. Command: /impeccable adapt.
- [P3] Study list has a box inside its card; Quick actions rows do not. Fix: one row style. Command: /impeccable polish.

## Persona Red Flags

- Phone user: two Start-mock buttons a thumb apart; mascot dims behind the title at 375px; weak spots 1800px down.
- First-timer: "Your Story" and "10 to Associate" unexplained; 7 nav + 10 Home sections.
- Power user: By topic links good; no sort or shortcuts.

## Minor Observations

- Welcome screen (the "log-in"): headline top-left, three same-weight buttons, lower 55% empty, no brand presence.
- Sparkle greeting spends first-screen height.
- "This week: no scored drills" reads as nagging.
- Type sizes 12-13.5px in weak and mock rows.

## Questions to Consider

- If "Always a next step" is the principle, why do four things claim to be it?
- Is Home a dashboard to read or a launcher?
- Why is the weakest data the most recessive thing while a zero-value ring gets prime space?
