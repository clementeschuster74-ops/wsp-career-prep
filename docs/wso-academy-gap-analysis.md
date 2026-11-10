# WSO Academy: gap analysis and build plan

Competitor review, 2026-10-12. The source is the user's _WSO Academy Platform Functional Analysis_
(July 2026, 107 capability IDs, kept outside the repo). It describes WSO Academy's student portal from
a silent walkthrough. Its confidence labels carry over: an "Estimated" or "Not observed" WSO
capability is not treated as real.

Mapped against `career-workspace-release` at `57b62a8`. Decisions follow PRODUCT.md principle 6: a
feature earns its place only if it helps candidates learn and say answers better, and it lives in an
existing surface. Most competitor features are declined.

## Verdict

The two products are aimed at different things. WSO Academy is a **cohort-management and
human-coaching portal**: assignments, a leaderboard, mentor booking with time credits, bootcamps and a
large role database. Its AI is limited to one mock-interview button. Wall Street Prep Career Prep is
an **AI practice product**: 1,852 role-tiered questions (2,020 when this was written), scored drills, a concept-level tutor,
realistic mocks, a placement test and a dated plan, plus Resume Builder and Networking. On interview
preparation, Wall Street Prep is far ahead. Every WSO interview capability (SES-003, SES-008,
SCR-001…008) is matched or exceeded.

The real gaps sit at the **edges of the interview**, where WSO links preparation to the candidate's
actual applications:

1. Applications have **no stage**: saved jobs exist, but nothing goes from bookmarked to applied to
   interviewing to offer.
2. Networking **stores relationships but doesn't help write the outreach**.
3. The **score trend has no target line**, and **past drill attempts aren't shown**, although both
   are already stored.

Four small, folded-in changes were planned to close these (status in the 2026-11-08 note below). Everything else is declined below, with reasons.

| Status   | Count | Meaning                                                               |
| -------- | ----: | --------------------------------------------------------------------- |
| Covered  |    38 | Wall Street Prep does this (often more deeply)                        |
| Partial  |    15 | Some of it exists; see the build plan or the note                     |
| Gap      |     6 | Worth closing; in the build plan                                      |
| Declined |    37 | Deliberately not built (see [What we won't copy](#what-we-wont-copy)) |
| n/a      |    11 | WSO-specific, or a WSO capability its own report couldn't confirm     |

### Status, 2026-11-08 (against `03e13f09`)

The counts and mapping below are as of `57b62a8` (2026-10-12). Since then the build plan has gone
like this:

| Plan | Status | Evidence |
| ---- | ------ | -------- |
| 1. Target line on the score trend | Partly done: the value is exported, the chart has no goal rule | `GOAL_AVERAGE = 8.5` in `src/data/readiness.ts`; no goal rule in `src/components/report/ScoreTrend.tsx` |
| 2. Past attempts on the question page | Done | "Past attempts" section in `src/components/questions/QuestionDetail.tsx` |
| 3. Application stage on saved jobs | Done in the Resume Builder, and a separate Applications tracker was added | `JOB_STAGES_KEY` in `resume-builder/app/saved-jobs.mjs`, "Set interview date" in `resume-builder/app/app.js`; Applications page with 13 stages (`src/components/applications/`, `src/data/applications.ts`) and a sidebar item (`src/data/nav.ts`), which the plan said it would not add |
| 4a. Outreach draft | Done | "Draft email", Copy, Open in mail app, "Log as sent" in `resume-builder/app/crm.mjs`; `DRAFTS_KEY` in `resume-builder/app/crm-state.mjs` |
| 4b. Firm brief in mock setup | Not built | no "Preparing for a firm" step in `src/components/mock/MockCoordinator.tsx`; also open as M9.4 in [unified-version-plan.md](unified-version-plan.md) |

By that evidence the status counts would now read about 47 Covered, 11 Partial, 1 Gap (SCR-003),
37 Declined and 11 n/a (SES-010, SCR-004 and 007, APP-001, 011, 015, NET-002 and 003 move to
Covered; APP-010 also moves, because the Applications tracker shows opening and closing dates from
the feed in `src/data/jobFeeds.ts`). The openings feed behind RES-005 now reads 103 boards for 63
firms (`resume-builder/tracker_sources.json`), not about 40 firms. The mapping rows below are left
as written.

## Mapping by module

Evidence paths are relative to the repo root.

### Dashboard (DSH) → Progress

| ID           | Status   | Wall Street Prep today                                                                       |
| ------------ | -------- | -------------------------------------------------------------------------------------------- |
| DSH-001      | Covered  | Role picker everywhere; name and role from first-run setup (`src/components/Welcome.tsx`)    |
| DSH-002      | Covered  | This week against the weekly goal; plan items ticked (weekly goal: `src/components/report/Dashboard.tsx`; plan: `src/components/report/StudyPlan.tsx`) |
| DSH-003      | Declined | Percentile against a cohort: no cohort, no accounts, and it ranks activity over skill        |
| DSH-004      | Covered  | By-topic table: level, average, next step (`src/components/report/ReportCard.tsx`)           |
| DSH-005      | Declined | Leaderboard (also declined in the earlier WSMM review)                                       |
| DSH-006      | n/a      | Promotes human mentors; no mentor product                                                    |
| DSH-007      | Covered  | Recommended next step plus this week's plan items (`src/data/nextStep.ts`)                   |
| DSH-008, 009 | n/a      | Mentor session requests                                                                      |
| DSH-010      | Covered  | Every panel links into practice                                                              |

### Mentors (MNT) and Sessions (SES) → AI Coach

| ID                     | Status   | Wall Street Prep today                                                                                                                        |
| ---------------------- | -------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| MNT-001…011            | Declined | No human-mentor marketplace in the app. Whether Select includes human coaching is a business question (see [Open questions](#open-questions)) |
| SES-003                | Covered  | AI mock interviews: custom setup, catalog, adaptive difficulty, Superday rounds (`src/components/mock/`)                                      |
| SES-005, 007           | Covered  | Unfinished mocks and study sessions resume; the start screen returns to unfinished work                                                       |
| SES-006, 008           | Covered  | Past mocks and study conversations in Coach history, ⌘K search and the Progress mock panel                                                    |
| SES-010                | Partial  | Mocks and conversations are saved; **past drill attempts per question are stored but not shown** → Plan 2                                     |
| SES-001, 002, 004, 009 | n/a      | Note privacy, instant rooms, timezone and credits exist only for human sessions                                                               |

### Assignments (ASN) → placement test and study plan

| ID                | Status   | Wall Street Prep today                                                                                                                                             |
| ----------------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| ASN-001, 006      | Covered  | Week-by-week plan to the interview date (`src/data/plan.ts`, `docs/CURRENT_STATE.md`)                                                                              |
| ASN-002           | Covered  | Question Bank and study-session search                                                                                                                             |
| ASN-003, 007      | Covered  | Always and Often asked tiers act as priority                                                                                                            |
| ASN-004           | Partial  | Categories are knowledge topics only. WSO's Polish, Story and Network categories cover resume and outreach work; Plan 3 adds that work as job stages, not as tasks |
| ASN-005           | Partial  | This week vs. weeks ahead; no Overdue column. Declined: missed weeks rebuild the plan, they don't pile up                                                          |
| ASN-008, 009, 010 | Covered  | Plan items open straight into the drill or session and tick when done                                                                                              |
| ASN-011           | Declined | Coach accountability presumes human coaches                                                                                                                        |

### Resources (RES) → Books, Resume Builder, Question Bank

| ID           | Status   | Wall Street Prep today                                                                                  |
| ------------ | -------- | ------------------------------------------------------------------------------------------------------- |
| RES-001      | Partial  | First-run setup and "Always a next step" replace a guide; no written guide. Not needed                  |
| RES-002, 003 | Declined | Third-party outreach software partnerships                                                              |
| RES-004      | Covered  | Resume templates, PDF/DOCX export, ATS and quality scoring (`resume-builder/app/wsp-ats-score.mjs`)     |
| RES-005      | Partial  | The Resume Builder openings feed covers about 40 IB and PE firms' careers pages; no written target list |
| RES-006      | Partial  | Placement test covers technicals; Excel and psychometric tests declined (outside interview speaking)    |
| RES-007      | Declined | Recordings: Wall Street Prep courses live outside this app; Books is the library                        |
| RES-008, 011 | Covered  | Sidebar plus Question Bank tools (Paper LBO); no separate quick-links page needed                       |
| RES-009, 010 | n/a      | WSO internships; mentor-curated content (estimated by the source)                                       |

### Company Database (CMP) → Networking Firms

| ID           | Status   | Wall Street Prep today                                                                                               |
| ------------ | -------- | -------------------------------------------------------------------------------------------------------------------- |
| CMP-001, 002 | Partial  | CRM Firms by name and type (`resume-builder/app/crm-state.mjs`); openings feed filters by company                    |
| CMP-003      | Declined | Region filter: personal firm lists are too small to need it                                                          |
| CMP-004      | Partial  | Firm name and website; no logos (not needed)                                                                         |
| CMP-005…008  | Declined | Interview, salary and review counts and percentiles are WSO community data. We have none and must not invent metrics |
| CMP-009      | Covered  | Firm detail with contacts and notes                                                                                  |
| CMP-010      | Partial  | Contacts link to a firm and a saved job; firm → mock interview context is missing → Plan 4                           |

### Events (EVT)

| ID          | Status   | Note                                                                                                      |
| ----------- | -------- | --------------------------------------------------------------------------------------------------------- |
| EVT-001…007 | Declined | A bootcamp calendar is course marketing, not practice. Wall Street Prep's own courses have their own home |
| EVT-008     | n/a      | Not confirmed in the source                                                                               |

### Scores (SCR) → Progress and mock results

| ID           | Status  | Wall Street Prep today                                                                               |
| ------------ | ------- | ---------------------------------------------------------------------------------------------------- |
| SCR-001      | Covered | 12-week score trend (`src/components/report/ScoreTrend.tsx`)                                         |
| SCR-002, 005 | Covered | By-topic level and averages; Score filter in the Question Bank                                       |
| SCR-003      | Gap     | The 8.5 Managing Director target is in the level line, not on the chart → Plan 1                     |
| SCR-004, 007 | Partial | Mock results show each question's score and what it missed; drill attempts aren't browsable → Plan 2 |
| SCR-006      | Covered | Empty states throughout Progress                                                                     |
| SCR-008      | Covered | Mock answers count like drills, so one set of analytics covers both                                  |

### Application Tracker (APP) → Resume Builder saved jobs

| ID                               | Status   | Wall Street Prep today                                                                             |
| -------------------------------- | -------- | -------------------------------------------------------------------------------------------------- |
| APP-002, 005, 006, 007, 009, 012 | Covered  | Openings feed: search, company filter, title, location and firm type, link to the original posting |
| APP-003, 013                     | Covered  | Add a job manually; save up to 100 jobs (`resume-builder/app/saved-jobs.mjs`)                      |
| APP-001, 011, 015                | Gap      | **No application stage or stage counts** → Plan 3                                                  |
| APP-010                          | Partial  | Feed shows current openings; no opening dates                                                      |
| APP-004, 008                     | Declined | A table/board toggle and advanced filters: overkill for a personal list of at most 100 jobs        |
| APP-014                          | Declined | Report a bad role: the feed is pulled from firms' own careers pages                                |
| APP-016                          | Partial  | Job → company is text only; Plan 4 uses it as mock context                                         |

### Networking (NET) → Networking (CRM)

| ID           | Status   | Wall Street Prep today                                                                                   |
| ------------ | -------- | -------------------------------------------------------------------------------------------------------- |
| NET-001      | Covered  | Identity lives on the resume; contacts link to a resume                                                  |
| NET-002, 003 | Gap      | **No outreach drafting**; contact detail offers a bare `mailto:` link → Plan 4                           |
| NET-004      | Partial  | Gmail header import (assisted export or own OAuth client); hosted Gmail is disabled by the privacy guard |
| NET-005, 006 | Declined | Outlook and custom mailbox connections: drafts go out through the user's own mail client                 |
| NET-007      | Declined | A separate CRM guide; the CRM explains itself in place                                                   |
| NET-008      | Declined | LinkedIn → email lookup is a data-enrichment and privacy liability                                       |
| NET-009, 011 | Covered  | Activity log, follow-ups with due dates, Follow-ups view (`resume-builder/app/crm.mjs`)                  |
| NET-010      | Declined | HubSpot integration                                                                                      |
| NET-012      | n/a      | Estimated in the source                                                                                  |

## Build plan

Four items. Each sits inside an existing surface, uses stored data or an existing engine, and adds
no sidebar item, page or mode. Their order and their merge with the upstream prototype's work are in
[unified-version-plan.md](unified-version-plan.md) (W3.7, W3.4, W5.1, W5.2 and W5.3); that plan
wins wherever the two differ.

### 1. Target line on the score trend: small (closes SCR-003)

- **Where:** `src/components/report/ScoreTrend.tsx`.
- **What:** one dashed rule at 8.5, labelled "Goal 8.5". The value is the Managing Director average,
  which lives in the unexported `NEEDS` in `src/data/readiness.ts`, so export it as a constant rather
  than hard-coding it here. The week description says "1.3 below goal" or "at goal".
- **Why:** WSO shows a target beside the trend. The level line already names the goal; putting it on
  the chart makes improvement readable at a glance.
- **Done when:** the rule is visible in light and dark at 320px and 1440px; the description text
  updates when a week is selected; a test asserts the goal comes from readiness.

### 2. Past attempts on the question page: small (closes SES-010, SCR-004 and SCR-007; an open item in PRODUCT.md)

- **Where:** the question page header. "Last score" appears only on list rows today, and the question
  page doesn't read `progress.drills` at all. Merged with upstream's last-drill line (unified plan
  W3.4).
- **What:** a collapsed "Past attempts (3)" disclosure listing each stored `Attempt` from
  `src/data/progress.ts`: date, score, the wording asked, "helped" when it was taught, and the
  `takeaway` sentence. Read-only; no new storage.
- **Why:** the data is already saved and never shown. Rereading what you missed last time is direct
  teaching value, which is what WSO's session history offers through human notes.
- **Done when:** a question with 0, 1 and several attempts renders correctly; the disclosure works by
  keyboard and respects reduced motion; one component test covers the list.

### 3. Application stage on saved jobs: small to medium (closes APP-001, 011 and 015; adds Story and Network work to the plan, ASN-004)

- **Where:** Resume Builder saved jobs and the CRM job link.
- **What:** keep `stage` (Saved, Applied, Interviewing, Offer, Closed) and `stageAt` in a sidecar key,
  `wsp-resume-job-stages:v1`; a missing entry means Saved. Don't move saved jobs to a v2 format:
  `readSavedJobs` throws on any version other than 1, so older builds would break, and `saveJob`
  rebuilds rows and drops unknown fields. Add a single stage select on the job, with counts by stage
  at the top of the saved list.
  Moving a job to **Interviewing** offers one action, "Set interview date": it writes the existing
  Progress interview date (the existing goal setter), and the existing plan rebuild follows.
- **Why:** this is the one WSO pipeline idea that feeds teaching. Reaching an interview should change
  what the candidate practices and by when. Already in place: the plan already runs to an interview
  date, and Progress already has one.
- **Not:** a 290-role database, board view, stage triggers or automatic ingestion.
- **Done when:** existing saved jobs show as Saved with no migration (unit test); the stage persists across reload; the
  Interviewing → date handoff updates Progress; Networking contact detail shows the linked job's stage.

### 4. Outreach draft and a firm brief: medium (closes NET-002 and 003; uses CMP-010 and APP-016)

This is the earlier WSMM proposal 1 plus 2, now backed by a second competitor doing the same.

- **Outreach draft (Networking contact):** a "Draft email" action on a contact or a due follow-up. It
  opens an editable subject and body built from approved facts: the contact's name, firm and role, the
  last activity, the linked job, and the candidate's school and year from the linked resume. Start
  with a template only. There is no generic AI text endpoint today (Resume AI exposes coach, tailor and
  chat-title routes), so "Improve with AI" waits for an endpoint decision. Drafts go in their own key,
  `wsp-recruiting-crm-drafts:v1`: the CRM's exact-key validation would reject new fields.
  Offer **Copy** and **Open in mail app** (`mailto:` with subject and body). Add "Log as sent" as a
  separate, explicit step that creates an Email activity. The draft is kept until it is logged or
  discarded.
- **Firm brief (mock setup):** an optional "Preparing for a firm?" step in mock setup. It picks a CRM
  firm or a saved job in stage Interviewing, and fills a short reviewable brief: firm, group, and a
  pitch line. The brief is saved as a snapshot on the `MockInterview`. Only "why this firm" and fit
  follow-ups use it. Technical question selection and scoring are unchanged. Questions are never
  labelled as "asked by" a firm.
- **Privacy:** the user explicitly chooses what is sent to the AI. Nothing is sent automatically, and
  copying a draft never counts as sending it.
- **Done when:** drafts survive navigation and reload; "Log as sent" is the only path to an activity;
  the brief appears in mock results; no AI call happens without the user's action; DeepSeek is
  bounded per `docs/SYSTEM_DESIGN_PRINCIPLES.md`, with a template fallback without a key.

### Sequencing and verification

See [unified-version-plan.md](unified-version-plan.md). Plan 4 still depends on Plan 3 for the
Interviewing-job picker. Resume Builder and CRM edits go to `~/Desktop/render-deploy-wsp`, followed by
`npm run build:resume`.

## What we won't copy

| WSO feature                                                                   | Why not                                                                                                |
| ----------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Leaderboard, percentile (DSH-003, 005)                                        | Needs accounts and a cohort; rewards activity over competence; the Report Card measures actual answers |
| Mentor marketplace, credits, rooms (MNT, SES)                                 | A services business, not an app feature. Revisit only if Select sells human coaching                   |
| Assignment board with Overdue (ASN-005)                                       | Shame-driven; a plan that rebuilds from the interview date is kinder and more accurate                 |
| Company interview, salary and review data (CMP-005…008)                       | WSO's community data moat; we have none and must not invent metrics                                    |
| Bootcamp calendar, recordings (EVT, RES-007)                                  | Course marketing; not practice                                                                         |
| Role database UI, advanced filters, report flag (APP-004, 008, 014)           | The openings feed plus a personal list is enough                                                       |
| Email lookup, Outlook, HubSpot, third-party tools (NET-005…010, RES-002, 003) | Integration and privacy scope with no teaching value                                                   |

## Open questions

- **Human coaching:** does Wall Street Prep Select include sessions with people? If it does, the
  minimum is a booking link in AI Coach, not a mentor directory. That's a business decision first.
- **Plan 3 scope:** should stages also exist on CRM firms (target, applying), or only on jobs? Jobs
  only is the default.
