# WSP Interview Prep: Content and Relevance Architecture

How questions, concepts, study sessions and mock interviews relate to each other and to the role a
student is preparing for, and how the app decides what to show a student first. It covers how
things work today, what's wrong with that, and the proposed design. Read it alongside
[PRODUCT_OVERVIEW.md](PRODUCT_OVERVIEW.md).

- **Status:** built. Every question has a first-pass tier for each role (`src/data/tiers/`) and
  every topic has a concept map (`src/data/concepts/`), both awaiting instructor review. The Question
  Bank opens on your list, the Report Card measures against it, mock interviews draw from it, and
  Study Sessions' For you recommends sessions teaching your weak spots, then ones you've started,
  then the ones whose concepts cover the most of it. The old frequency tags are gone from the data.
  Students see the tiers as **Always asked** (must-know) and **Frequently asked** (essential).
- **Open review items:** [TIER_REVIEW.md](TIER_REVIEW.md) (questions to write, product decisions,
  and judgment calls for instructors).
- **Last updated:** October 5, 2026

---

## Contents

1. [The problem](#the-problem)
2. [How it worked before](#how-it-worked-before)
3. [What's wrong with that](#whats-wrong-with-that)
4. [The proposed design](#the-proposed-design)
5. [What each screen shows](#what-each-screen-shows)
6. [Decisions](#decisions)
7. [Sizing rule](#sizing-rule)
8. [Tagging rubric](#tagging-rubric)
9. [Pilot results](#pilot-results)
10. [How to get there](#how-to-get-there)
11. [Open questions](#open-questions)
12. [Glossary](#glossary)

---

## The problem

The Question Bank has 2,020 questions. That's what makes it comprehensive, and it's also the
problem: no student is going to work through 2,000 questions, and filters still leave them deciding
what matters. The app should lead with **what you need for your role and interview**, with
**everything** one step behind it.

Mock Interviews already do some of this with suggested interviews. But each part of the app decides
what matters in its own way, so what the Question Bank points you to, what Study Sessions
recommend, what mock interviews test, and what the Report Card measures don't line up. That leaves
gaps: you can be tested on questions you were never pointed to.

The fix is **one definition of what matters, set per role, that every screen reads.**

---

## How it worked before

This section records the starting point the redesign replaced.

### The content

```
Role ──(priority per topic: high / medium / low)──▶ Topic (10)
                                                      │
                                 ┌────────────────────┴──────────────┐
                                 ▼                                   ▼
                     Study session (lesson)                   Question (2,021)
                                 ▲                          difficulty, frequency
                                 │                                   │
                                 └──── question.lesson ──────────────┘
                                                                     │
                     Concept ◀──── each key point tagged with one ───┘
                     (Accounting only)
```

| Entity             | What it is                                                         | Where it lives                                                       |
| ------------------ | ------------------------------------------------------------------ | -------------------------------------------------------------------- |
| **Role**           | One of six: IB, PE, Restructuring, HF/ER, Corporate FP&A, S&T      | `ROLES` in `src/data/curriculum.ts`                                  |
| **Topic**          | One of ten chapters: Accounting, EV, Valuation, M&A, LBO, …        | `CHAPTERS` in `src/data/curriculum.ts`                               |
| **Topic priority** | How much each topic matters for each role: high, medium, low       | `P` grid in `src/data/curriculum.ts`, from the Red Book's role table |
| **Question**       | Question, ideal answer, key points, difficulty, frequency          | `src/data/questions/*.json`                                          |
| **Study session**  | An AI-tutored lesson, grouped into sections within a topic         | `src/data/chapters/*.ts`                                             |
| **Concept**        | One idea a student must understand, e.g. "how the statements link" | `src/data/concepts/*.json` (Accounting only)                         |
| **Mock interview** | A run of questions sampled from the bank. No content of its own    | `src/data/mock.ts`                                                   |

How they connect:

- **Role → topic** is the only link to the role. Nothing below the topic knows about roles.
- **Question → study session:** each question names the session that covers it (`lesson`, plus
  optional `lessons`).
- **Question → concept:** each scored key point on a question is tagged with the concept it tests
  (`tags` in the concept file).
- **Study session → concept:** a session's syllabus lists the concepts it teaches, in order
  (`syllabus` in the concept file).
- **Frequency** (always, often, sometimes asked) is one tag per question, the same for every role.

Concepts exist only for Accounting so far: 90 concepts and 12 session syllabi. Focus Areas
(`src/data/focus.ts`) uses them: missing the same concept across several drills marks it weak and
points to the session that teaches it.

### How each screen decides what matters

| Screen                    | Its rule                                                                                                | Code                    |
| ------------------------- | ------------------------------------------------------------------------------------------------------- | ----------------------- |
| Question Bank             | None by default. Topics sorted by priority, plus a "Core topics only" toggle and frequency filters      | `QuestionBank.tsx`      |
| Study Sessions, "For you" | Weak spots, then sessions in progress, then the first unstarted session in each core topic              | `src/data/forYou.ts`    |
| Mock interviews           | Topic priority × frequency weighting; short pools topped up with always- and often-asked core questions | `src/data/mock.ts`      |
| Report Card               | Always-asked questions in core topics (about 200 for IB), plus often-asked for the top level            | `src/data/readiness.ts` |

"Core" everywhere means a topic with `high` priority for the role.

---

## What's wrong with that

**1. Four definitions of "what matters."** They're close but coded separately, so the screens
disagree and gaps open between them.

**2. Frequency doesn't depend on the role.** A question tagged "always asked" is always asked for
every role. The clearest symptom: for Investment Banking, "Core topics only" grays out LBO /
Sponsors (priority `medium`), while the frequency filter still shows 26 LBO questions as "always
asked." Both claims can't be true for the same student.

**3. The frequency tags look quota-assigned, not real.** Every question file splits about 15%
always, 35% often, 50% sometimes:

| File                     |  Always |   Often | Sometimes |
| ------------------------ | ------: | ------: | --------: |
| LBO investing            |      13 |      30 |        44 |
| Valuation: intrinsic     |      14 |      34 |        47 |
| Brainteasers: estimation |       8 |      20 |        30 |
| Capital markets: macro   |       7 |      16 |        22 |
| **All 2,021 questions**  | **299** | **709** | **1,013** |

Nobody is asked 299 questions, and brainteasers aren't "always asked" as often as valuation. Every
rule in the table above rests on these tags, so none of them can be better than the tags.

**4. "Core" is all or nothing at the topic level.** A `medium` topic contributes zero questions to
"core," even when a few of its questions come up in nearly every interview for that role ("walk me
through an LBO" for IB).

**5. Concepts cover one topic of ten.** Everywhere else, recommendations fall back to the coarser
question → session link.

---

## The proposed design

### The model

```
                    ROLE
                      │  per-role tier on each question
                      ▼
   Question ── tests ──▶ Concept ◀── teaches ── Study session
   (what's asked)       (what you must know)    (how you learn it)
      │
      └── sampled by ──▶ Mock interview
```

- **Concepts are the knowledge.** The ideas a student must understand.
- **Questions are the test.** How interviewers check those ideas.
- **Study sessions are the teaching.** How a student learns them.
- **Mock interviews are the exam.** A sample of questions under interview conditions.

### Importance flows down from questions

Interviewers ask questions, so **the question is the only thing tagged with importance.** Everything
else derives from it.

| Level          | How its importance is set                                                           | Tagged or derived |
| -------------- | ----------------------------------------------------------------------------------- | ----------------- |
| Question       | A tier for each role: **must-know**, **essential**, or **other**                    | Tagged            |
| Concept        | Must-know for a role if any must-know question tests it; essential likewise         | Derived           |
| Study session  | Matters for a role in proportion to the must-know and essential concepts it teaches | Derived           |
| Mock interview | Draws mostly from the role's must-know and essential questions                      | Derived           |

The same question can sit in different tiers for different roles. "Walk me through an LBO" might be
essential for IB and must-know for PE.

Topic priority stays as an input to tagging and as a sort order, but it stops acting as an on/off
switch. A `medium` topic can still have must-know questions.

### Progress flows up from drills

This works in every topic, now that each has concepts:

```
drill a question → key points scored → concept strength → session to take, or questions to re-drill
```

Concepts are where the two directions meet. Importance comes down (role → question → concept →
session) and weakness comes up (drill → concept → session). A recommendation is a concept that is
**important for your role** and **weak or untried for you**.

### Your list

**Your list** is a role's must-know plus essential questions. It's the one set every screen reads.

| Tier      | Size per role  | Meaning                                | Use                                     |
| --------- | -------------- | -------------------------------------- | --------------------------------------- |
| Must-know | about 50       | You'll almost certainly be asked these | The one-week list; mocks lean on it     |
| Essential | about 100 more | Likely for your role                   | Must-know plus these is a 2–4 week plan |
| Other     | the rest       | In the bank, not on your list          | "All questions"                         |

Every role is budgeted the same totals, 50 must-know and 160 on the list, split across topics by
the [Sizing rule](#sizing-rule). After cross-topic duplicates were removed, roles have 44–48
must-know and 147–152 on the list. Progress reads as "38 of 47 always asked," not "38 of 2,020."

### In code

One module owns relevance, `src/data/relevance.ts`:

```ts
type Tier = 'must-know' | 'essential' | 'other'

tierOf(role, question): Tier
yourList(role): { topic, mustKnow, essential }[]  // topics in priority order
yourListFlat(role): Question[]                    // the same, flattened
conceptTiers(role): Map<conceptId, Tier>          // from the list questions that test each concept
sessionCoverage(role)                             // must-know and essential concepts in each session's syllabus
```

The Question Bank, Study Sessions, Mock Interviews and Report Card all read from it. The four rules
in [How each screen decides what matters](#how-each-screen-decides-what-matters) are deleted. The
labels students see (Always asked, Frequently asked) are `LIST_TIERS` in `src/data/questionMeta.ts`.

Data change: each question gets a per-role tier, replacing `frequency`. The pilots keep tiers in a
separate file per topic, `src/data/tiers/<topic>.json`, keyed by question number with a one-line
reason, so the question files are untouched while tiers are reviewed. Once they're settled they can
move onto the questions themselves:

```json
{
  "number": "LBO-1",
  "q": "Walk me through an LBO.",
  "tiers": {
    "Investment Banking": "essential",
    "Private Equity": "must-know",
    "Restructuring": "essential",
    "Hedge Fund / Equity Research": "other",
    "Corporate FP&A": "other",
    "Sales & Trading": "other"
  }
}
```

A role missing from `tiers` means `other`, so the files stay short.

---

## What each screen shows

Each screen gets the same two layers: **what you need first, everything else behind it.**

| Screen              | First                                                                                           | Behind it                         |
| ------------------- | ----------------------------------------------------------------------------------------------- | --------------------------------- |
| **Question Bank**   | Your list: one list, each row marked Always or Frequently asked, sorted by number by default    | All questions, topic by topic     |
| **Study Sessions**  | Sessions teaching list concepts you're weak on or haven't covered                               | The full library                  |
| **Mock Interviews** | Suggestions drawn from your list: what needs work, a weak-topic tune-up, always-asked not tried | Custom setup from the coordinator |
| **Report Card**     | Coverage and strength on your list's must-know, with half the essential for the top level       | Per-topic next steps              |

Because mocks draw from the same list the Question Bank and Study Sessions point to, a student
can't be tested on something the app never told them to study.

Filters (Asked on your list, difficulty, score, starred, plus sort) live in one Filters menu on both
tabs; topics are tabs. "Core topics only" and the frequency filter are gone; your list replaces both.

---

## Decisions

### Computed or curated?

**Compute first, then have WSP review the top tier.**

- Pure curation doesn't scale: six roles × 2,000 questions, redone for every new question.
- Pure computation on the old frequency tags would have repeated their problems.

So:

1. **Re-tag for each role.** One pass over the bank asking, per question and role, how often it's
   asked in that role's interviews. An LLM with the Red Book as context can do the first pass.
2. **Tag to a budget.** The [Sizing rule](#sizing-rule) gives each role a budget per topic up
   front, and the tagger fills it using the [Tagging rubric](#tagging-rubric).
3. **WSP instructors review only must-know,** about 50 per role. That's reviewing, not authoring,
   and it's where credibility matters most: "WSP says these are the 50 you must nail."

### How big?

**50 must-know inside a list of 160, for every role.** Small enough to finish in a typical prep
window (10–15 questions a day covers it in two weeks with time to repeat the weak ones), large
enough to cover what each role really asks. How those totals split across topics is the
[Sizing rule](#sizing-rule).

---

## Sizing rule

Budgets are set top-down so a role's list can't grow past its total as topics are tagged one at a
time. (The LBO pilot showed why: tagged by feel, IB's LBO list came out at 18 questions, and
repeating that across seven core topics would have put IB at about 200.)

1. **Every role gets the same totals:** 50 must-know, 160 on the list (must-know plus essential).
2. **Each topic gets a weight for the role** from its priority: high 3, medium 1.5, low 0.5.
   Industry / Deal Judgment, which varies by group, gets 1.
3. **One anchor topic per role counts double,** for the topic that defines that role's interviews.
   IB, the broadest role, has none.

   | Role                         | Anchor                                |
   | ---------------------------- | ------------------------------------- |
   | Private Equity               | LBO / Sponsors                        |
   | Restructuring                | EV / Equity Value / Capital Structure |
   | Hedge Fund / Equity Research | Valuation                             |
   | Corporate FP&A               | Financial Modeling / Excel Logic      |
   | Sales & Trading              | Corporate Finance / Markets           |

4. **A topic's budget is its share of the role's total weight,** applied to both totals and rounded.
5. **Budgets are ceilings, not quotas.** A tagger can come in under, never over. A light topic's one
   must-know slot can stay empty.

The result, as must-know / list:

| Role      | Acc    | EV      | Val     | M&A    | LBO     | Model   | Corp Fin | Brain  | Behav  | Industry |
| --------- | ------ | ------- | ------- | ------ | ------- | ------- | -------- | ------ | ------ | -------- |
| IB        | 6 / 20 | 6 / 20  | 6 / 20  | 6 / 20 | 3 / 10  | 6 / 20  | 6 / 20   | 1 / 3  | 6 / 20 | 2 / 7    |
| PE        | 6 / 18 | 6 / 18  | 6 / 18  | 3 / 9  | 11 / 36 | 6 / 18  | 6 / 18   | 1 / 3  | 6 / 18 | 2 / 6    |
| RX        | 6 / 19 | 12 / 38 | 6 / 19  | 3 / 9  | 3 / 9   | 6 / 19  | 6 / 19   | 1 / 3  | 6 / 19 | 2 / 6    |
| HF / ER   | 6 / 20 | 6 / 20  | 13 / 40 | 3 / 10 | 1 / 3   | 3 / 10  | 6 / 20   | 3 / 10 | 6 / 20 | 2 / 7    |
| Corp FP&A | 8 / 27 | 4 / 13  | 4 / 13  | 1 / 4  | 1 / 4   | 17 / 53 | 1 / 4    | 1 / 4  | 8 / 27 | 3 / 9    |
| S&T       | 4 / 13 | 4 / 13  | 4 / 13  | 1 / 4  | 1 / 4   | 1 / 4   | 16 / 51  | 8 / 25 | 8 / 25 | 3 / 8    |

The weights, totals and anchors are product choices. Changing any of them reruns this table; none of
it needs retagging from scratch, only trimming or topping up the affected topics.

---

## Tagging rubric

The tagger (a person or an LLM) works one topic at a time, tagging every question for all six roles
at once, with that topic's budgets in hand.

**Must-know** for a role means all of these:

- It comes up in most first-round technical interviews for that role.
- It tests a fundamental that other questions build on, or fumbling it is likely to end the
  interview.
- It's the canonical way the idea is asked. Variants and near-duplicates don't take a must-know slot.

**Essential** means any of these:

- It's likely to come up somewhere in that role's process.
- It's the standard follow-up to a must-know question.
- It's a worked example of a must-know idea (a paper LBO with numbers, a $10 walk-through).

**Other** is everything else: specialized, niche, trivia, or a near-duplicate of a question already
on the list.

Rules that keep tiers consistent across topics:

1. **One per idea.** When several questions cover the same ground (ACC-1 "walk me through the three
   statements" and ACC-36 to ACC-38, which take the statements one at a time), only the clearest
   goes on the list.
2. **Hard questions are rarely must-know.** Must-know skews toward fundamentals; hard questions earn
   essential when they're a common follow-up.
3. **Tag for the role, not the topic.** A topic's priority sets its budget, not which of its
   questions qualify. Restructuring's LBO list is debt questions, not a smaller copy of PE's.
4. **Every tagged question gets a one-line reason,** written for the reviewer.
5. **Fill must-know first, then essential, then stop** at the budget, cutting from the bottom.
6. **Ignore the old frequency tags.** The pilots showed they were written from a PE point of view.
7. **One per idea across topics, too.** Topics overlap (the treasury stock method is in both
   Accounting and EV; covenants in EV, LBO and Markets). A role's list holds the idea once: keep the
   higher tier, and on a tie the topic where the idea most naturally belongs. Check the other
   topics' files before finishing.

---

## Pilot results

Two topics were tagged to test the design before tagging the rest. The tiers themselves are a first
pass awaiting instructor review; what was tested is whether the architecture holds up.

> **A snapshot.** The LBO and Accounting numbers below are from the pilots. Removing cross-topic
> duplicates afterwards trimmed some lists (e.g. PE's LBO list is now 11 must-know / 21 essential,
> and 20 of the 26 old "always asked" LBO questions are on it), so not every role sits exactly on
> budget any more. Current per-role totals are in [Your list](#your-list); open gaps are in
> [TIER_REVIEW.md](TIER_REVIEW.md).

### LBO / Sponsors: does tagging by role work?

LBO was chosen because roles disagree about it most (high priority for PE, medium for IB and
Restructuring, low for the rest). Trimmed to the sizing rule:

| Role          | Must-know | Essential | On list (of 175) |
| ------------- | --------: | --------: | ---------------: |
| PE            |        11 |        25 |               36 |
| IB            |         3 |         7 |               10 |
| Restructuring |         3 |         6 |                9 |
| HF / ER       |         0 |         3 |                3 |
| S&T           |         0 |         3 |                3 |
| Corp FP&A     |         0 |         2 |                2 |

- **The original contradiction is resolved.** A medium-priority topic gives a role a few questions,
  not zero ("Core topics only") and not 26 ("always asked").
- **Lists differ in kind, not just size.** Restructuring's list is debt capacity, covenants and debt
  service; IB's is the LBO walk-through and candidate questions; PE's adds returns math and
  investment judgment.
- **The old tags were PE-centric.** All 26 old "always asked" LBO questions land on PE's list.
- **Session relevance falls out with nothing extra tagged,** via each question's linked session.
  Restructuring is pointed to Debt Capacity; IB skips Exits and Fund Economics. LBO has only seven
  sessions, one of them holding about 45 questions, so without concepts this signal is coarse.

### Accounting: does the concept chain work?

Accounting was chosen because it's the only topic with concepts mapped (90 concepts, key points on
226 of 227 questions tagged with them, 12 session syllabi). All six roles were tagged exactly to
budget.

Concept tiers were derived, with nothing tagged by hand: a concept takes the highest tier of any
list question that tests it.

| Role          | Must-know questions | Must-know concepts | Essential concepts |
| ------------- | ------------------: | -----------------: | -----------------: |
| IB            |                   6 |                 16 |                 15 |
| PE            |                   6 |                 16 |                 10 |
| Restructuring |                   6 |                 12 |                 11 |
| HF / ER       |                   6 |                 17 |                 13 |
| Corp FP&A     |                   8 |                 17 |                 17 |
| S&T           |                   4 |                  9 |                 13 |

Session relevance, as the must-know / essential concepts in each session's syllabus, picks out a
different session for each role beyond the shared Three Statements session:

| Role          | Sessions that stand out                                       |
| ------------- | ------------------------------------------------------------- |
| IB            | Depreciation, Capex & Intangibles (4 must-know of 9 concepts) |
| PE            | Margins, EBITDA & Non-Recurring Items (3 must-know of 7)      |
| Restructuring | Liquidity & Credit Ratios (3 must-know, 2 essential of 5)     |
| HF / ER       | Returns & Efficiency Ratios; Accrual Accounting Principles    |
| Corp FP&A     | Working Capital Analysis & Forecasting; Accrual Accounting    |
| S&T           | Liquidity & Credit Ratios (1 must-know, 4 essential of 5)     |

- **The chain works end to end:** role → question tier → concept tier → session relevance, with
  only the questions tagged.
- **Concepts give a finer signal than the question → session link.** They cross session lines: an IB
  must-know EBITDA question tests "EV vs equity value pairing," which is taught in Write-Downs,
  Leases & Investments, so that session picks up relevance no question link would give it. That's
  correct, but it means **session relevance should be a share of the session's concepts, not "any
  hit"**, or every session that touches a common concept looks relevant.
- **Six must-know questions yield 12–17 must-know concepts** for a role, because each question's
  key points test three or four. That's a reasonable "what you must understand" list per topic.

### All ten topics

After the pilots, the other eight topics were tagged to the same rubric and budgets, then checked
across topics for duplicates (44 removed, none of them losing a must-know). Every role lands just
under its totals:

| Role          | Must-know (of 50) | On list (of 160) |
| ------------- | ----------------: | ---------------: |
| IB            |                47 |              148 |
| PE            |                48 |              150 |
| Restructuring |                45 |              147 |
| HF / ER       |                45 |              152 |
| Corp FP&A     |                44 |              149 |
| S&T           |                46 |              150 |

Gaps the tagging found in the bank itself: there's no "why restructuring," "why hedge fund / equity
research" or "why FP&A" question, and no "pitch me a stock" in Behavioral (Markets has MKT-51).
About 120 Industry questions are sector-specific (FIG, real estate, TMT and so on) and sit outside
every role's list; a sector choice could surface them later.

### Concepts for every topic

After tiering, the other nine topics got concept maps in Accounting's format: concepts, a concept
for every scored key point, and a syllabus for every study session. They were built in two waves
(topics that others lean on first, then M&A, Markets and Industry reusing their concepts), each
checked by a validator, then checked across topics for the same idea defined twice (31 merged).

| Topic        | Concepts | Questions tagged | Sessions with syllabi |
| ------------ | -------: | ---------------: | --------------------: |
| Accounting   |       90 |          226/226 |                 12/12 |
| EV           |       76 |          151/151 |                   8/8 |
| Valuation    |      100 |          229/229 |                 12/12 |
| M&A          |      112 |          176/176 |                 10/10 |
| LBO          |       66 |          175/175 |                   7/7 |
| Modeling     |       72 |          151/151 |                   8/8 |
| Markets      |      221 |          378/378 |                 21/21 |
| Brainteasers |       68 |          185/185 |                   7/7 |
| Industry     |      143 |          196/196 |                 14/14 |
| Behavioral   |       78 |          153/153 |                   8/8 |

Concepts are shared across topics: a topic tags its questions with another topic's concept where
that topic owns the idea (Valuation's WACC, LBO's IRR, Modeling's revolver mechanics).

### What the pilots didn't test

- Mock interviews and the Report Card reading the list. Both have since been built (steps 4–5).
- Whether the tiers are right. That's the instructor review.

---

## How to get there

| Step | What                                                                                                            | Unblocks                           | Size        |
| ---- | --------------------------------------------------------------------------------------------------------------- | ---------------------------------- | ----------- |
| 1    | Per-role tier on every question, tagged to budget; instructors review must-know. First pass done for all topics | Everything else                    | Content job |
| 2    | `relevance.ts` with `tierOf` and `yourList` (done)                                                              | Steps 3–6                          | Small       |
| 3    | Question Bank opens on your list; remove "Core topics only" and the frequency filter (done)                     |                                    | Medium      |
| 4    | Report Card measures against your list (done)                                                                   |                                    | Small       |
| 5    | Mock suggestions and pools draw from your list (done)                                                           |                                    | Small       |
| 6    | Concepts for the other nine topics; derive concept and session relevance (done)                                 | Concept-level "For you" everywhere | Content job |
| 7    | Study Sessions "For you" ranks by the share of each session's concepts on your list (done)                      |                                    | Small       |

All steps are built; what's left is step 1's instructor review.

---

## Open questions

- **Interview type within a role.** Does an IB student preparing for an M&A group need a different
  list from one going to Leveraged Finance? Industry / Deal Judgment already "varies by group."
  Probably a later refinement on top of the role.
- **Can a student edit their list?** Starring questions already exists; adding to or removing from
  your list may be a natural extension.
- **Difficulty within the list.** Should must-know skew easier (fundamentals) by design, or follow
  whatever the tagging says?
- **What counts as done?** Practiced once, or scored above a bar? The Report Card's coverage and
  strength split is a starting point.
- **Keeping it current.** Who re-reviews must-know as interviews change, and how often?
- **Sector lists.** Should a student pick a group (FIG, TMT, real estate…) so its Industry questions
  join their list?
- **Weights and anchors.** The sizing rule's weights (3 / 1.5 / 0.5) and each role's anchor topic
  are first guesses that an instructor should confirm.

---

## Glossary

- **Topic (chapter):** one of ten subject areas, e.g. Accounting, LBO / Sponsors.
- **Topic priority:** how much a topic matters for a role (high, medium, low; Industry varies), from
  the Red Book. Sizes each role's list and sets topic order; not shown to students.
- **Core topic:** a topic with high priority for the role. Retired: no screen uses it any more.
- **Frequency:** the old role-independent always / often / sometimes tag. Replaced by tiers and
  removed from the data.
- **Tier:** a question's importance for one role: must-know, essential, or other. Students see
  must-know as "Always asked" and essential as "Frequently asked" (`LIST_TIERS` in
  `src/data/questionMeta.ts`).
- **Your list:** a role's must-know plus essential questions. The shared definition of what matters.
- **Concept:** one idea a student must understand. Questions test concepts; sessions teach them.
- **Key point:** a must-say point in a question's ideal answer, scored in drills and tagged with a
  concept.
