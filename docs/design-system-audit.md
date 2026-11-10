# Design system audit

2026-11-02, branch `claude/home-bento`. Web (`src/`) and native (`Apple/`), read in full by two
auditors, key claims re-checked by hand, live site looked at on desktop and phone width. Fixes
below were made in the same pass; everything else needs a decision or a larger sweep.

## Summary

|                     | Web                                                                                                       | Native                                                                                                           |
| ------------------- | --------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| Components reviewed | 22 shared pieces, 79 component files                                                                      | ~45                                                                                                              |
| Issues found        | 38                                                                                                        | 27                                                                                                               |
| Score               | **66/100**                                                                                                | **68/100**                                                                                                       |
| Strong              | Color tokens (71, all with dark twins), motion tokens, buttons (`buttons.ts`, 150 uses), bands not scores | Colors (66 tokens tested against the CSS), no glass, menus open down, no clipped text, Home redesign files clean |
| Weak                | No type, radius, shadow or breakpoint tokens; 2 to 10 copies of each shared pattern                       | Type, spacing and corners half-migrated; duplicate toasts, rows, chevrons, cards                                 |

## Token coverage

| Category | Web                                                                                   | Native                                                                            |
| -------- | ------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| Colors   | ~25 hex in TS/TSX, nearly all illustration art                                        | 4 `Color(red:)` (art, paper), 8 literal black shadows                             |
| Type     | 497 `text-[Npx]` in 21 sizes (13px ×192, 14px ×119); no `--text-*` tokens             | 247 `.inter(…size:)` vs 348 `.textStyle`; sizes 14 and 16 (74 uses) have no style |
| Spacing  | Tailwind scale, 40 arbitrary offsets (47px, 74px)                                     | ~480 padding and ~390 stack literals vs ~320 `Space.*`                            |
| Radius   | Tailwind defaults; names clash with DESIGN.md (`rounded-lg` is 8, the doc's lg is 12) | 94 literals (web scale) vs 72 `Corner.*` (redesign scale)                         |
| Shadow   | `shadow-lg` ×20 differs from the documented `0 8px 24px`                              | 12 sites, no elevation token                                                      |
| Motion   | 5 durations + 1 easing; 10 literals                                                   | `Motion.*` ×220, 20 literals                                                      |

## One way to do each job

| Job                     | Canonical                                             | Copies still around                                                                         |
| ----------------------- | ----------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| Chosen option in a list | Native `ChoiceRow` (new), web `aria-checked` tint     | Native: hand-rolled in sidebar, filters, Paper LBO, Networking, Welcome, Report a problem   |
| Menus                   | Web `ActionMenu` / `FilterMenu`; native `.actionMenu` | Web: 10 implementations, 8 hand-rolled dismiss listeners, 4 arrow-key copies                |
| Dialogs                 | Web `Modal` / `DialogCard`                            | Web: 4 raw `<dialog>`, 6 popovers, 5 backdrop recipes                                       |
| Cards                   | Web `Panel`; native `homeGroupCard` / `HomeTile`      | Web owner `Card` + 27 inline; native 31 inline, `.surface` and `.card` used interchangeably |
| Toasts                  | none                                                  | Native: 3 looks (streak, badge, Resume)                                                     |
| Fields                  | none                                                  | Web: 41 controls, 21 copies of the border classes                                           |
| Search                  | Web `ListSearch`; native `.searchable`                | Web 4, native 2 hand-built                                                                  |
| Empty states            | Web `EmptyList`; native `EmptyState`                  | Web owner `Empty` ×18 + ad hoc                                                              |
| Chevron                 | Native `HomeChevron`                                  | ~8 sizes and colours outside Home                                                           |

## Fixed in this pass

| Issue                                                                                                                                 | Fix                                                                                        | Checked                                   |
| ------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ | ----------------------------------------- |
| Check icons on chosen options (native: add-section sheet, experience grouping, template badge, Resume chat history)                   | One shared `ChoiceRow` (bold Prep Cyan on Brand Soft, no check); the role list uses it too | Builds; Profile role list looks unchanged |
| Bare × closes in four Resume sheets                                                                                                   | `SheetClose`, as every other sheet                                                         | Builds                                    |
| Dead code: `Panel`'s list and GroupBox modes, `PanelRows`, `HomeRow`'s unused icon                                                    | Deleted; Score trend uses `HomeTile`                                                       | Tests pass                                |
| Two chevrons on the new Home                                                                                                          | `HomeRow` uses `HomeChevron`                                                               | Builds                                    |
| Stale "system checkmark" comments                                                                                                     | Rewritten                                                                                  | n/a                                       |
| Web text colors under 4.5:1 (answer timer, Clear filters, voice error)                                                                | `text-weak` / `text-shaky`                                                                 | Timer test updated, passes                |
| Sidebar row menu flipped up near the screen's foot                                                                                    | Always opens down, scrolls inside if short                                                 | Typecheck passes                          |
| Filters menu rows had no focus ring (same as hover)                                                                                   | Ring restored                                                                              | Tests pass                                |
| Two fields bordered at 1.3:1                                                                                                          | `control-border`                                                                           | Typecheck passes                          |
| Dark-mode scrims turned the page lighter (Ink Strong is near-white in dark)                                                           | A black 35% veil                                                                           | Not seen in a browser                     |
| DESIGN.md drift (native type sizes, corners, spacing, gutter, tab bar, form controls; web menus rule, "truncates" lines, shadow note) | Updated; native gets a shared-pieces table                                                 | TokenTests pass                           |

## Needs a decision

| #   | Decision                                                                                                                                  | Why it matters                                      | Size                       |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------- | -------------------------- |
| 1   | One type scale: web `--text-*` tokens (~8 steps for 21 sizes), native steps for 14 and 16 pt or snap them                                 | Biggest source of drift on both sides               | Large sweep, shifts pixels |
| 2   | One corner scale: native `Corner` (10/14/20/24/26) or the web's 6/8/12/16/22                                                              | Old native screens look different from the new Home | Mechanical once chosen     |
| 3   | One toast look (native ×3) and an error/status message component (web)                                                                    | Same message, three looks                           | Small                      |
| 4   | A shared field kit and `IconButton` on the web                                                                                            | 21 copies of field classes, 4 icon-button radii     | Medium                     |
| 5   | Sidebar footer menus (Profile, Demo) opening up; Applications multi-select check boxes                                                    | House rule exceptions                               | Tiny                       |
| 6   | Path's bold text, gradient banner and looping bob; spring overshoot in the question deck                                                  | DESIGN.md says no bold, gradients or bounce         | Small                      |
| 7   | Owner Command Center shows `x/10`; "Start WSP Workspace.command" shown to users                                                           | Bands and naming rules                              | Tiny                       |
| 8   | Static guards in `check.sh` / a native `DesignRulesTests` (hex, `truncate`, "WSP", upward menus, `.inter` below 13, `minimumScaleFactor`) | Stops drift coming back                             | Small                      |

Parked, not dead: `BuildSessionPanel`, `StartSessionButton`, `HowCoachingWorks`, `RolePriority` and
the old `components/FilterMenu.tsx` are switched off on purpose (App.tsx), so they stay.

## Where to look

- Web: tokens in `src/index.css`; `Panel` in `src/components/report/Dashboard.tsx`; buttons in
  `src/components/shared/buttons.ts`; menus in `src/components/shared/ActionMenu.tsx`.
- Native: `ChoiceRow` in `Apple/Shared/Design/Controls.swift`; `Corner` and `Space` in
  `Apple/Shared/Design/Spacing.swift`; token tests in `Apple/Tests/TokenTests.swift`; the rules in
  `Apple/DESIGN.md`.
