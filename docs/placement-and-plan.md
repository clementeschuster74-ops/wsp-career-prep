# Placement test and interview plan: protocol

A short test shows what the student gets right for their role; DeepSeek turns that and their
interview date into a week-by-week plan; Progress shows the plan in the panels it already has.

## 1. Entry point: the interview date

- Once an interview date is set (Progress → This week → Edit goals) and there's no test for the
  current role, the rule-based Recommended next step becomes "Take the placement test" (an unfinished mock interview or study
  session still comes first), and the date line in This week offers it too.
- The plan runs from today to the interview date. Changing the date or the weekly goal rebuilds the
  plan from the same test results (no retake). Once the date has passed, the plan is hidden and the
  date line asks for a new one. After a role change, the plan is set aside and the test is offered
  for the new role.

## 2. The test

- **Size:** 50 questions, about an hour, from the role's list (always asked plus frequently
  asked, `yourList(role)`), using only questions classified as placement items (section 5).
- **Coverage:** each topic gets a share in proportion to its list (always-asked counted double),
  at least 2. Within a topic: about two thirds always asked, one third frequently asked; easy,
  medium and hard spread; each pick prefers a concept no earlier pick tests (the existing concept
  tags); questions not drilled yet come first. Same progress gives the same test.
- **Order:** topics interleaved, easier first within each topic.
- **Answer:** one answer per question, spoken (dictation fills the box) or typed, two to four
  sentences as in an interview. No coaching, retry or ideal answer until the end. "I don't know"
  moves on and counts as wrong. A 90-second countdown sets the pace but never submits on its own
  (WCAG 2.2.1). The student can stop at any time; every answer is saved as it's given.
- **Adaptive, lightly:** if a topic's first two answers are both wrong, its other questions are
  dropped: that topic needs studying, not more testing. Most sittings are 40 to 50 questions.
- **Scoring:** the drill's scorer, unchanged: `/api/drill` (DeepSeek flash, the key points as the
  rubric) when `DEEPSEEK_API_KEY` is set, otherwise the rule-based key-term match. It runs in the
  background so the next question appears at once. Right = verdict `ready` (85%+ of key-point
  credit), partly right = `almost` (50 to 84%), wrong = `needs-work` (under 50%) or "I don't know".
  The results say which scorer was used.
- **Saved:** each answer goes through `recordDrill`, so Your level, practice, the score trend,
  Weak spots and the Question Bank's score filter all reflect it (and test
  answers count toward this week). The test itself (role, questions, position, dates) is one new
  `placement` field on the same progress object. No second store.
- **Results:** at the end, right, partly right and wrong overall and by topic, each question
  linked to its page.

## 3. The plan

- **Inputs:** test results by topic; today and the interview date; weekly goal; role; current
  progress (level per topic, weak concepts, questions already at 8+).
- **Candidates** (built in the browser): the role's list questions not already scoring 8+, and the
  study sessions that teach the student's weak concepts.
- **Call:** `POST /api/plan` → `server/plan.ts`, our own server beside drill, session and
  interview (not the Coach runtime: it's a packaged upstream copy with its own question catalog,
  and another branch is changing it). It copies the Coach's `study-playlist-generation.mjs`
  pattern: `deepseek-v4-pro`, thinking off, temperature 0, JSON output, bounded tokens and
  response size, a 60-second timeout, and the inputs sent as untrusted data, not instructions.
  `DEEPSEEK_API_KEY` stays server-side: on Render from `render.yaml`; locally the launcher's
  existing Keychain lookup, now also passed to the Interview API.
- **Output** (exactly these keys):

  ```json
  {
    "summary": "up to 400 characters",
    "weeks": [{ "focus": "up to 80 characters", "sessions": ["acc-fs-1"], "questions": ["ACC-12"] }]
  }
  ```

  The server rejects the reply unless: there is one week per 7 days left (at least 1, at most
  12); every ID is real (checked against `src/data/concepts`, which lists all 2,020 question
  numbers and the study sessions) and among the candidates; no ID appears twice; each week's
  questions plus sessions fit the weekly goal; and no frequently-asked question comes a week before
  an always-asked or missed one. The browser checks the IDs again before saving. Whether the goal
  fits everything is worked out by the app, not the AI.

- **Fallback** (no key, the standalone HTML, an error, a timeout or a rejected reply): a
  rule-based plan of the same shape, labelled "Planned by rules: the AI planner isn't set up":
  weak-concept sessions first; then redo the test's wrong and partly right questions; then the
  untested always-asked questions, weakest topic first; then frequently asked. The last week
  redoes low scores and suggests a mock interview. It says when the weekly goal can't cover the
  always-asked list by the date, and which goal would.
- **Saved** as `plan` on the same progress object, with the role and date it was built for.

## 4. Where it shows (no new page or sidebar item)

- **Recommended next step:** by the rules, the first unfinished item of this week's plan (a study
  session, or a drill opened straight into the question). With a DeepSeek key, the expert model picks
  one of the steps the app can open (`POST /api/plan/next`, `src/data/nextStep.ts`) and says why.
- **This week:** the count against the weekly goal stays; under it, "Week 2 of 6 · Valuation,
  M&A". "View plan" opens a dialog with this week's items (done ones ticked), the weeks ahead,
  Update plan and Retake test.
- **Weak spots:** no change; concepts missed on the test arrive through the drill records.
- **The test** runs inside Progress at `/progress/test`, so reload, Back and links work. It reuses
  the drill's scoring, saving and dictation, not its screen: the drill panel is a coaching flow
  (retry, teach, debrief) that two branches are editing, and the mock runner lives in AI Coach,
  which the main session is redesigning.

## 5. Classification (Haiku 5.5, once, committed as data)

- The 26 question files are classified in batches by Haiku 5.5 subagents into
  `src/data/placement/<section>.json`, keyed by question number: `{ "quick": true, "seconds": 60 }`.
  - `quick`: can be answered aloud in about 2 minutes, scored against its key points, without
    paper, Excel or a personal story.
  - `seconds`: time to say a complete answer: 30, 60, 90, 120 or 180.
  - The concept a question checks is not reclassified: it comes from the existing tags.
- **Check:** a second, blind Haiku pass on a random 10% sample; agreement reported for `quick`
  (exact) and `seconds` (within one step). A script confirms every question number is classified
  exactly once and that no question file changed.

## 6. Checks

- One vitest file for test selection (size, shares, coverage, eligibility, early stop) and plan
  validation (unknown or duplicate IDs, wrong week count, weeks over the goal, a valid plan) plus
  the rule plan.
- A fresh Haiku 5.5 agent checks the running app at 1440×900, 375 and 320, light and dark, by
  keyboard, and reports PASS/FAIL per item.
