# Question Tiers: Review Backlog

What's left to settle about the per-role question ratings in `src/data/askTiers/` (the current
ratings and their counts are in [CURRENT_STATE.md](CURRENT_STATE.md#content-and-data-model)). Every
topic has a first pass, tagged to the sizing rule and the tagging rubric. This file collects what
that pass couldn't settle: questions the bank is missing, product decisions, and judgment calls for
an instructor.

Tick an item off in the same commit that settles it. Except for the retag section, the items below
are as of October 5, 2026, before the 2026-10-14 retag, and use the old names: **M** is must-know
(now Always asked) and **e** is essential (now Often asked).

## Status, 2026-11-08 (against `03e13f09` and `src/data/askTiers/`)

The 2026-10-14 retag changed many ratings and merged 252 questions (`src/data/merged.json`), so
parts of the older notes below no longer match the data. Checked:

- **Questions to write:** done. BEH-155 "Why hedge funds?", BEH-156 "Why FP&A?" and BEH-157 "Why
  restructuring?" exist (`src/data/questions/bh-story.json`), each Always asked for its own role.
  "Pitch me a stock." is MKT-51 in Markets (Always for HF/ER, Often for IB and S&T), not a
  Behavioral question.
- **Sizing weights and anchors:** superseded by the per-role category shares approved 2026-10-14
  (`ask-tiers/shares.md`); the anchor-topic rule is no longer used.
- **Near-duplicates already merged:** FM-1 into ACC-21, FM-2 into ACC-4, VAL-36 into VAL-43, VAL-101
  and VAL-56 into VAL-33, VAL-110 into IND-3, MA-71 into MA-25, EV-69 into MKT-57, EV-140 into
  IND-91, IND-76 into MA-54, VAL-5 into LBO-12, MA-130 into MA-72, ACC-93 into FM-5, ACC-217 into
  IND-104. LBO-21 and EV-10 are still separate questions.
- **Ratings that changed:** BEH-2 is now Always asked for every role (no longer untagged); BEH-21 is
  Often asked for every role; BEH-10 is Always asked for every role; EV-5 is Always asked for IB, PE
  and RX; EV-8 is on no role's list; VAL-6 and EV-10 are Often asked for S&T; IND-113 is Often asked
  for HF/ER only; VAL-26 is Rarely asked for PE and FP&A.
- **Not rechecked:** the other items below, the empty-slot and budget counts, and the review page.
  Treat each unticked item as open until it is checked against the current ratings.

- **Review page:** https://claude.ai/artifact/UWBvBjbq3E3qVE1WVNRLtp (each role's list per topic, with
  the reason for every tag; private until shared)

---

## Questions to write

The bank has no question for these, so no role's list can include them.

- [x] "Why restructuring?" Added as BEH-157 (Restructuring uses BEH-49 as well).
- [x] "Why hedge funds / equity research?" Added as BEH-155 (HF/ER also uses BEH-96 and BEH-24).
- [x] "Why FP&A?" Added as BEH-156.
- [ ] "Pitch me a stock" as a Behavioral question. Markets has MKT-51, which is Always asked for HF/ER.

## Decisions for the product

- [ ] **Sizing weights and anchors.** Weights are high 3 / medium 1.5 / low 0.5 / varies 1, and each
      role but IB has one anchor topic counting double (PE: LBO, RX: EV, HF/ER: Valuation, FP&A:
      Modeling, S&T: Markets). These are first guesses.
- [ ] **Sector lists for Industry.** About 120 Industry questions are sector-specific (SaaS, FIG,
      REITs and real estate, healthcare, retail, industrials, energy, TMT) and on no role's list. A
      "which group are you interviewing with" choice could add a sector's questions to the list.
- [ ] **Near-duplicates in the bank itself.** Tagging found the same question asked in two topics
      (e.g. FM-1 and ACC-21 on how the statements link; FM-2 and ACC-4 on $10 of depreciation;
      LBO-21 and EV-10 on the capital structure). Only one of each is on any list, but the bank
      still holds both. Merge them, or leave them for browsing?
- [ ] **Empty must-know slots.** Light topics may leave their one must-know slot empty (the sizing
      rule allows it). IB, PE and RX have no must-know brainteaser; HF/ER, FP&A and S&T have no
      must-know LBO question; FP&A has no must-know M&A or Markets question; S&T has no must-know M&A
      or Modeling question. Confirm that's intended.
- [ ] **Under budget after de-duplication.** Removing cross-topic duplicates left some topics short of
      their sizing-rule budget: RX Accounting 5 must-know (budget 6), RX LBO 2 (3), PE Valuation 5
      (6), HF/ER EV 5 (6), HF/ER Valuation 12 (13), HF/ER Markets 5 (6), FP&A Modeling 16 (17), FP&A
      Valuation 12 on the list (13). Top them up, or accept the smaller lists?

## Concept maps

Every topic now has a concept map (`src/data/concepts/`). Accounting's was audited; the other nine
are a first pass, checked by a validator and for cross-topic duplicates but not by an instructor.

- [ ] **Review the nine newer maps,** starting with the concepts behind must-know questions (they
      drive Study Sessions' For you and weak spots).
- [ ] **Close calls left as separate concepts:** val-irr-limits vs lbo-irr-limitations (IRR math vs
      sponsor gaming of IRR), ev-leveraged-recap vs lbo-dividend-recap, lbo-diligence vs
      ma-due-diligence, working-capital-peg vs ma-nwc-peg-mechanics.

## Instructor review

Instructors review **must-know** first: about 45 per role. Each item below is a call the tagger
made that's worth a second opinion.

### The 2026-10-14 retag from Scott's version (imported 2026-10-16)

- [ ] **Every rating was redone by agents** to per-role targets (Investment Banking: 63 always, 146
      often, 124 rarely asked), and 252 near-duplicate questions were merged into others. Neither
      has had an instructor's review. Method, shares and borderline calls:
      [ask-tiers/retag-notes.md](ask-tiers/retag-notes.md), [ask-tiers/shares.md](ask-tiers/shares.md).
- [ ] Open from that retag: possible doubles in one role's prep (RX: EV-44 and IND-38; IB / PE:
      VAL-150 and LBO-11), two half-finished merges (ACC-93, ACC-217; PIK in three places).
- [ ] The notes below predate the retag; check each against the new ratings before acting on it.

### Accounting and LBO (the pilots)

- [ ] Every Accounting and LBO tag is a first pass by one tagger; the pilots were meant to test the
      design, not settle the content. Review all must-know picks for both topics.

### EV / Equity Value / Capital Structure

- [ ] **RX: EV-139 (recovery waterfall) and EV-140 (fulcrum security) are must-know** although
      they're hard, because Restructuring is anchored here. If they drop to essential, EV-86 (PIK)
      and EV-99 (market vs book value of debt) are the natural replacements.
- [ ] **IB: EV-5** (raise $100M of debt, hold it as cash) is must-know for IB only.
- [ ] **S&T: credit-leaning must-know** (EV-10, EV-69, EV-8). EV-8 (why debt is cheaper than equity)
      is must-know for S&T, essential for IB, PE and FP&A, and off the RX and HF/ER lists.
- [ ] **FP&A's fourth must-know** is EV-19 (buyback vs dividend); EV-41 (cost of capital) and EV-114
      (reinvest vs return capital) are the alternatives.

### Valuation

- [ ] **RX: VAL-175** (why a DCF breaks for distressed companies) is essential; consider promoting it
      over VAL-1.
- [ ] **HF/ER's 12 must-know** (budget 13) lean on banking basics in places. VAL-54 (trailing vs forward
      multiples) and VAL-192 (reverse DCF) are the next candidates.
- [ ] **S&T: VAL-6** (walk me through a DCF) is must-know; it could drop to essential in favor of
      VAL-20 or VAL-8.
- [ ] **IRR and CAGR questions** (VAL-5, 26, 39, 72, 74 and others) are off PE's list because LBO
      already covers them (LBO-12, 13, 14, 24). Only VAL-5 is tagged (essential for FP&A and S&T);
      VAL-26, 39, 72 and 74 are on no role's list. FP&A's capital budgeting picks are VAL-38
      (must-know), VAL-40 and VAL-160.
- [ ] Near-duplicate picks to confirm: VAL-36 over VAL-43, VAL-113 over VAL-229, VAL-33 over VAL-101
      and VAL-56, VAL-12 over VAL-11, VAL-110 over VAL-94 and VAL-60, VAL-10 over VAL-133, VAL-66 over
      VAL-149.

### M&A

- [ ] **PE has no merger model or accretion/dilution question.** Its list leans on private-deal
      mechanics (diligence, add-ons, working capital peg, earnouts). Should MA-8 (merger model, IB
      must-know) replace one?
- [ ] **IB: MA-71** (which is cheapest: cash, debt or stock) was kept over MA-25 (how do you compare
      their cost) as a near-duplicate.
- [ ] **RX: MA-7** (why divest a business) is must-know; essential may be enough.
- [ ] **Merger-arb questions** (MA-130 for HF/ER and S&T, MA-158 for HF/ER) assume event-driven funds and arb desks;
      generalist interviewers may not ask them.

### Financial Modeling / Excel Logic

- [ ] **HF/ER's third must-know** is FM-5 (working capital); FM-48 (top-down vs bottom-up revenue) is
      the alternative.
- [ ] **RX's sixth must-know** is FM-50 (forecasting interest). PIK (FM-131) and the revolver formula
      (FM-128) are essential because they're hard.
- [ ] **FP&A: FM-18** (reviewing someone else's model) is must-know; FM-62 (SUMIFS) and FM-127
      (fixed vs variable costs) were close. FP&A has 16 must-know Modeling questions, one under its
      budget of 17, so either could fill the gap.

### Corporate Finance / Markets

- [ ] **PE: MKT-40** (why HY bonds over more term loans in an LBO) is must-know although EV-70 (loans
      vs HY) is also on PE's list. If it's a duplicate, PE has two Markets must-know.
- [ ] **PE and RX must-know lists here are short** (3 each) because their credit questions sit in EV.
      Confirm absolute priority and recoveries are covered there for RX (EV-44, EV-139).
- [ ] **S&T has nothing from cm-equity** (IPO, ECM). Equity-desk candidates might want MKT-146 (block
      trade), MKT-27 (short sale) or MKT-23 (long/short).

### Brainteasers

- [ ] **S&T's list is almost all probability and expected value.** Classic logic puzzles are off: 25
      horses (BT-91), bridge crossing (BT-27), 12-ball weighing (BT-168). Swap any in for BT-41 or
      BT-166?
- [ ] **IB has no must-know brainteaser.** If one is wanted, BT-1 (market sizing approach) is the
      pick.

### Industry / Deal Judgment

- [ ] **S&T's two must-know** (IND-113 cyclicality, IND-76 acquirer's stock falls) are weaker than
      other roles'; consider dropping one or both to essential.
- [ ] **RX's list is distress questions** from one sector lesson (IND-8, 66, 65, 67, 92, 135),
      treating distress as Restructuring's industry.

### Behavioral / Practical Judgment

- [ ] **BEH-2 ("Tell me about yourself") is untagged** as a duplicate of BEH-1 ("Walk me through your
      resume"). Interviewers ask it as a separate prompt; add it back as essential?
- [ ] **BEH-21 (greatest weakness) is must-know for every role** although it's rated hard.
- [ ] **BEH-10 ("Any questions for me?")** is must-know for IB, RX, FP&A and S&T but essential for PE
      and HF/ER, where other questions took the slot.

### Cross-topic duplicates

44 tags were removed where the same idea sat on one role's list twice (the rule is in the rubric).
These were the closest calls:

- [ ] ACC-67 removed in favor of EV-86 for RX (both define PIK).
- [ ] ACC-102 and LBO-32 removed in favor of EV-39 for RX (the same list of credit metrics).
- [ ] LBO-76 removed in favor of FM-34 for PE (returns drivers vs sensitivities).
- [ ] VAL-194 removed in favor of EV-97 for RX (pensions as a debt-like item).
