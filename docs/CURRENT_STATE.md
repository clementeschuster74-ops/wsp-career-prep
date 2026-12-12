# Current state

The single reference for how the app works today: the product, content and data model, the
placement test and plan, the AI, packaging, local ports, hosting and operations. `PRODUCT.md` holds
product intent, `DESIGN.md` the visual system, `docs/SYSTEM_DESIGN_PRINCIPLES.md` engineering
guidance and `README.md` setup. When this document and the code disagree, the code wins; fix this
document.

The product, content, AI and plan sections were checked against commit `b18b137` (branch
`unified-merge`) on 2026-10-17; the packaging, hosting, operations and compliance sections were
last verified against `5352885` on 2026-10-12. Tags in the operations sections: **V** = verified in
code, **R** = researched but not verified (platform, provider or legal facts the code cannot
prove), **C** = needs counsel.

## Product and navigation

Wall Street Prep's interview prep app for finance roles: a question bank with AI-scored drills, an
AI Coach (chat, study sessions, mock interviews), Home with a placement test and an AI week plan,
and the embedded Resume Builder and Networking. A prototype: progress lives in the browser, there
are no accounts. The app is the merge of two versions (`docs/unified-version-plan.md`): Scott's
(`smccarthy-wsp/wsp-interview-app`, frozen at `c1e105b`) won on features and content, ours on UX
flow and the design system.

- **Sidebar** (`src/data/nav.ts`): Home, Questions, AI Coach, Resume Builder, Networking,
  Applications, Books (an empty library in this release); the phone menu lists the same. Below them: New conversation, Search (also ⌘K / Ctrl+K,
  `src/App.tsx`), Pinned and History (`src/components/sidebar/Sidebar.test.tsx`). History lists
  drill sets (Target icon), study sessions (BookOpen), mock interviews and chats, newest first.
- **Every view has a URL** (`src/lib/routes.ts`), so reload, Back and shared links work. Home
  (`/home`) is the landing page; `/` and unknown paths show it, and `/progress`, `/report-card`
  and `/focus-areas` links (with anything after them) redirect there.
- **Home** (`/home`, `src/components/home/Home.tsx`): a dense dashboard, as designed in Claude
  Design on 2026-10-24 (the first screen lighter, the rest a scroll below, no clipped text, no
  timeline of stages). The practice streak is in the top bar (the phone's closed menu bar, else the
  greeting row): the flame and the run, coral once today is practiced; it opens the last seven days
  as dated tiles, Best, the streak freezes held and when the next is earned, and the nudge (derived
  from `src/data/activity.ts` practice days: every 7 days in a row earn a freeze, up to 2 held; a
  missed day spends one and the run carries on over it, shown as a snowflake tile; nothing more is
  saved, so every surface agrees). Under the
  greeting, Where you stand: the stage you're on, the level with the questions the next takes
  (`questionsToNext`, `src/data/readiness.ts`) and its (i), and four counts (drilled, nailed, study
  sessions, mocks passed). Then three columns from 896px: Up next (the pick, the stage's other
  items, Your path); Achievements (greyed firsts on day one) and Quick actions (Jump back in or
  Drill a topic, a mock, starred questions or Ask AI Coach, Resume Builder); Upcoming (the
  interview, its countdown and plan line, then the opening and closing dates still ahead from the
  Applications tracker, one source for both pages (`src/lib/applicationDates.ts`; a date added
  here goes on the firm's tracker entry, and dates once saved under `application-dates` move into
  the tracker on first load) and Weekly goal. Your
  progress follows: Weak spots (each concept with Learn, or Test yourself once learned), Mock
  interviews (history), Score trend (12 weeks, in bands) and By topic.
  - **Up next** is the AI's pick (`POST /api/plan/next`, `server/nextStep.ts`) among the unfinished
    items of the path stage the student is on, sent with the student model. The first unfinished
    item is the fallback with no key, a failed or invalid reply, and while the AI is asked. The
    pick is cached in the browser for a day (ten minutes if the AI wasn't available).
  - **Quick actions' resume row** is the AI's pick the same way (its own cache,
    `next-step-ai:resume`) among `src/data/resumeSteps.ts`: tailor the resume for a job being
    applied to (soonest to close first), then a bank followed in Applications, then the interview's
    bank, and always last, improving the resume score.
  - **Or instead**, under Up next's mock: study sessions not yet started (weak spots first) and the
    mock interviews AI Coach suggests, taken by turns, study first; one mock until a study session
    is done. The AI picks the one to lead (`next-step-ai:others`). Its rows and Quick actions' are
    words only (no icons), tight, with white space at the card's foot; a cyan arrow slides in on
    hover or focus.
  - **Your path** (`/home/path`, `src/data/path.ts`): five stages in a suggested order: Your Story,
    Core Technicals, Depth, Behavioral Stories, Mock Interviews. They split the readiness rule
    exactly (below), so every stage done is ready. Each has a checklist (`stageItems`); an item
    opens the sealed drill (or mock setup) it counts. Only the current stage starts open; the others
    fold to one line.
  - **Achievements** (`/home/achievements`, `src/data/badges.ts`): milestones worked out from saved
    progress, recorded the first time they pass (`progress.badges`) and never taken back. They never
    feed readiness. `BadgeWatcher` loads the checks lazily and shows one toast, which opens the list.
- **Questions** (`/questions`): browse by topic, with multi-select filters (Frequency, Difficulty,
  Score, your tags; options within a filter add up) and the topics as one segmented row by short
  name (`src/components/home/ChapterTabs.tsx`, one sliding row with arrows when it doesn't fit),
  led by an All tab (`topic=all`) that lists every topic's questions under its topic heading, in
  the role's order. The study library (`/sessions`) uses the same row, also opening on All. All questions hides the
  questions never asked for the role until "Show Them" (`outside=1`). Tabs: Drills, All questions,
  My questions, Sets, Paper LBO, Brain Teasers (`src/components/questions/QuestionBank.tsx`). A question page reveals the ideal answer and key
  points, holds the student's Mastered, Weak and Star tags, and opens a drill beside it.
  - Sealed drills have their data: `?set=<kind>[:<topic>[:<lesson>]]&from=<path>` in
    `src/lib/routes.ts` (core, depth, lesson, starred, story, stories), the sets in
    `src/data/drillOrder.ts` (Core = always asked, Depth = often asked) and a frozen
    order per browser tab in `sessionStorage` (`src/lib/run.ts`), so answering never reshuffles the
    set. Home, a study session and Starred open a set where it picks up; a sealed drill's page keeps
    to its set, labels Back from `placeLabel` and ends with a Finish summary (`runSummary`). A bare
    `/questions` and old `list=drills` links open All questions; old `list=yours` links open it on
    the always- and often-asked tiers.
  - Brain Teasers (`/questions?list=teasers`, lazy; `src/components/games/`): Group It and Order
    Up, a week of days and an archive, results in `progress.games`.
  - The question page's card keeps one fixed frame (`--question-card-h`); the last result is a chip
    and the note is a docked panel that autosaves (`src/components/questions/QuestionDetail.tsx`).
- **Applications** (`/applications`, `src/components/applications/`): the application tracker, laid
  out like Trackr's finance tracker with our own UI and data, and no feature Trackr lacks (owner's
  rule, 2026-10-24): the student sets only My status; there is no details dialog, Add application or
  Your firms. Centered title, pill tabs per program (Summer Analyst 2027, Full-Time Programs 2027,
  Summer Analyst 2028, Full-Time Programs 2028, Insight Programs), labelled filters (search, My
  status and Location multi-select, Open status: open or opened in the last 7 days, Cover letter); a
  wide page (`.page-wide`, up to 1600px). The page scrolls; the table's frame scrolls only sideways,
  with the status column pinned left, and `PinnedHeader.tsx` (a copy of the navy column header,
  hidden from screen readers) stays at the top of the window, matching the real columns' widths and
  sideways scroll. The status menu floats (fixed) under or over its cell and closes on scroll or
  resize like a native dropdown. Tier bands, all open at first: Bulge Bracket, Elite Boutique,
  Middle Market, Regionals (`src/data/firms.ts`, names only: Trackr's tiers plus the owner's calls).
  Columns as Trackr's: My status (`StatusMenu.tsx`, Trackr's 13 stages from Interested to Not
  Applied; only Not Applied italic; saved ids keep their meaning, e.g. `superday` is Assessment
  Centre), Company name, Program name
  (one line; a link when there is a posting), Opening date (green once open, blue in its first
  week), Closing date (green while open), Latest stage, Locations ("N locations" when several), Last
  year opening, Materials (CL when a cover letter is required), Notes (first line). Banks' own
  postings (`src/data/jobFeeds.ts`): the tracker reads the gateway's tracker feed (`GET
/api/tracker`, `resume-builder/tracker_feeds.py` with its registry `tracker_sources.json`: 103
  official public boards for 63 of the 76 listed banks, several per bank where they exist, read
  in a background thread every 3 hours, 4 at a time, 45 seconds a board, a failing board backing off
  from 5 minutes to 2 hours and keeping its last good postings; Workday, Greenhouse, Lever, Ashby,
  Oracle, Oleeo Atom feeds, Eightfold, Radancy, Phenom and the banks' own APIs; never past a bot
  check, and robots.txt respected). It keeps campus and early-insight titles, remembers each
  posting's first and last day, and closes one only after every board that listed it was read
  without it (`closes` is that day, or the board's own application deadline while open). The history
  is `tracker.json` in `WSP_TRACKER_DIR`, else `/tmp/wsp-tracker` hosted (lost on deploy) or
  `.private/tracker/` locally; just after a start every board reads 0 and the app asks again in 20
  seconds. Not connected: Centerview, Qatalyst, M. Klein, Allen (no board), UBS, BNP Paribas,
  Needham (bot checks or a session), SMBC (no Americas board), Nomura, Scotiabank, Société Générale,
  Stifel, Union Square (HTML only); Jefferies is read only from its experienced board. An older
  gateway without the feed falls back to the Resume Builder's (`POST /api/jobs`). The tracker is US
  only (`src/data/usLocations.ts`: a posting only abroad is left out, one in several places shows
  its US ones), sorts titles into programs (`programOf`; written against ~570 live bank titles in
  October 2026: insight programs, then other teams and levels skipped, then summer / full-time / a
  plain internship that isn't off-cycle, needing exactly one year 2027 or 2028; "Class of" only when
  no other year) and fills the program name, link, dates and locations a student left empty (their
  own values always win; a feed link never attaches to a name they wrote, and one that came down
  has none). A bank whose boards were all read with nothing in a program says Not open. A firm with
  several postings shows ▸ and a count, like Trackr, and opens them as rows of their own. Opening
  dates only when a board says exactly (a publish date; Workday's "Posted N Days Ago" at the read;
  never Greenhouse's last-edit date). The last good feed is kept in `localStorage['job-feeds']` (`{
v: 1, fetchedAt, data: { updatedAt, firms, postings } }`). A failed load (30-second timeout) keeps
  it shown, is logged as a console warning, sets `refreshError`, and is retried after 10 seconds,
  doubling up to 5 minutes while the page is in view; the tracker also reloads when the tab comes
  back after 30 minutes. Trackr's data is not used (its terms forbid scraping and reuse). The
  program, search and filters are in the URL. Saved in `localStorage['applications']` as `{ v: 2,
items }` (`src/data/applications.ts`; a v1 entry goes under the first program, its next date kept
  in its notes): checked entry by entry on read, each write starts from what's saved (two tabs keep
  each other's entries), and text that isn't JSON is kept under `applications-unreadable` before
  anything is written over it. Entries saved before the dialog was removed still show their values;
  entries at firms not listed stay saved but aren't shown. Not in the progress backup.
- **AI Coach** (`/coach`) opens on a Chat | Study switch (`src/components/coach/CoachSwitch.tsx`).
  Chat is the embedded Coach (`/ask`); Study starts a study session (`/sessions/<id>`) or a mock
  interview's setup (`/mock-interviews/new`).
- **Role**: six roles (`src/data/curriculum.ts`), Investment Banking by default
  (`src/lib/role.ts`). One setting for the whole app. There is no depth setting: the prep is always
  the role's always- and often-asked questions.

How the practice works:

- **Drill**: one question, answered aloud or typed. A strong complete answer is scored at once; a
  partial one gets one coaching pointer and one scored retry; a fragment is asked again for the
  whole answer; a non-answer is re-asked in another wording, then taught and scored at most 4/10
  (`src/data/drill.ts`). Each key point is covered (1), partly covered (0.5) or missed; the
  verdict is `ready` at 85% of the credit, `almost` at 50%, else `needs-work`. The AI also judges
  delivery (how the answer was built against the question's framework); a delivery fail caps a
  score at 9, so Nailed It needs both content and delivery. Rule-scored drills have no delivery
  verdict.
- **Bands.** A score is 0 to 10 underneath (`outOf10`) but students see bands, never numbers
  (`bandOf`, `src/data/questionMeta.ts`): Shaky 0-6, Almost There 7-9, Nailed It 10, Not Drilled
  before a first try. The one number shown is a mock interview's average (below).
- **Study session**: a tutor teaches a session's concepts one at a time and marks each
  understood or shaky with a quick check. Conversations are saved and can be resumed. When the AI
  can't be reached the tutor says so (`TUTOR_OFFLINE`, `src/data/sessions.ts`); there are no canned
  stock replies.
- **Build your own session** (Study): the student types a topic and the AI writes a session of 4
  to 6 concepts, each with one question (`server/build.ts`, a `kind: 'build'` turn on
  `/api/session`; `docs/ai-session-builder.md`). Only the topic, the role and the student model
  are sent, never question bank content. It is saved as an AI study set carrying its teaching plan,
  its questions as own questions marked as the AI's; it is listed under Your sessions, taught by
  the same tutor, and kept out of readiness.
- **Mock interview**: a coordinator sets it up (question mix, topics, length, difficulty, source;
  `src/data/mock.ts`); the interviewer asks without coaching; results come at the end and every
  answer counts like a drill. The per-role catalog is `src/data/mockCatalog.ts`.
  - **Formats**: standard interviews, plus Coffee chat (four fixed questions with a friendly
    analyst) and Resume story (the resume walkthrough alone, always with a follow-up)
    (`FORMATS` in `src/data/mock.ts`).
  - **Pressure** (`src/components/mock/InterviewRunner.tsx`): an answer clock (90 s in a Coffee chat,
    else 120 s) that turns amber past three quarters and red past the limit; an answer that runs well
    past it (by the clock when spoken, by length when typed) counts as a delivery fail. At Advanced
    difficulty, and at Adaptive once past the easy questions, the interviewer follows up; the
    follow-up answer re-scores the question and only ever raises it.
  - **Results**: each question shows a band. A mock's average shows as a number out of 10 on its
    results page and in the break between Superday rounds; its cards (`MockHome`, "Last: Almost
    There") and Home's history show bands.
  - **Passing** (`src/data/behavioral.ts`): finished, at least 4 answers, at least 75% Almost There
    or better, and none of the role's always-asked questions Shaky. Three kinds count toward
    Ready: behavioral, technical and final round (the Superday for Investment Banking). A card
    also shows its pass status.
- **Level** (`src/data/readiness.ts`): coverage (share of the prep's always- and often-asked
  technical questions practiced) and strength (average latest score). Intern, then Analyst
  (25%, 6+), Associate (60%, 7.5+). Managing Director needs every always-asked question practiced
  with none Shaky, 90% of the often-asked ones, an average of 8.5+. Rarely-asked questions
  don't count. Levels name practice, never interview readiness.
- **Ready** is Technical at Managing Director plus the Behavioral milestones (`behavioral.ts`: Your
  Story's questions, the four stories, the role's signature piece, the three mocks passed). The five
  path stages split exactly that rule.
- **Weak spot** (`src/data/focus.ts`): a concept missed in two or more different questions,
  needed taught, or left shaky in a study session; two hits in a row clear it.

## Content and data model

```
Role ──rating per question──▶ Question ──tests──▶ Concept ◀──teaches── Study session
                                 └── sampled by ──▶ Mock interview
```

Importance flows down from the question's rating (concepts and sessions derive theirs,
`src/data/relevance.ts`); weakness flows up from drills (`src/data/focus.ts`). All of it is
in `src/data/`:

| Path                         | Holds                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `questions/`, `variants/`    | 1,852 questions in 10 topics and 26 section files (`src/data/questionData.test.ts`). A `variants/` file is the reviewed version of its section and replaces it at build time (`scripts/question-data.mjs:30-44`). Locked: never edit.                                                                                                                                                                                                                          |
| `askTiers/`                  | One file per topic, keyed by question number: `{ tiers: { <role>: always \| usually \| sometimes \| never }, why }`. Only `tiers` reaches the browser (`scripts/question-data.mjs:74-94`).                                                                                                                                                                                                                                                                     |
| `concepts/`                  | Per topic: `concepts` (1,026 in all), `tags` (each question's scored key points mapped to concepts) and `syllabus` (each study session's concept list).                                                                                                                                                                                                                                                                                                        |
| `chapters/`, `curriculum.ts` | The 107 study sessions in 26 sections; topics, roles and each topic's priority per role, from the Red Book.                                                                                                                                                                                                                                                                                                                                                    |
| `placement/`                 | Per section, keyed by question number: `{ quick, seconds }`. `quick`: answerable aloud in about 2 minutes and scored on its key points (`src/data/placement.ts:11-13`); `seconds` (30 to 120) is unused. Only the `quick` numbers reach the browser (`scripts/question-data.mjs:95-101`). New questions are labelled by the same rule, which also excludes anything needing paper, Excel or a personal story, with a blind second pass on a random 10% sample. |
| `progress.ts`                | Everything the student has done, in `localStorage['question-progress']` (version 2): stars, tags, drills, study sessions and conversations, mocks, `placement`, `plan`, notes, own questions, sets, `badges` and `games`. On read, the saved work of the 252 merged questions moves to the question kept.                                                                                                                                                      |
| `merged.json`                | `{ ids, numbers }`, 252 each: the old ID and number of every merged question and the question it was merged into. Cumulative; a key is never a live ID.                                                                                                                                                                                                                                                                                                        |

- **A question** (`src/data/questionMeta.ts`) has a permanent number (`ACC-12`), its study
  session(s), the question, an ideal answer written as speech, 3-4 key points (a last "Watch out:"
  point is a trap, not scored), an optional framework and coach tip, a difficulty, other wordings
  (`variants`) and the numbers of merged duplicates (`aliases`).
- **Ratings** show as Always, Often and Rarely asked (stored as `always`, `usually`, `sometimes`;
  `src/data/questionMeta.ts`). The prep, readiness, the path and the plan are the always- and
  often-asked questions; rarely-asked ones are extra practice under All questions (Frequency
  filter), and never-asked ones are on no list and are hidden on All questions until "Show Them"
  (`src/data/relevance.ts`). Counts at this commit (Scott's 2026-10-14 retag, agent-written and
  not yet instructor-reviewed; `docs/TIER_REVIEW.md`):

  | Role                         | Always | Often | Rarely | Never |
  | ---------------------------- | -----: | ----: | -----: | ----: |
  | Investment Banking           |     63 |   146 |    124 | 1,519 |
  | Private Equity               |     58 |   142 |    118 | 1,534 |
  | Restructuring                |     53 |   121 |    112 | 1,566 |
  | Hedge Fund / Equity Research |     49 |   129 |    116 | 1,558 |
  | Corporate FP&A               |     32 |    92 |    122 | 1,606 |
  | Sales & Trading              |     33 |    94 |    126 | 1,599 |

- **Other browser storage**: `role` (`src/lib/role.ts`; the retired `depth` key is removed on load), Coach chats in
  IndexedDB `wspCoach.v1` (`src/data/coachChats.ts:8`). Export, import and reset of the saved progress are
  the only data controls (Home's data menu, `src/components/report/ProgressMenu.tsx`).
- **Demo progress** (`src/data/demo.ts`): the sidebar's flask menu loads a made-up student for
  reviewers; it is hidden when built with `VITE_HIDE_DEMO=true`.

## Placement test and plan

A test shows what the student gets right for their role; DeepSeek turns that and their interview
date into a week-by-week plan that schedules the path to ready, shown in Home's This week card.

**Entry.** Once an interview date is set (Home, This week, Edit goals) and there is no test for the
current role, the plan line under the date offers "Plan it: take the placement test"
(`src/components/report/StudyPlan.tsx`); after the test, "Plan the days to your interview". Changing
the role, bank, date or weekly goal rebuilds the plan from the same results. A plan applies only to
its role and date and only until that date (`planApplies`, `src/data/plan.ts`).

**The test** (`src/data/placement.ts`, at `/home/test`):

- 50 questions (`TEST_SIZE`) from the role's list (always- and often-asked), only `quick` placement items. Each topic
  gets a share in proportion to its list (always-asked counted double), at least 2; about two
  thirds always-asked within a topic; picks prefer undrilled questions, an easy-medium-hard spread
  and untested concepts. Topics take turns, easier first. The same progress gives the same test.
- One answer per question, spoken or typed. A 90-second countdown sets the pace but never submits.
  "I don't know" counts as wrong. If a topic's first two answers are both wrong, its other
  questions are dropped.
- Scored by the drill's scorer (`/api/drill`, or the rule-based key-term match without a key):
  `ready` is right, `almost` partly right, the rest wrong. Each answer is saved through
  `recordDrill`, so level, practice and Weak spots see it; the test itself is the `placement`
  field of the progress object.

**The plan** (`src/data/plan.ts`, `src/data/planSchema.ts`, `server/plan.ts`) schedules the path:

- The browser builds the request: test results by topic, today and the interview date, the bank,
  the weekly goal (5 to 50, `WEEKLY_GOALS` in `src/data/planSchema.ts`), the path's
  questions still to do, each tagged with its `stage` (Your Story and Behavioral Stories until
  Nailed It, Core and Depth until 8+), the mock interviews not yet passed, the study sessions
  that teach the student's weak concepts, and the student model.
- `POST /api/plan` asks DeepSeek expert (temperature 0, thinking off, one JSON object, inputs sent
  as untrusted data, a reply that breaks a rule retried once) with a 75 s budget
  (`server/deepseek.ts`); the browser gives up at 80 s.
- The reply is `{ summary, weeks: [{ focus, sessions, questions, mocks }] }` and is rejected unless
  (`checkPlan`, `src/data/planSchema.ts`): one week per 7 days left (1 to 12); every ID and mock
  kind in it was offered and appears at most once; each week fits 2 sessions and the weekly goal's
  questions; and the path's order holds:
  - every Your Story question is in week 1 or 2;
  - no often-asked (Depth) question comes in a week before the last week with a Core or missed
    question;
  - the behavioral mock is no earlier than the last week with a Your Story or Behavioral Stories
    question, the technical mock no earlier than the last week with a Core question, and the final
    round only in the last week.

  The server also checks every offered ID is real (`offersOnlyReal`, `server/plan.ts`); the browser
  checks again before saving.

- Fallback (no key, the standalone HTML, an error, a timeout or a rejected reply): a rule-based plan
  of the same shape (`rulePlan`, `src/data/plan.ts`), labelled "planned by rules (the AI planner
  wasn't available)", in the path's order: Your Story questions (weeks 1 and 2 only), the test's
  wrong then partly right questions, untested Core questions (weakest topic first), Core ones under
  8, Behavioral Stories, and last Depth. Each week starts with up to two study sessions for weak
  concepts, and each mock follows the questions it comes after (the final round in the last week).
  The app, not the AI, says when the weekly goal can't fit the Your Story, Core, Behavioral
  Stories and missed questions, and which goal would.
- Saved as `plan` on the progress object, with its role and date. A plan that lists a question no
  longer on the path (its rating changed, or it was merged) shows "Plan out of date" with a Rebuild
  button (`planStale`).

**Where it shows.** Home's This week card: the plan's current week and "View plan", which opens
this week's items, the weeks ahead, Update plan and Retake the test
(`src/components/report/StudyPlan.tsx`, `/home?plan`). Up next on Home picks from the path's items
(above), not from the plan; the plan feeds the student model's `studyPlan` line, which every AI
turn carries.

## AI and voice

| Provider          | Used for                                                                                                                                  | Where                                                          |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| DeepSeek          | All text AI: drills (`deepseek-v4-flash`, or `DRILL_MODEL`), study sessions, mocks, plan, next step and the QA agents (`deepseek-v4-pro`) | `server/deepseek.ts`, `server/drill.ts`, `qa/agents.ts`        |
| DeepSeek (Coach)  | The embedded Coach's chat, including a flash call that decides whether a turn needs web search                                            | `runtime/coach/scripts/deepseek-coach.mjs`, `coach/README.md`  |
| DeepSeek (Resume) | Resume AI, contact details masked                                                                                                         | `runtime/resume/ai_service.py`, `runtime/resume/ai_privacy.py` |
| OpenAI GPT-Live   | Live voice (`gpt-live-1`)                                                                                                                 | `resume-builder/live_voice.py`                                 |
| OpenAI speech     | Every spoken line (`gpt-4o-mini-tts`, voice `marin`) and all dictation (`gpt-4o-mini-transcribe`)                                         | `resume-builder/live_voice.py`, `src/lib/openaiVoice.ts`       |
| Google Gemini     | Job search                                                                                                                                | `runtime/resume/job_web_search.py`                             |
| Brave Search      | Coach web search                                                                                                                          | `runtime/coach/scripts/coach-web-search.mjs`                   |

- **One checked JSON reply.** Every Interview API turn asks for one JSON object, checks it, retries
  once with a reminder, then throws so the caller falls back (`server/deepseek.ts`). Drill,
  study, mock and next-step turns have 28 s; the plan has 75 s. The app, not the AI, controls the
  flow (for example, at most one retry in a drill).
- **Shown as it is written.** A drill, study session, mock interview or mock setup turn asks with
  `Accept: application/x-ndjson` (`src/lib/aiTransport.ts` `onText`). The API then asks DeepSeek
  to stream, reads the words of the reply's `reply`, `explanation`, `follow_up` or (a mock's
  closing assessment) `overall` out of the JSON as it arrives (`server/deepseek.ts` `spokenSoFar`) and sends them on, one JSON object a line:
  `{"text"}` for each new piece, `{"restart"}` when a rejected reply is being written again, then
  `{"done": the checked reply}` or `{"error"}` (`server/request.ts`). A mock's `follow_up` is said
  in place of its `reply`, so the reply is never sent ahead of it: what is shown is what is kept,
  in whatever order the model writes its keys. The words stand in for the
  typing mark (`src/lib/useWriting.ts`); only the checked reply is scored, saved or spoken. A
  mock's closing assessment opens the results with its first words and is written out there,
  where it stays (`InterviewRunner.tsx`); until then the interview, with the interviewer's last
  line, stays on screen. A turn
  that fails before its first words is the same JSON error as before, and a caller that doesn't
  send the header gets the one whole reply: the plan (built in the background behind "Building
  your plan…"), Up next (the rule-based step shows meanwhile) and the QA agents. The API's log line carries `firstWords`, the milliseconds until the first words
  left it. In a drill attempt and a mock answer the scores come before the reply in the JSON, so
  the words start only once the judging is written. `node scripts/check-api.mjs` fails when any
  of these turns stops streaming, using `scripts/stand-in-provider.mjs` in place of DeepSeek.
- **The student model** (`src/data/learner.ts` `learnerModel`, `src/data/learnerSchema.ts`,
  `server/learner.ts`, `src/lib/withLearner.ts`): one compact picture of the student, sent with
  every AI turn: the study tutor and drill coach, the mock interviewer, Up next (`/api/plan/next`)
  and the week plan; the AI Coach's context (`src/lib/coachContext.ts`, up to 3,000 characters)
  builds on it too. It holds the role, interview date and weekly goal, questions drilled by band,
  the path's stages, topics, weak concepts, study sessions, mocks, streak, the plan's current week,
  the placement test and recent activity. It is built from saved progress when the request leaves
  (and left out if it can't load), never stored, and is bands and counts, never scores. The server
  accepts it only as plain JSON of at most 8,000 characters nested at most 5 deep
  (`checkLearner`); the builder keeps it under 6,000. It goes into each prompt as untrusted data
  that tailors the reply: it never changes scoring, and the AI is told never to mention it.
  Progress stays in the browser; there is no server-side store and there are no accounts. It is the
  first step toward one AI that knows each student, tailors which questions come up more often and
  recommends courses.
- **Fallbacks.** Without a key: drills and mock interviews score by matching key terms (mocks with
  scripted interviewer lines), the plan is built by rules, Up next is the first unfinished item,
  speech and dictation use the browser's voice and recognizer, and the study tutor says it can't reach the AI instead of
  replying. The app never uses Anthropic API keys. Locally, `npm run dev` reads
  `DEEPSEEK_API_KEY` from a git-ignored `.env` (see `.env.example`).
- **Keys stay on the server.** Only live-voice audio goes from the browser straight to OpenAI, over
  a session the gateway opens; spoken lines and dictation go through the gateway.
- **Resume's model name differs on purpose.** Resume sends page images to DeepSeek's `/responses`
  and runs only on a model `supports_vision` accepts (`runtime/resume/ai_service.py:1129-1130`),
  so it defaults to `deepseek-flash` (`DEEPSEEK_MODEL`, read only by Resume, overrides it), not
  the text-only `deepseek-v4-*` chat-completions names the Interview API and Coach share.
- **Resume score.** The ring, labeled "Resume score" (`ring_score` in `runtime/resume/ats_score.py`, with AI on or off) is a
  fifth ATS read and four fifths the banker's read of content and layout (`runtime/resume/banker_score.py`: page
  fill, bullet-length consistency, bullets ending on a full line, typos, unbacked skills), so a resume can't score
  high on keywords alone; a critical banker finding caps it and says why. It scores presentation, never content:
  GPA, schools, employers and how finance-related the roles are cost nothing (a 2.0 scores as a 4.0) and show only
  as tips, such as leaving a GPA under 3.5 off. The ATS read (`ats_block`) is scored the
  way the open-source Resume-Matcher (srbhr/Resume-Matcher, Apache-2.0) does. Parse
  check (40): the exported PDF is read back by the app's own parser and compared field by field; from 100, a failed
  check costs 30/12/4 by severity (no name or email, unreadable text / headings, roles and dates / minor) and a
  warning half. Match (60): keywords 40%, the saved job's required skills 20% and title 15%, standard sections
  (contact, Experience, Education, Skills; no summary required) 15%, one date format 10%; a part with nothing to
  compare is left out and the rest reweighted; a keyword only in the skills list counts a quarter (a tool half,
  full against a saved job). Benchmarked on 50 resumes against a reference
  ATS: `resume-builder/demo-resumes/benchmark/REPORT.md`. The AI quality
  review (`runtime/resume/quality_review.py`, `/api/quality-review`) is shown beside it as its own
  quality grade (the holistic grade: relevance 25, impact 25, clarity 15, structure 15, polish 20, minus 6
  per misspelling up to 24) and never changes the ring's number. It runs once per resume version, 6 s after
  the student stops editing (the server reuses the result for the same text); "Run AI quality review" runs it now.
  Benchmarked against a DeepSeek judge with its own fixed rubric: `resume-builder/demo-resumes/judge_benchmark.py`. It sees the resume text and the parser's read-back
  (the parsed text and every miss, contact details masked like every Resume AI request) and returns
  ratings, spelling and up to eight findings tied to a field (moved to the field whose text they
  quote when the model names the wrong one). "Fix with AI" on a miss or finding sends it to the
  Resume Coach as `findings`, which proposes edits through the usual check and apply flow
  (`runtime/resume/ai_service.py` `_coach_findings`). The chat message never quotes an AI finding
  (the Coach treats the student's words as facts it may use); only the app's own ATS wording is
  spelled out (`resume-builder/ats-score.mjs` `fixPrompt`). A Fix may remove an item a finding says
  to remove (`coach_edits.removal_findings`, from `scripts/resume-score.patch`). "Fix resume with
  AI" (`fixAllWithAi` in `resume-builder/app/app.js`) runs the first eight findings one at a time
  through that same Fix, applies each change the check passes (one Undo each), skips the rest and a
  finding on a field it already changed, shows "Fixing 2 of 6…", ends with one summary (changed,
  needs your facts) and refreshes the score once; Stop ends it early.
- **QA agents** (`npm run qa`): a simulated student and a judge, both on the expert model, run real
  drills and study sessions; check mock interviews by hand. Compare a model change with
  `DRILL_MODEL=<candidate>`.

### Voice lifecycle

DeepSeek is the AI Coach's brain: Chat (the Coach runtime's `/api/coach`), study sessions
(`/api/session`) and mock interviews (`/api/interview`, scoring still rule-anchored), all through
`server/deepseek.ts` except Chat. Voice is OpenAI GPT-Live over WebRTC with **client delegation**:
it only listens and speaks, and hands each turn back for DeepSeek to answer. Voice is in the AI
Coach's Chat, study sessions and mock interviews, and in the Resume Builder's Coach (the same engine
and orb, bundled by `npm run build:resume`). Question drills and mock setup talk turn by turn:
OpenAI's voice says each line and OpenAI transcribes each answer (below). ElevenLabs and Gemini
dictation were removed; Gemini live voice before them.

- **Spoken lines and dictation** (every mic button and every line the app reads aloud: drills, mock
  setup, the placement test, the embedded Coach's own mic and read-aloud, the Resume Builder's
  dictation): the gateway answers `POST /api/voice` `{text}` with an MP3 from `gpt-4o-mini-tts`
  (voice `marin`, a calm interviewer's instructions), and `POST /api/voice/transcribe`
  `{audio: base64}` (WebM, Ogg, MP4 or WAV, at most two minutes) with `{text}` from
  `gpt-4o-mini-transcribe`; `GET /api/voice/status` says whether `OPENAI_API_KEY` is set
  (`resume-builder/live_voice.py` `speak`/`transcribe`, `resume-builder/server.py` `audio`; paid
  routes 2 and 4 units, provider `openai`). The browser side is `src/lib/openaiVoice.ts`: `playLine`
  and `OpenAIRecognition`, which records with MediaRecorder, cuts at each pause and transcribes only
  pieces that held speech, in the browser recognizer's shape, so `useSpeech` and the Coach frame
  (`coach/embedded.js`, through `src/lib/coachVoice.ts`) use it unchanged; the Resume Builder keeps its own WAV
  recorder against the same endpoint. Stop shows "Transcribing…" until the last words land. A failed
  line falls back to the browser's voice; a failed transcription says so and the tab then uses the
  browser's recognizer (where there is one).

- **Session start**: the browser engine (`src/lib/liveVoice.ts`) sends its SDP offer to the gateway,
  `POST /coach-api/live/session` (`resume-builder/live_voice.py`). The gateway calls
  `POST https://api.openai.com/v1/live/sessions` with `OPENAI_API_KEY` and the prompt for the
  request's `mode` (`chat`, `study`, `mock` or `resume`; the last three relay every turn and say the
  reply as written), and returns only the session ID and SDP answer. The key never reaches the
  browser. Locally the gateway gets `OPENAI_API_KEY` from the environment, else the project's `.env`
  (`resume-builder/launch.py:88-99`); only the `.env` value is gateway-only, a key set in the
  environment reaches every local child; on Render it is a service environment variable.
- **Delegation in a study session, mock interview or the Resume Coach**: the engine takes what the
  candidate said since the last turn and runs the screen's own typed turn with it (`/api/session`,
  `/api/interview` or the Resume Coach's message, which can propose resume edits), so spoken and
  typed turns are one saved conversation and scoring, progress and the score trend see them; the
  reply goes back with `session.commentary.append`. The question on the table is said when voice
  starts.
- **Delegation in Chat**: inside a chat (the embedded Coach's voice button, `coach/embedded.js`,
  running the app's engine through `parent.wspLiveVoice`) the delegate types what GPT-Live hands over
  into the Coach's composer and sends it, so the turn and the full written answer are saved in the
  open chat; the answer's text goes back with `session.commentary.append` and GPT-Live says it
  briefly in its own words. Greetings and small talk GPT-Live answers itself, so they aren't saved.
  Typed text while voice is on (Enter) goes the same way (with `delegation_id: null`). On the AI
  Coach start screen, with no chat open, the engine posts the recent transcript to
  `POST /coach-api/live/delegate` instead: the gateway sends the latest question to the Coach
  runtime's `/api/coach` (DeepSeek, flash tier) with a short-spoken-answer note and strips markdown;
  those turns aren't saved. If DeepSeek isn't configured, voice says so.
- **Spend limits**: sized for a full mock interview of about an hour: a hard 75-minute session
  (with "About 2 minutes left in this voice session" two minutes before), a 5-minute idle timeout
  so thinking pauses and muting don't end it, one session per browser tab, and a graceful close
  (`session.close`, then `session.closed` with `usage.seconds`) on End and on hiding the tab;
  `pagehide` sends `session.close` and releases at once. Muting turns the microphone track off but
  doesn't stop billing, so the idle timeout still applies.
- **Start admission**: hosted, a session start is a paid gateway call like any other: it takes one
  call from the caller's per-IP bucket and 60 units of the daily budget
  (`resume-builder/server.py:104`, `resume-builder/server.py:646-657`). The gateway calls
  `start_session(..., quota_checked=True)` (`resume-builder/server.py:551`), which skips
  `live_voice.py`'s own limiter of six starts per 10 minutes (`resume-builder/live_voice.py:29`,
  `resume-builder/live_voice.py:279`); no other production caller uses that limiter.

## Module loading

The Coach and the Resume Builder (with Networking, a view of the same frame) are same-origin frames
that say `wsp-coach-ready` / `wsp-resume-ready` once usable. The Coach is one 8.9 MB page (1.6 MB
as sent, split into a page, a script and its fonts, Brotli-coded; 2.5 MB whole; 3.3 MB whole and gzipped); the Resume Builder's page waits for about 30 files and 0.7 MB of fonts (0.87 MB before a resume's fonts went out compressed). Each also needs 3
to 4 seconds of its own start-up work on a mid-range phone, inside bundles this repo does not build
(`coach/index.html` is frozen, `resume-builder/app/` is generated). So they are not made to start
faster: they start earlier.

- **Background start** (`src/lib/warmModules.ts`): once the app's first screen is up and its own
  pages are in, the Coach starts in the background, then the Resume Builder, so opening one shows a
  module that is already running. A frame shares the app's thread, and a module's start-up runs
  tasks of up to 0.8 s there on a mid-range phone, so each step begins only while Home itself is
  open (never under a drill, a study session or an interview), at a 2-second pause in the student's
  input, and one at a time. On a Home nobody has touched since the app started, the first step
  waits 10 seconds instead (2026-12-05): before a first input a pause says nothing, a first tap is
  likeliest in the seconds after Home shows, and a page that is only loaded and measured stays
  quiet.
- **The Coach's page and script are downloaded first**, by the app, into the browser's cache where
  the Coach's frame then finds them (the page's reply names the script in its `Link` header; the
  frame's request for the page is answered 304 and the script comes from the cache; checked in
  Chromium). A download takes none of the app's thread, so the Coach's start-up begins at a pause
  of its own on Home, not whenever its 1.6 MB arrive, wherever the student is by then. The
  download is also the speed check, in every browser: the script's first megabyte (0.23 MB on the
  wire Brotli-coded; the whole page's 0.32 MB gzipped where the build split nothing) not in within
  four seconds is a link under about 0.5 Mbps (0.6 gzipped), where the Coach would take half a
  minute or more, and the rest is left for when the student opens the Coach; so is everything
  when the workspace answers with an error or the browser says the student is saving data
  (Save-Data, Chromium only). The Resume Builder's roughly 30 files are found only by running its
  page, so its download and start-up still come together, in its frame.
- **Unopened, a module stays laid out**: its section is `inert` and `visibility: hidden` at the
  size it opens at (`src/index.css`), not `display: none`. Both modules wait for an animation frame
  before they say they are ready, which a frame that isn't laid out never gets, and a module that
  has already measured and painted itself opens in one frame. The same holds for a module the
  student has left for another page.
- **Networking never shows the Resume Builder first** (2026-12-04): the two are views of one frame,
  which rests on the view last used. Opened on the other one, or while it may still be switching,
  the frame stays unseen until it answers the app's request for the view
  (`src/components/resume/ResumeBuilder.tsx`, `data-held`), two seconds at most; before, the other
  view showed for the quarter to three quarters of a second the switch takes on a mid-range phone.
  Switching between the two in place is unchanged. The adapter keeps that switch short: a page
  miniature in "Your resumes" is laid out only near the screen (`content-visibility`,
  `resume-builder/embedded.css`), and the editor's paired fields are not measured again when the
  editor shows at the width they were measured at (`widenFields`, `resume-builder/embedded.mjs`).
  The app hears the frame's answer inside the frame, in the task that switched the view, and
  applies it at once (`flushSync`), so the next paint shows the frame; the answer's posted copy
  arrives after that paint and is dropped as already heard.
- **The editor is measured only when it can be seen** (2026-12-04): under the library, Networking
  or the start-up screen the adapter does not measure the paired fields and does not fetch the
  document editor's files (`covered`, `resume-builder/embedded.mjs`); both happen once the editor
  is uncovered. Before, opening Networking closed the library, which started a download of the
  document editor (megabytes) for nobody. Back from Networking the packaged app measures the editor
  again every time (what it measured under Networking can be wrong, and a fit check on a hidden
  paper blocks downloads); when the library covers the editor, the library is painted first
  (`resume-builder/navigation.mjs`, packaged by a copy as `app/wsp-navigation.mjs`;
  `src/components/resume/navigation.test.ts` holds the two equal).
- **The Resume Builder's page names what it starts with** (2026-12-04): opened by its address, the
  page asked for `startup.mjs`, that for `app.js`, that for fifteen modules, those for more, and
  then for `/api/bootstrap`, each a round trip even with every file cached (code is revalidated on
  every load). The page's reply now carries a `Link` header naming every module `startup.mjs`
  reaches through imports at the top of a file, and the first data request
  (`resume_start_links`, `resume-builder/server.py`; read from the files, so a rebuild needs no
  list kept by hand), and the browser asks for them at once. What the app loads later (the rich
  text bundle, the document editor) is not named. Checked in Chromium: each file is requested
  once and the console is quiet. Safari and Firefox were not run; a browser that ignores a hint
  asks as before. The names are relative to the page, so they follow its address (next).
- **The Resume Builder's files have an address that names them** (2026-12-05): code is asked
  about on every load, so with everything cached the page still asked about some thirty files,
  six at a time: five rounds of round trips (0.9 s on slow 4G) before it could start. The page is
  now served at `/resume-builder/v/<version>/`, where the version is a hash of every file it can
  load (the packaged app and the adapter, dotfiles left out; `resume_version`,
  `resume-builder/server.py`, read again only when a file changes), and everything the page loads
  is relative to it. A file under the current version's address is kept by the browser for a year
  and never asked about, as long as the file sent is the one the version was read from: one
  replaced since belongs to the next version and revalidates. While a build is replacing the files
  the page answers 404 as a missing build does, and files are served as before. The plain
  address `/resume-builder/` answers with a redirect there, and so does the page of a version that
  has passed, so no page mixes two builds; the page itself still revalidates, which is the one
  round trip that finds a new build, and its headers (the security policy) are always the
  gateway's current ones. A browser remembers the plain address's redirect for a week (it cost a
  round trip of its own on every open, 0.12 s of 1.86 s on the slow phone), and after a new build
  is led on from the old page's address, which is never remembered; so the versioned address has
  to keep answering for as long as browsers remember.
  A file asked for under a passed version (a page left open through a new build) or under the
  plain address is served as it is now and revalidates, as every file did before. No page or
  policy changes. What it costs: after a build that changes any of the Resume Builder's files,
  a browser downloads what it uses of them again under the new address (83 files and 0.7 MB as
  sent to open the library, half of it the text font; the document editor's 2.6 MB when it is next
  used), where before only changed files came again.
- **Rules the browser can index** (2026-12-04): no selector in `resume-builder/embedded.css` ends
  in a bare `:is(...)` list, which a browser tries on every element of every style pass. Lists
  whose arguments weigh the same are written out; others carry a one-argument `:where()` in front,
  once per argument (`:where(.a):is(.a, #b)`), which adds no weight and keeps `:is()` forgiving.
  `resume-builder/test_embedded_rules.py` (in the gate) fails when one comes back. The packaged
  `app/styles.css` still has such rules and cannot be edited here.
- **No bare tag after `:has()` on an ancestor** (2026-12-05): the packaged app's own rule
  `body:has(#resume-library-dialog[open]) ...` makes the body an element whose `:has()` may have
  changed whenever anything in the page changes, and the browser then restyles every element that
  the last compound of any rule with `:has()` on an ancestor names. Three of the adapter's rules
  ended in `span`, `small` and `p` there (`label:has(:checked) span`), so every span in the page,
  some 150 elements, was restyled on each of a dozen style passes as the Resume Builder starts,
  and on every key typed in the editor. They are written with a sibling (`:checked + span`) or
  with the `:has()` on the element styled, and give the same computed styles. The same test file
  fails when one comes back. The packaged app's own rules still name `summary` and `strong` this
  way.
- **A module the visit lands on goes first** (2026-12-05): the app fetches its other pages' files
  once its first screen is up. A module's frame runs on the app's own thread and downloads on the
  same line, so on a visit that lands on a module's page that fetch now waits until the module
  says it is showing or that it failed, 30 seconds at most (`moduleReady`,
  `src/lib/workspace.ts`, which listens from the app's start, since a module can say so before
  the fetch is due; `prefetch`, `src/App.tsx`). The app opened as a file has no modules and does
  not wait; a workspace that does not answer is waited for until the limit.
- **The editor has no boxes until it is first uncovered** (2026-12-05): as it starts, the packaged
  app measures its editor five times over (the selected line, the Coach's input, the paper's
  scale, opening the library, the fit of the page), each a layout of a whole page that the library
  covers: a quarter of the Resume Builder's start on a mid-range phone. The adapter marks the page
  as it loads (`data-wsp-editor-unseen`, `resume-builder/embedded.mjs`; set there, so nothing is
  hidden if the adapter fails) and its stylesheet gives `main.workspace` no boxes while the mark
  is there. The first time nothing covers the editor (a resume is opened, or the recovery notice
  shows with no library) the mark comes off for good and the app is sent the `resize` it sends
  itself on the way back from Networking, so everything is measured before it is painted. Compared
  with the build before, step by step at 1280, 390 and 320 px in light and dark (the library, its
  preview, a resume opened by tap and by keyboard, every tab and pane, back to the library,
  another resume, typing, the recovery notice, both landing pages): the measured state and the
  focus are the same, and every screenshot is identical but the library at 320 px in light, where
  up to 15 pixels on curved edges differ by a few shades (not visible at ten times the size). Laying
  the paper out is what asked for its fonts, and the library's miniatures only ever use Garamond,
  so the adapter asks for the paper's own (regular, bold, italic) once the app has started: a
  resume in another font still opens with its text showing. What it costs: the first resume opened
  in a visit takes 0.43 s on the slow phone where it took 0.33 s, once; and while the library is
  open the page's fit reads as not yet checked, which only the downloads read, and they cannot be
  reached under the library. `scripts/check-policy.mjs` (in the gate) fails when the editor is laid
  out under the library, and when the fit of a resume's page is not measured once it is opened.
- **A resume's fonts go out compressed** (2026-12-05): the Resume engine serves the paper's fonts
  as TrueType (`/fonts/*.ttf`), which the gateway passed on as they came: three faces of Garamond,
  0.52 MB, on every first visit, and the Resume Builder does not say it is ready until every font
  in use has arrived (`startup.mjs` waits for `document.fonts.ready`). TrueType shrinks by a
  third, so the gateway now gzips a `font/ttf` reply like its JSON (`GZIP_TYPES`,
  `resume-builder/server.py`): Garamond's three faces are 0.36 MB. The other fonts the engine
  offers come from the machine's own fonts folder, so their sizes differ by machine (Arial here
  is 411 kB, 211 kB as sent); one over 1 MiB goes out as it comes, like any reply that large. A
  font is fixed while the engine runs and a request for one is not held back per visitor, so each
  is compressed once (10 ms for a Garamond face, 22 ms for Arial) and kept by the hash of its
  bytes. The bytes unpacked are the same, and the app is identical step by step. A Brotli copy
  would save 34 kB more and needs the engine's font files hashed at build time; not done.
- **The keyboard stays with the page**: the Resume Builder opens and focuses its library as it
  starts, which would take the keyboard from whatever the student is using even though the frame is
  inert. While its frame is closed its adapter takes no focus and hands a dialog's straight back,
  and gives the library its focus when the frame is first opened (`resume-builder/embedded.mjs`); the shell also hands back any focus an unopened module takes
  (`keepFocusOut`, `src/lib/workspace.ts`). Checked by typing in Home's search while each module
  starts: every key lands in the field.
- **Slow links**: the "not connected" screen comes once 15 seconds pass with nothing new arriving
  in a module's frame, looked at every 5 (`whenStalled`, `src/lib/workspace.ts`: its page's text,
  or a file the page finished loading; the module's own `fetch` calls don't count), not 15 seconds
  after it was opened. A slow download isn't called a failure, a stalled one still is, and a page
  that loads but never says it is ready gets the screen after 15 to 20 seconds. One large file
  shows nothing until it is whole (the Coach's script, 1.5 MB as sent), so while the frame's page
  is still loading 15 quiet seconds bring one `HEAD` request for that page instead of the screen:
  an answer within 10 seconds means the workspace is there and the wait goes on, none brings the
  screen. At 0.5 Mbps the Coach was ready at 45 s after one such request; with the gateway frozen
  the screen came 10 s after it. A start that failed
  in the background is tried again when the module is opened. At 750 kbps the Coach still opens
  (148 s); the Resume Builder there fails at 48 s through its own 20-second start limit
  (`resume-builder/app/startup.mjs`, generated from upstream), and Reconnect then carries on from
  the cache.
- **Compression**: the gateway sends every text file of 1 KiB or more coded. For the app's build
  and both modules (not the standalone page, which stays gzip), a browser that accepts Brotli gets
  the copy the build made (`node scripts/brotli-copies.mjs`, quality 11, into
  `.brotli/<SHA-256 of the file>.br`; the Dockerfile and the gate run it): 14 to 24% smaller than
  gzip. The copy is found by the file's hash, so one is never sent for a file that has changed
  since, and a file with no copy (a local workspace started without the step, a browser without
  `br`) goes gzip-coded or plain as before. Brotli is never made while serving: at that quality
  the 118 copies take 24 s on four cores and 464 MB, and the hosted instance has neither to spare.
- **The Coach's page is split** when the app is built (`node scripts/split-coach.mjs`, before the
  Brotli copies). Its stylesheet embeds 21 fonts and 3 images as base64 (1.3 MB of the page, and
  0.9 MB of the 2.5 MB it was sent as, since no compression shrinks them), and 6.8 MB of the page
  is one module script written into it, which a browser reads and compiles on the page's thread
  on every visit. The step writes the fonts, the images and the script to `.coach/` as files,
  served at `/coach/files/<start of its SHA-256>.woff2|png|js` and kept by a browser for a year,
  with a page that points at them, `.coach/<SHA-256 of coach/index.html>.html` (0.5 MB, 70 kB as
  sent), which the gateway sends in the page's place. `coach/index.html` itself is not changed.
  The script's bytes are the same and no other script is touched; the page's own security policy
  already lets it run scripts from this origin. The page's reply names the script and the
  adapter's stylesheet in a `Link` header: the page links that stylesheet last, and its script
  may not run before it is in. A plain open then fetches the text font (346 kB) and one icon
  image (31 kB) beside the page; the 20 math fonts (260 kB) and the other images load when
  something uses them. The fonts' rules sit in a stylesheet of their own that applies to nothing
  (`<style media="not all" data-wsp-fonts>`) until the adapter (`coach/embedded.js`) sees that the
  script has arrived, so the text font downloads while the Coach starts and not beside its
  script; the gate's policy check fails if that font never loads. Where the step never ran, or
  `coach/index.html` has changed since, the page goes whole as before.
- **Resume scores**: the adapter draws a library card's score from the saved one for that version
  instead of asking `/api/analyze` (local, no AI) again when the list is redrawn mid-run
  (`resume-builder/embedded.mjs` `scoreLibrary`).
- **Measure and budget**: `node scripts/bench-modules.mjs [origin] [runs] [profiles]` against a
  local workspace (see its header) times each module opened directly (cold and warm cache), from
  Home once Home has gone quiet, 3 seconds after Home loads, and again later in the visit. Compare
  builds by serving each on its own port on an idle machine. With `--check` it measures only the
  budgeted opens on the slow 4G phone, once (and once more when over, since CI's runners differ a
  lot), and exits 1 when one is over: 700 ms for the first open from Home and 210 ms for a reopen
  (the targets of 1 second and 300 ms, tightened 30% on 2026-12-04 once they were met), and 700 ms
  for the Resume Builder or Networking opened after the other one was used ("after its other
  view": the frame draws the view anew, so it is budgeted as a first open; the Resume Builder's
  355 ms is over the 300 ms target, and in the gate's own workspace it took 311 to 560 ms, so this budget
  only guards against the 735 ms and more it took before). The gate runs that
  (`scripts/check-speed.mjs`), so a change that takes the background start away, or makes opening
  slow again, fails CI.

Measured 2026-12-04 on the production build in a cloud container: main at `05da0e0` against this
change, both behind the same local gateway. Median of 5, phone at 390x844 with the CPU slowed 4x on
slow 4G (1.6 Mbps down, 150 ms). In-app opens are timed from the route change until the module's
frame is on screen with nothing over it and a frame has painted.

| Slow 4G mid-range phone                | Coach before | Coach after | Resume Builder before | Resume Builder after | Networking before | Networking after |
| -------------------------------------- | ------------ | ----------- | --------------------- | -------------------- | ----------------- | ---------------- |
| First open, from Home once it is quiet | 19.7 s       | 66 ms       | 9.08 s                | 75 ms                | 8.87 s            | 82 ms            |
| Opened again later in the visit        | 51 ms        | 47 ms       | 342 ms                | 48 ms                | 77 ms             | 40 ms            |
| Opened 3 s after Home, first visit     | 22.9 s       | 22.4 s      | 11.3 s                | 11.2 s               | 11.5 s            | 11.3 s           |
| Opened by its address, files cached    | 4.18 s       | 3.92 s      | 3.45 s                | 3.25 s               | 3.94 s            | 3.61 s           |
| Opened by its address, first visit     | 27.1 s       | 26.7 s      | 15.0 s                | 15.0 s               | 15.3 s            | 15.1 s           |

On main the first open from Home is the module's whole download and start-up; with its files
already cached it took 3.3 to 4.0 s (measured 2026-12-03 on a build of the same changes without the
background start). Opened by its address on a first visit, the Coach on main showed the false "not
connected" screen during its download; it no longer does.

What it costs, measured on the phone profile with the network unthrottled: a tap on Home that lands
within a few tenths of a second of a module starting answers in about 350 ms (worst run 672 ms)
instead of 70 to 100 ms; taps from about a second on are unaffected, and an idle Home with both
modules started does no extra work. On a first visit over slow 4G the downloads behind the start
finish about 30 s (Coach) and 40 s (Resume Builder) after Home loads.

Downloading the Coach first (2026-12-04, same phone and set-up, main at `32d2494` against the
change, median of 5): the background start no longer needs the browser to say the connection is 4G,
which only Chromium does. As a browser that says nothing (Chromium with `navigator.connection`
removed, standing in for Safari and Firefox):

| Slow 4G phone, no connection information | Coach before | Coach after | Resume Builder before | Resume Builder after | Networking before | Networking after |
| ---------------------------------------- | ------------ | ----------- | --------------------- | -------------------- | ----------------- | ---------------- |
| First open, from Home once it is quiet   | 19.7 s       | 91 ms       | 8.79 s                | 95 ms                | 8.73 s            | 136 ms           |
| Opened again later in the visit          | 49 ms        | 50 ms       | 61 ms                 | 66 ms                | 45 ms             | 38 ms            |

In Chromium as it is, every row of the first table measured the same before and after, within the
spread between runs (first open 84, 72 and 149 ms before, 72, 86 and 119 ms after).

A student who leaves Home for a drill while the Coach is still downloading (3 runs each): on main
the Coach's start-up then ran under the drill, 11 to 12 tasks of over 50 ms on the app's thread,
the longest 0.9 to 1.1 s, 3.6 to 4.6 s in all, and the Coach then opened in 56 to 111 ms. Now
nothing of the Coach runs under the drill (1 to 2 such tasks, the drill's own, 0.5 to 0.7 s in
all); the Coach starts at the student's next pause on Home, or when it is opened, which from that
drill takes its start-up, 5.1 to 7.7 s. Also tried and dropped: downloading the Coach on any page.
It brought that open down to 4.7 s but took the line from whatever the student had opened (a
module opened 3 seconds after Home 1 s later, the Coach opened by its address with its files cached
6.0 s instead of 4.3 s; one run each).

Brotli copies (2026-12-04, same phone and set-up, one build at `9a4fd0f` behind one gateway,
without and with its `.brotli` folder, median of 5). What is sent: the Coach's page 3,316,773 to
2,534,270 bytes, the Resume Builder's text files 441,216 to 360,741, Home's JavaScript 267.0 to
227.1 kB.

| Slow 4G mid-range phone                | Coach gzip | Coach Brotli | Resume Builder gzip | Resume Builder Brotli | Networking gzip | Networking Brotli |
| -------------------------------------- | ---------- | ------------ | ------------------- | --------------------- | --------------- | ----------------- |
| Opened by its address, first visit     | 27.7 s     | 22.0 s       | 15.6 s              | 14.5 s                | 15.9 s          | 14.9 s            |
| Opened 3 s after Home, first visit     | 24.1 s     | 18.8 s       | 12.6 s              | 10.9 s                | 12.5 s          | 11.0 s            |
| Opened by its address, files cached    | 4.95 s     | 4.44 s       | 3.89 s              | 3.26 s                | 4.09 s          | 3.96 s            |
| First open, from Home once it is quiet | 126 ms     | 84 ms        | 127 ms              | 98 ms                 | 98 ms           | 138 ms            |
| Opened again later in the visit        | 70 ms      | 57 ms        | 80 ms               | 57 ms                 | 42 ms           | 48 ms             |

The first two rows are the download and moved in every run (the Coach's five first visits took
27.2 to 28.3 s gzipped and 21.5 to 22.1 s Brotli-coded); the last three download nothing and
differ within the spread between runs. Home on the same build (`scripts/measure-load.mjs`, 5
runs): usable on a first visit in 2.88 s gzipped and 2.61 s Brotli-coded, the log-in in 1.34 and
1.29 s, Questions by its link in 7.10 and 6.34 s; a repeat visit downloads nothing (0.96 and
1.02 s).

The Coach's page split (2026-12-04, same phone and set-up, one build behind one gateway, without
and with its `.coach` folder, both Brotli-coded, median of 5): the page as sent 2,534,270 to
1,601,929 bytes; the Coach opened by its address on a first visit 21.9 to 18.3 s; opened 3 seconds
after Home on a first visit 19.3 to 15.0 s. The opens that download nothing are the same within
the spread between runs (first open from a quiet Home 104 and 102 ms, reopen 52 and 80 ms, by its
address with its files cached 4.5 and 4.9 s). The Coach opened in the app with each page, light
and dark, at 1440 and 320 px, gives identical screenshots. What it costs: on a first visit straight
to the Coach the text font arrives on its own, on slow 4G 0.4 to 1.3 s before the Coach shows
itself (3 runs), so on a much slower link text can show in the system font for a moment; and the
first answer with math fetches its fonts then.

The view switch counted (2026-12-04, same phone and set-up, median of 5). Until this date the
times above stopped when the frame was on screen, which for Networking was before Networking was:
its first open from Home is 330 ms (286 to 340), not the 82 to 138 ms in the tables above. The
Coach's and the Resume Builder's rows are right as they stand. An open after the other view was
used, measured for the first time:

| Slow 4G mid-range phone                       | Before | After  | Runs after |
| --------------------------------------------- | ------ | ------ | ---------- |
| Resume Builder, after Networking was used     | 779 ms | 539 ms | 469 to 653 |
| Networking, after the Resume Builder was used | 245 ms | 208 ms | 199 to 323 |
| Networking, first open from Home              | 340 ms | 330 ms | 286 to 340 |

"Before" has the frame held and timed the same way, without the two adapter changes above. Back to
the Resume Builder, the library's twenty page miniatures took 161 ms to lay out (now 48 ms) and
the fields' re-measuring 146 ms (now none), on the phone profile with the network unthrottled. The
rest is the packaged app saving, closing one view and drawing the other. Opens that need no switch
are unchanged (Coach 66 and 49 ms, Resume Builder 84 and 51 ms, Networking again 40 ms).

The frame shown with its answer, and indexed rules (2026-12-04, same phone and set-up, median of
5; "before" is the table above):

| Slow 4G mid-range phone                       | Before | After  | Runs after |
| --------------------------------------------- | ------ | ------ | ---------- |
| Resume Builder, after Networking was used     | 539 ms | 376 ms | 359 to 516 |
| Networking, after the Resume Builder was used | 208 ms | 166 ms | 161 to 224 |
| Networking, first open from Home              | 330 ms | 296 ms | 267 to 355 |

The two slowest Resume Builder runs (516 and 440 ms) had tests running beside them; two more
single runs on an idle machine gave 329 and 382 ms. The gate's own workspace is less steady for this
open (634 ms before; 560 and 346 ms after, single runs), so the budget stays at 700 ms and the app's part
is guarded by `ResumeBuilder.test.tsx`, which fails when the answer is not applied at once. In a
trace of that open on the 4x-slowed phone
the app takes about 40 ms, the packaged app's switch 240 ms (it hides Networking, draws the library
again and runs its resize handlers, forcing three style-and-layout passes), and the paint that
shows the frame follows; before, another 150 ms passed waiting for the posted answer. The rewritten
rules change that open little; they cut the style work of every pass in the Resume Builder by about
a fifth (while it starts on that phone: 975 to 1,197 ms before, 807 to 834 ms after, three runs
each), for 1.7 KB more as sent. Opens that need no switch are unchanged (Coach 68 and 59 ms, Resume
Builder 89 and 57 ms, Networking again 39 ms).

A module opened by its address, and the editor measured only when seen (2026-12-04, same phone and
set-up, median of 5; "before" is the build of the table above):

| Slow 4G mid-range phone                           | Before | After  | Runs after      |
| ------------------------------------------------- | ------ | ------ | --------------- |
| Resume Builder, by its address, files cached      | 3.33 s | 2.40 s | 2.29 to 2.50 s  |
| Networking, by its address, files cached          | 3.58 s | 2.48 s | 2.37 to 2.55 s  |
| Resume Builder, by its address, first visit       | 14.0 s | 11.7 s | 11.6 to 11.7 s  |
| Networking, by its address, first visit           | 14.1 s | 12.0 s | 11.9 to 12.1 s  |
| Resume Builder, 3 s after Home loads, first visit | 10.5 s | 9.86 s | 9.82 to 9.88 s  |
| Networking, 3 s after Home loads, first visit     | 10.7 s | 10.0 s | 9.99 to 10.03 s |
| Networking, first open from Home                  | 296 ms | 239 ms | 230 to 257 ms   |
| Networking, after the Resume Builder was used     | 166 ms | 150 ms | 133 to 185 ms   |
| Resume Builder, after Networking was used         | 376 ms | 355 ms | 304 to 404 ms   |

A first visit to Networking by its address downloads 2.5 MB where it downloaded 5.2 MB: the rest
was the document editor, fetched because Networking closed the library. With the files cached, a
direct open still revalidates about 30 files, now in five batches of six connections instead of
one file after another; the frame's own start-up work is about 0.9 s of what is left. The switch
back to the Resume Builder gains little: 21 ms on the median, inside the spread, and in a direct
comparison of the one change (seven switches, twice, alternating) 397 and 372 ms with the editor
measured before the library is shown, 356 and 350 ms after. In a trace of that open the app takes
about 25 ms; hiding Networking forces a style and layout pass (about 60 ms); `openResumeLibrary()`
draws the library again and `showModal()` forces another (about 105 ms); then style, layout and
paint (about 90 ms). Opens that need no switch are unchanged (Coach 64 and 47 ms, Resume Builder 86
and 51 ms, Networking again 38 ms; the Coach by its address 4.13 s cached and 17.9 s on a first
visit, untouched).

An untouched Home (2026-12-05, this build before and after the 10-second wait). Lighthouse mobile
(performance, defaults, headless Chromium, run from a scratch folder; five runs each) on
`/home?plan` as a new student, with `/api/plan/next` blocked because without an AI key the browser
kept that request open for 30 seconds and the recording with it (fixed by the frontend's change
to `src/data/nextStep.ts`): 79 to 83 before, 85 to 90 after, 87 to 91 with the background start
off, so the modules no longer fall inside the recording and what is left is Home's own (blocking
time 300 to 450 ms, largest paint 2.5 s simulated). The unattributed long task that ended the
Coach page's download in such recordings (about 300 ms simulated) is the inspector's: it decodes
its own copy of the 8.9 MB page when the Network domain is on. Over bare CDP without that domain
the download ends with no long task, as for a student. What the wait costs, on the slow 4G phone
with nobody touching Home (three runs each, ms after the navigation): the Coach is ready at 32.2 s
instead of 24.4 s on a first visit and at 17.6 s instead of 9.7 s with its files cached; the Resume
Builder at 41.6 s instead of 33.9 s and at 21.8 s instead of 13.7 s. After a tap, a key or a scroll
on Home the first step comes 2 seconds later, as before (the Coach's page was asked for 2.1 s after
a key). The module bench presses a key on Home once the app is up, so its rows measure a student
who has touched the page; none moved beyond the spread between runs (median of 5: Coach 57 and
43 ms, Resume Builder 80 and 50 ms, Networking 250 and 36 ms; after the other view 311 and 165 ms;
3 seconds after Home loads 14.3 s, 9.83 s and 9.98 s). Lighthouse on the final build, five more
runs: 88 to 92.

The Coach's script as a file (2026-12-05, same phone and set-up, median of 5; "before" is the
build before this change measured again the same day, since the machine read 3 to 25% slower than
the day before):

| Slow 4G mid-range phone                      | Before | After  | Runs after     |
| -------------------------------------------- | ------ | ------ | -------------- |
| Coach, by its address, files cached          | 5.11 s | 3.51 s | 3.41 to 3.76 s |
| Coach, by its address, first visit           | 18.4 s | 17.1 s | 17.1 to 17.4 s |
| Coach, 3 s after Home loads, first visit     | 15.4 s | 13.8 s | 13.7 to 13.9 s |
| Coach, first open from Home once it is quiet | 73 ms  | 72 ms  | 62 to 96 ms    |
| Coach, opened again later in the visit       | 62 ms  | 60 ms  | 45 to 72 ms    |

"Files cached" is a second visit. A browser keeps a script's compiled code only from its second
use, so from the third visit on the Coach opens by its address in 2.8 to 2.9 s (four runs; 3.9 to
4.0 s when the script was part of the page, which is compiled anew every time). With the script a
file and the fonts not held, first visits were slower than before (18.9 s by its address): the
page was read early and its text font downloaded beside the script. Holding the fonts' rules
until the script has arrived gives the first-visit rows above. The other modules' rows moved
within the spread between runs (Resume Builder 90 and 51 ms, after Networking 346 ms; Networking
375 ms on a first open, runs 238 to 459, then 45 ms, after the Resume Builder 193 ms). Because the
machine drifts, the opens from Home were also compared old against new in turn, nine runs each:
Coach 62 and 68 ms, again 52 and 50 ms; Resume Builder 86 and 81 ms, again 56 and 49 ms, after
Networking 352 and 390 ms; Networking 279 and 256 ms, again 41 and 39 ms, after the Resume Builder
194 and 193 ms. Of what is left of a direct open with the files cached, about 2 s on that phone is
the Coach's own start-up, and about 0.55 s of that is `buildCompleteSnapshot`, which verifies the
question bank and builds the search index before anything is shown.

The Resume Builder by its address (2026-12-05, same phone and set-up, median of 5, the build
before and the build after measured one after the other):

| Slow 4G mid-range phone                      | Before | After  | Runs after     |
| -------------------------------------------- | ------ | ------ | -------------- |
| Resume Builder, by its address, files cached | 2.55 s | 1.99 s | 1.87 to 2.08 s |
| Resume Builder, by its address, first visit  | 11.9 s | 9.4 s  | 9.3 to 9.5 s   |
| Networking, by its address, files cached     | 2.57 s | 2.43 s | 2.31 to 2.62 s |
| Networking, by its address, first visit      | 12.1 s | 9.6 s  | 9.5 to 9.6 s   |
| Coach, by its address, files cached          | 3.78 s | 3.70 s | 3.49 to 4.16 s |
| Coach, by its address, first visit           | 17.3 s | 13.6 s | 13.2 to 14.3 s |
| Resume Builder, 3 s after Home, first visit  | 10.1 s | 10.1 s | 10.1 to 10.3 s |
| Networking, 3 s after Home, first visit      | 10.2 s | 10.3 s | 10.2 to 10.4 s |
| Coach, 3 s after Home, first visit           | 14.1 s | 14.4 s | 14.3 to 15.0 s |

The first visits by an address gained the most, and all of it from the wait: the other pages'
files no longer share the line with the module the visit came for, and come after it. With the
files cached, the Resume Builder's gain is the thirty round trips it no longer makes and the spans
no longer restyled (0.34 s together, old against new in turn) and the wait (0.3 s more: the other
pages' code is no longer read on the thread while the module starts). Networking gains less
because it is the Resume Builder's start followed by a switch of view. Of the 2 s left, about 1 s
is the packaged app's own start-up (drawing everything, then opening its library, with a dozen
style passes over the whole page that its own code asks for) and about 0.6 s passes before the
module's first line runs (the app's page, the app's start, then the module's page, each asked
about).

The opens from Home were compared old against new in turn, eighteen runs each, since they differ
by up to 40% between two sittings: Coach 67 and 67 ms, again 51 and 49 ms; Resume Builder 79 and
86 ms (slower by some 7 ms in five rounds of six, cause not found), again 50 and 49 ms, after
Networking 341 and 344 ms; Networking 265 and 260 ms, again 40 and 36 ms, after the Resume Builder
177 and 186 ms.

The Resume Builder by its address once its redirect is remembered and its editor has no boxes
under the library (2026-12-05, same phone and set-up, median of 5, the build before and the build
after measured one after the other):

| Slow 4G mid-range phone                           | Before | After  | Runs after     |
| ------------------------------------------------- | ------ | ------ | -------------- |
| Resume Builder, by its address, files cached      | 2.27 s | 1.50 s | 1.39 to 1.59 s |
| Resume Builder, by its address, first visit       | 9.4 s  | 9.2 s  | 9.2 to 9.3 s   |
| Networking, by its address, files cached          | 2.49 s | 1.77 s | 1.54 to 2.23 s |
| Networking, by its address, first visit           | 9.7 s  | 9.6 s  | 9.3 to 9.9 s   |
| Resume Builder, 3 s after Home, first visit       | 10.1 s | 9.8 s  | 9.8 to 10.0 s  |
| Networking, 3 s after Home, first visit           | 10.3 s | 10.4 s | 10.0 to 10.8 s |
| Coach, by its address, files cached (not changed) | 3.70 s | 3.38 s | 3.27 to 3.57 s |
| Coach, by its address, first visit (not changed)  | 13.6 s | 13.1 s | 13.1 to 13.4 s |

Nothing of the Coach changed, so its rows show how much faster the machine read during the second
run (4 to 9%). Old against new in turn, five pairs, the Resume Builder by its address with its
files cached went from 1.81 to 1.41 s: 0.12 s is the round trip the remembered redirect saves, the
rest the five layouts of an editor nobody can see. Networking by its address gains the same, being
the Resume Builder's start followed by a switch of view.

The opens from Home, old against new in turn, nine runs each (the machine read slower in this
sitting than in the five-run one): Resume Builder 127 and 97 ms, again 83 and 76 ms, after
Networking 451 and 321 ms (403 and 251 ms in the five-run sitting); Networking 359 and 263 ms,
again 44 and 45 ms, after the Resume Builder 221 and 186 ms; Coach, which did not change, 82 and
86 ms, again 61 and 81 ms. The switches gain because the editor is not laid out under the library
or under Networking until a resume has been opened. Once one has been, the way back from Networking
shows the editor and not the library, and takes 230 ms (211 to 312, five runs, against 364 ms
with the library in the same sitting, in turn).

A resume's fonts compressed (2026-12-05, same phone and set-up, median of 5, the build before and
the build after measured one after the other; the files-cached rows did not change and read 1.66
to 1.80 s for the Resume Builder in this sitting, noisier than the one above):

| Slow 4G mid-range phone                          | Before  | After   | Runs after       |
| ------------------------------------------------ | ------- | ------- | ---------------- |
| Resume Builder, by its address, first visit      | 9.24 s  | 8.44 s  | 8.35 to 8.61 s   |
| Networking, by its address, first visit          | 9.47 s  | 8.63 s  | 8.57 to 8.80 s   |
| Resume Builder, 3 s after Home, first visit      | 9.97 s  | 9.37 s  | 8.99 to 9.52 s   |
| Networking, 3 s after Home, first visit          | 10.29 s | 9.51 s  | 9.28 to 9.81 s   |
| Coach, by its address, first visit (not changed) | 13.49 s | 13.57 s | 13.15 to 13.68 s |

A first visit to the Resume Builder downloads 2,356 kB where it downloaded 2,520 kB. On slow 4G
the line carries about 200 kB a second and is never idle before the module is ready, so a first
visit is what is downloaded before then: the packaged app's own text font (346 kB, the whole of
Inter, preloaded by its page; the app shell uses a 73 kB Latin subset of the same family), the
paper's fonts (355 kB), the packaged app's code and styles (about 400 kB), the app shell (about 290 kB) and the first data (about 45 kB). Until 2026-12-05 the bench's files-cached row went to the module's address from the module's own
page; it now starts from a blank page, as a link or a bookmark does, so the navigation no longer
waits for the old page's frame to go. For the Resume Builder that reads about 0.1 s shorter than
the rows above (1.43 against 1.52 s, six pairs in turn). Two three-run benches the new way, the
same afternoon: Resume Builder 1.51 and 1.30 s, Networking 1.81 and 1.65 s, Coach 4.22 and 3.49 s
(the first began in a slow spell; timed apart, the Coach read the same from a blank page as by
reload, 3.35 s on a second visit and 2.9 to 3.1 s from the third).

What remains: the Resume Builder opened after Networking was used takes 250 to 360 ms from one
sitting to the next while no resume has been opened in the visit (230 ms once one has), around the
300 ms target for an open after the first; most of it is the packaged app drawing its library again on
every return (`openResumeLibrary` in upstream's `app.js`, which changes only through
`scripts/resume-app.patch` and a rebuild); a module opened by its address, or before its background start has finished, still
takes its own start-up (1.5 to 3.4 s with its files cached) or its download, and the Coach's part
of that is in its frozen bundle (building its search index on first use needs its source, which is
not in this repository); the Coach's page still
embeds its PDF reader's worker (1.4 MB of base64 in its script, about 0.35 MB as sent), which could
be a file of its own only by changing that script; the Resume Builder's
download and start-up still come together, so its start-up can run under a page the student left
Home for; Safari and Firefox are covered by the code path but were not run (only Chromium is
installed where this was measured).

## Repository layout and generated files

`src/` is the source of truth; `README.md` "Layout" maps it, and `CLAUDE.md` "Generated files" lists
the outputs never edited by hand (`WSP Interview Prep.html`, `dist/`, `dist-api/`,
`resume-builder/app/`, `runtime/coach/dist/`). The Interview API is `server/` (prompts and
provider calls) wrapped by `api/` and served by `scripts/serve-api.mjs`; its routes are
`/api/drill`, `/api/session`, `/api/interview`, `/api/plan` and `/api/plan/next`, plus
`/api/drill/status` (`server/http.ts`). `/api/voice`, `/api/voice/status` and
`/api/voice/transcribe` are the gateway's own (`resume-builder/server.py` `audio`). In dev,
`vite.config.ts` serves the same handlers.

## Packaging

- The app's source is `src/**`. Rebuild generated output with
  `npm run build && npm run build:single && npm run build:api`. None of it is in git:
  `WSP Interview Prep.html` must be built with `npm run build:single` before it can be opened or
  served at `/WSP%20Interview%20Prep.html`.
- Resume Builder comes from the upstream checkout `~/Desktop/render-deploy-wsp`.
  `scripts/build-resume.mjs` copies its public allowlist, approved assets and notices, then applies
  asserted integration transforms, and records the source app's hash. The packaged public files
  are hashed in `resume-builder/manifest.json`; all 161 match the committed `resume-builder/app/`
  files. Refreshing them (`npm run build:resume`) is an owner decision.
- Coach comes from the "WSP - HTML" release (revision `e99e7d79a6f07fd5727017e08e7309968c20a5ad`).
  `scripts/build-coach.mjs` verifies the keyless standalone artifact's hash before packaging it;
  `coach/provenance.json` records the hashes. The Coach uses only the main question bank: the build
  generates its question data from `src/data/questions` (`scripts/coach-questions.mjs`), so rebuild
  it after the questions change. Contracts and checks: `coach/README.md`.
- `scripts/package-runtime.mjs` copies the backend engines into `runtime/` and records their hashes
  in `runtime/manifest.json`; it verifies the source and generated frontend first and reapplies
  the `scripts/*.patch` source adaptations.

## Local workspace and ports

`Start WSP Workspace.command` (or `npm run start:workspace`) starts whatever is missing without
replacing running processes, then opens `/home` (`resume-builder/launch.py:159-193`). It needs
`uv`, `node` 22 and `npm` on PATH; the first launch installs the Resume engine's dependencies into
the ignored `.workspace-runtime/`.

| Service           | Port                                                         |
| ----------------- | ------------------------------------------------------------ |
| Workspace gateway | first free of 18897-18906, saved in `.workspace-port`        |
| Resume engine     | 18895                                                        |
| Interview API     | 18896                                                        |
| Coach             | 4195 (the original Books-enabled app on 4194 stays separate) |

- **Keys**: the launcher takes `DEEPSEEK_API_KEY` and `BRAVE_SEARCH_API_KEY` from the environment,
  else the macOS Keychain (account `codex-wsp-html`), and gives the DeepSeek key to the Resume
  engine, Coach and Interview API (`resume-builder/launch.py:60-86`, `:178-179`). `npm run dev`
  reads its keys from `.env` instead (`vite.config.ts:81-92`).
- **`npm run dev`** serves the Interview API itself and proxies `/api`, `/coach-api`, `/fonts`,
  `/resume-builder/` and `/coach/` to the running workspace (the port in `.workspace-port`, or
  `WSP_WORKSPACE_ORIGIN`; `vite.config.ts:52-74`).
- Browser storage is per origin, so data saved on one port is not visible on another; use the
  export/import tools to move it deliberately. Opening `WSP Interview Prep.html` directly
  (`file://`, after `npm run build:single`) works for the interview content; the embedded
  modules need the HTTP workspace.

## Hosting

- Source of truth: the private `clementeschuster74-ops/wsp-career-prep` repository, branch `main`.
- **Never deploy to Render.** The app no longer runs there: its Render service was deleted on
  2026-12-03, `render.yaml` is gone, and `.claude/settings.json` denies Claude Code's Render tools.
  The hosted-mode notes below describe how the code behaves on any HTTPS host: Dockerfile
  `./Dockerfile`, context `.`, health path `/healthz`, origin from `WSP_PUBLIC_ORIGIN`.
- `WORKSPACE_PUBLIC_ACCESS=true` disables the browser login prompt while keeping Host, Origin and
  path checks and server-only provider keys. The app and AI endpoints are public, so provider usage
  is billed to the service's accounts. Saved resumes, contacts and conversations stay in each
  visitor's browser. To restore private access, set it to `false` and set both
  `WORKSPACE_USERNAME` and `WORKSPACE_PASSWORD`. A hosted workspace whose password is under 15
  characters still starts, and its start-up log says so (`configuration` in
  `scripts/start-workspace.py`; the owner's choice, 2026-12-04): the wrong-password limit below
  counts by address, so length is what stops guessing. Hosted Gmail is disabled.
- **Workspace login tries**: after thirty wrong passwords from one address (an IPv6 /64) in 10
  minutes, new sign-ins from that address get 429 `LOGIN_LOCKED` with `Retry-After: 600` until
  they end, even with the right password (`access` in `resume-builder/server.py`). A request
  without a password is only asked for one, and the same wrong password sent again (a saved one
  that is out of date) counts once. A browser that signed in before the lock carries on: the app
  page gave it a `wsp_known` cookie, which only this process can make and which still needs the
  right password. The trade-offs: new sign-ins behind that address (a campus network) wait with
  it, as does the Apple app, which has no cookie and shows this 429 as unreachable; a page
  elsewhere that keeps opening the workspace with made-up passwords can lock its visitor's
  address for new sign-ins; the cap slows one address, not a guesser with thousands of them, and
  once 20,000 addresses hold counts a new one is refused only its wrong tries; and where every
  visitor arrives from one proxy address (no `WSP_TRUSTED_PROXY_CIDRS`) there is no cap at all,
  so set the proxy's range on any host that has one and use a long password.
- **Content security policy**: the app page's policy is enforced (`MAIN_CSP` in
  `resume-builder/server.py`): scripts only from this origin plus the hashed pre-paint theme
  script, connections only to this origin and `api.openai.com`, no plugins, same-origin frames.
  `test_delivery.py` fails when the theme script's hash stops matching. The standalone
  `WSP Interview Prep.html` is one inline script, so there the policy only reports. The Resume
  Builder and the Coach keep their own enforced policies. `scripts/check-policy.mjs` opens every
  page and embedded tool in a browser and fails on a violation, a tool that does not open, a font
  that does not load, or a voice step the policy stops (spoken line, dictation, GPT-Live's browser
  side). No provider is called. The gate runs it on every change, against the workspace
  `scripts/check-speed.mjs` starts; to run it alone, point `WSP_WORKSPACE_ORIGIN` at a workspace
  on spare ports.
- **Memory**: native document PDF rendering once exceeded 512 MiB on the live instance (2026-10-06).
  Only the live workload proves the budget is safe. What keeps it down: Books data is not shipped;
  native exports and the visual Coach share one browser slot (a busy request gets a retry message
  and the draft is untouched); bounded Node heaps; large assets stream in 64 KiB chunks; renderer
  readiness is reused; render workers own their whole process tree (timeouts, cancellation,
  orphaned Chromium); job-feed refreshes reuse one TLS context in two-worker batches; the
  supervisor serves the gateway itself; `scripts/resume-memory.patch` releases decoded DOCX
  buffers before rendering; the image's final stage installs root npm packages with `--omit=dev`
  and no provider SDK ships.
- **Measuring**: `python scripts/profile-render.py pdf|image|visual --render-log` inside the Linux
  container logs cgroup memory and per-process memory every 200 ms on synthetic fixtures.
  Back-end comparisons between two trees: `scripts/profile-backend.py`,
  `scripts/check-backend-equivalence.py`, `scripts/check-retrieval-performance.mjs` and
  `scripts/check-runtime-dependencies.mjs`; `profile-backend.py` uses temporary copies and unused
  ports and never restarts running services. API latency through the gateway (p50, p95, p99, one at
  a time and in parallel, and bytes per reply): `node scripts/bench-backend.mjs <gateway origin>`,
  against a workspace on spare ports with synthetic data, since it posts usage events.
- **API time budget**: every non-AI route answers in under 150 ms at p95, one request at a time.
  `scripts/check-speed.mjs` (part of `npm run check`) starts the four services on spare ports
  with a synthetic Applications feed, a throwaway database and the stand-in AI provider, runs the
  benchmark with `--budget 150`, and fails the gate when a route is over. Two routes are over and
  held to their own limits in `scripts/bench-backend.mjs` until fixed: the resume check
  (`/api/analyze`, about 210 ms: it builds the PDF and reads it back, once) and the Word export
  (`/api/docx`, about 160 ms). The command center's summary is not in the gate: its time depends on
  how many events exist.
- **Loading budgets**: the same check then opens the log-in and Home in headless Chromium as a
  mid-range phone on slow 4G (1.6 Mbps, 150 ms round trip, CPU 4x slower), five times each, and
  fails the gate when a median is over its budget in `scripts/measure-load.mjs` (`BUDGETS`): time
  until the screen is usable, largest paint, layout shift and the compressed JavaScript Home waits
  for. Each budget is listed beside the product's target (Home usable in 2.0 s on a first visit and
  0.5 s on a repeat visit, largest paint 1.8 s, layout shift 0.05, 150 kB of JavaScript). A budget
  is the slowest of GitHub's runners so far plus about 10 to 20% (their times differ by up to two
  thirds between runs, so a row over its budget is measured once more), and only goes down: the
  change that makes the app faster lowers it, until it is the target. The check uses the Resume runtime's
  Playwright (`WSP_RESUME_SOURCE`, or a workspace started here once); CI installs it and its
  Chromium apart from the checkout (`.github/workflows/ci.yml`), and a machine without them skips
  the loading budgets with a notice.
- **API reply sizes**: the gateway gzips a proxied reply for a browser that accepts it when the
  reply is whole JSON or text of 1 KiB to 1 MiB (`whole_text` in `resume-builder/server.py`; the
  Resume Builder's `/api/bootstrap` goes from 98 KB to 21 KB), never a stream, and never the
  owner's data. `GET /api/tracker` keeps a gzip copy with its cached list and an ETag, so a browser
  holding the current list gets a 304.

## Operations

### Deployment

- **Image** (`Dockerfile`): a `node:22-bookworm-slim` stage runs `npm ci --include=dev` and
  `npm run build && npm run build:single && npm run build:api`, then makes the Brotli copies
  (`node scripts/brotli-copies.mjs`; `Dockerfile:1-10`). The runtime is
  `python:3.12-slim-bookworm` with that Node copied in, root `npm ci --omit=dev`, the Resume
  Python requirements and Playwright Chromium (`Dockerfile:12-24`). It copies `dist/`,
  `dist-api/`, the single HTML file and `.brotli/`, assembles `runtime/resume` from
  `resume-builder/app`, and runs as uid 10001 (`Dockerfile:25-36`). The build fails unless
  `verify-renderer.mjs`, `check-bind.py`, `check-packaged.mjs` and `check-small-instance.mjs` pass
  (`Dockerfile:37-40`).
  Outside the image, `check-packaged.mjs` takes `RESUME_PYTHON` and `RESUME_TEST_NODE_MODULES`
  (`runtime/resume/check-packaged.mjs:19-23`).
  `scripts/package-runtime.mjs` is not run in the image; `runtime/` is its committed output. V
- **Start**: `CMD python scripts/start-workspace.py` on port 10000 (`Dockerfile:41-42`). The
  supervisor exits 1 without `WSP_PUBLIC_ORIGIN` or `RENDER_EXTERNAL_URL`, and refuses any
  `*_API_KEY` without a login or `WORKSPACE_PUBLIC_ACCESS=true`
  (`scripts/start-workspace.py:18-28`). It starts the gateway first
  (`scripts/start-workspace.py:108-113`), then the Resume engine (18895), Coach (4194, 64 MiB
  heap) and Interview API (18896, 64 MiB heap) (`scripts/start-workspace.py:116-122`). Children
  must be ready within 90 s, and any child exit stops the service
  (`scripts/start-workspace.py:54-69`, `scripts/start-workspace.py:127-134`). V
- **`GET /healthz`** is answered by the gateway with no login (`resume-builder/server.py:443`). It
  returns 200 as soon as the gateway serves files, even while children are still starting; the
  body reports each child's readiness and `draining` (`resume-builder/server.py:672-679`). API
  calls wait up to `WSP_READY_TIMEOUT` for their child (`resume-builder/server.py:289-291`). V
- **`GET /version`** is proxied to the Interview API (`resume-builder/server.py:660-661`,
  `server/http.ts:74`) and returns `{sha, builtAt}`. Both are baked in when the API is built
  (`scripts/build-api.mjs:3-20`): the SHA from `RENDER_GIT_COMMIT` or `git rev-parse HEAD`, else the
  runtime `RENDER_GIT_COMMIT`, else `development` (`server/http.ts:26-30`). V The image excludes
  `.git` (`.dockerignore:1`) and declares no build `ARG`, so on Render the SHA probably comes from
  the runtime `RENDER_GIT_COMMIT`. R
- **Shutdown**: on SIGTERM the gateway stops admitting and drains for `WSP_DRAIN_TIMEOUT`
  (`resume-builder/server.py:293-303`); hosted, new connections get 503 while it drains
  (`resume-builder/server.py:245-275`), and `server.py`'s own entry point (the local launcher)
  refuses them and resets any already queued (`resume-builder/server.py:738-741`). Then children
  get SIGTERM and, after 10 s, SIGKILL (`scripts/start-workspace.py:72-89`,
  `scripts/start-workspace.py:135-144`). V

### Rollback

1. **Previous deploy**: none; nothing is deployed, and nothing is ever deployed to Render.
2. **Code**: `git revert` on `main`. Pushing is the user's decision.
3. **Kill switch**: set `AI_DISABLED=1`. The gateway then answers 503 `ai_unavailable` with
   `Retry-After: 60` to every paid route and to background job-search admission, before anything
   is proxied, and the owner key does not bypass it (`resume-builder/server.py:196-199`,
   `resume-builder/server.py:646-657`, `resume-builder/server.py:385`). Any of `1`, `true` or `yes`
   (any case, spaces trimmed) works in every service (see the `AI_DISABLED` row below). V
4. **Soft switch**: set `AI_DAILY_BUDGET=0`. Hosted non-owner paid calls get 503 with
   `Retry-After` until UTC midnight; owner calls still pass, and so does the weight-0
   `/api/job-watch` request (its background provider calls are refused)
   (`resume-builder/server.py:128`, `resume-builder/server.py:200-202`,
   `resume-builder/server.py:215-221`). V
5. **Restart needed**: the gateway reads its limits once, when it starts
   (`resume-builder/server.py:229-234`), so any environment change needs a restart. V On Render,
   saving an environment change restarts or redeploys the service. R An out-of-range or non-integer
   limit makes startup fail with "Workspace startup failed" and exit 1
   (`resume-builder/server.py:165-172`, `scripts/start-workspace.py:132-134`). V Whether Render
   then keeps the previous deploy serving is not known. R

### Environment variables

Read once at process start unless noted. Secret = never log, never commit, never put in a URL. For
`npm run dev`, `.env` holds the dev subset (`.env.example`).

| Name                                                          | Read at                                                                                                                                                                                                                                                                                        | Default                                                                                  | Effect                                                                                                                                                                                                                                                           | Secret                              |
| ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------- |
| `AI_DISABLED`                                                 | `resume-builder/server.py:182`; `resume-builder/live_voice.py:274`; `server/request.ts:12`; `runtime/resume/provider_guard.py:36`; `runtime/coach/scripts/deepseek-coach.mjs:2229`; `runtime/coach/scripts/coach-web-search.mjs:23`; `runtime/coach/scripts/study-playlist-generation.mjs:380` | unset                                                                                    | Stops AI. Every service accepts `1`, `true` or `yes`, any case, surrounding whitespace ignored, as `runtime/resume/provider_guard.py:36` (Python and Node differ only on exotic characters such as a leading byte-order mark)                                    | no                                  |
| `AI_DAILY_BUDGET`                                             | `resume-builder/server.py:181`                                                                                                                                                                                                                                                                 | 1000 (0 to 1,000,000)                                                                    | Gateway-wide weight units per UTC day; weights in `resume-builder/server.py:95-112`                                                                                                                                                                              | no                                  |
| `AI_IP_CALLS_PER_10MIN`                                       | `resume-builder/server.py:180`                                                                                                                                                                                                                                                                 | 60                                                                                       | Per-IP token bucket of paid calls, refilled continuously (`resume-builder/server.py:209-214`)                                                                                                                                                                    | no                                  |
| `WSP_OWNER_KEY`                                               | `resume-builder/server.py:183`                                                                                                                                                                                                                                                                 | empty (off)                                                                              | Owner bypass, see below; removed from children (`scripts/start-workspace.py:100`)                                                                                                                                                                                | yes                                 |
| `WSP_MAX_REQUESTS`                                            | `resume-builder/server.py:232`                                                                                                                                                                                                                                                                 | 16 (1 to 64)                                                                             | Concurrent proxied requests (`/version`, `/api/*`, `/coach-api/*`, `/fonts/*`) and POST body reads (all but the loopback-only, 1 KiB `/_internal/ai-admission`), taken before the body is read (`resume-builder/server.py:637-643`); static GETs are not counted | no                                  |
| `WSP_MAX_AI_REQUESTS`                                         | `resume-builder/server.py:193`                                                                                                                                                                                                                                                                 | 4 (1 to 32)                                                                              | Concurrent paid calls through the gateway; owner included                                                                                                                                                                                                        | no                                  |
| `WSP_READY_TIMEOUT`                                           | `resume-builder/server.py:233`                                                                                                                                                                                                                                                                 | 15 s (0 to 90)                                                                           | How long an API call waits for its child                                                                                                                                                                                                                         | no                                  |
| `WSP_DRAIN_TIMEOUT`                                           | `resume-builder/server.py:234`                                                                                                                                                                                                                                                                 | 10 s (0 to 20)                                                                           | Shutdown drain                                                                                                                                                                                                                                                   | no                                  |
| `WSP_TRUSTED_PROXY_CIDRS`                                     | `resume-builder/server.py:186-187`                                                                                                                                                                                                                                                             | empty                                                                                    | Proxies allowed to vouch for `X-Forwarded-For` (`resume-builder/server.py:148-162`)                                                                                                                                                                              | no                                  |
| `WSP_BROWSERS_PER_ADDRESS`                                    | `resume-builder/server.py` (`GatewayControls`)                                                                                                                                                                                                                                                 | 3 (1 to 1000)                                                                            | How many browsers' allowance one visitor address may use between its browsers (Limiter caveats, "Per browser")                                                                                                                                                   | no                                  |
| `AI_MAX_INFLIGHT`                                             | `server/request.ts:82-83`                                                                                                                                                                                                                                                                      | 8                                                                                        | Node API AI calls at once; read per request                                                                                                                                                                                                                      | no                                  |
| `WSP_INTERNAL_AI_TOKEN`                                       | `resume-builder/server.py:184`; `runtime/resume/job_web_search.py:138`                                                                                                                                                                                                                         | random per start (`scripts/start-workspace.py:99`)                                       | Authenticates the Resume engine's background admission (`resume-builder/server.py:367-388`)                                                                                                                                                                      | yes                                 |
| `WSP_INTERNAL_GATEWAY_ORIGIN`                                 | `runtime/resume/job_web_search.py:139`                                                                                                                                                                                                                                                         | set by the supervisor (`scripts/start-workspace.py:118`)                                 | Where background admission is requested                                                                                                                                                                                                                          | no                                  |
| `WSP_PUBLIC_ORIGIN`, `RENDER_EXTERNAL_URL`                    | `scripts/start-workspace.py:19`; `resume-builder/server.py:721`                                                                                                                                                                                                                                | none; required hosted                                                                    | Canonical HTTPS origin; when set, hosted limits apply (`resume-builder/server.py:655`)                                                                                                                                                                           | no                                  |
| `WORKSPACE_PUBLIC_ACCESS`                                     | `resume-builder/server.py:91`; `scripts/start-workspace.py:23`                                                                                                                                                                                                                                 | unset                                                                                    | `true` turns off the login                                                                                                                                                                                                                                       | no                                  |
| `WORKSPACE_USERNAME`, `WORKSPACE_PASSWORD`                    | `resume-builder/server.py:88`                                                                                                                                                                                                                                                                  | empty                                                                                    | Optional Basic login, constant-time compare (`resume-builder/server.py:451`); removed from children                                                                                                                                                              | password: yes                       |
| `PORT`                                                        | `scripts/start-workspace.py:25`; `resume-builder/server.py:715`; `scripts/serve-api.mjs:6`; `runtime/resume/deployment.py:7`                                                                                                                                                                   | 10000 hosted, 18897 local gateway, 18896 API                                             | Listener port                                                                                                                                                                                                                                                    | no                                  |
| `DEEPSEEK_API_KEY`                                            | `server/deepseek.ts:16`; `runtime/coach/scripts/serve-dist.mjs:90`; `runtime/resume/ai_service.py:1122-1123`                                                                                                                                                                                   | none                                                                                     | All text AI                                                                                                                                                                                                                                                      | yes                                 |
| `DRILL_MODEL`                                                 | `server/drill.ts:84`                                                                                                                                                                                                                                                                           | `deepseek-v4-flash`                                                                      | Drill model                                                                                                                                                                                                                                                      | no                                  |
| `OPENAI_API_KEY`                                              | `resume-builder/live_voice.py:276`                                                                                                                                                                                                                                                             | none                                                                                     | All voice: GPT-Live, spoken lines and dictation, in the gateway only. Removed from children hosted (`scripts/start-workspace.py:100`); Resume AI never uses it                                                                                                   | yes                                 |
| `DEEPSEEK_BASE_URL`, `DEEPSEEK_MODEL`                         | `runtime/resume/ai_service.py:1120-1126`                                                                                                                                                                                                                                                       | `https://api.deepseek.com`, `deepseek-flash`                                             | Resume AI endpoint and model (DeepSeek only; with no `DEEPSEEK_API_KEY` Resume AI is off)                                                                                                                                                                        | no                                  |
| `GEMINI_API_KEY`                                              | `runtime/resume/job_web_search.py:170-171` (the engine's Gemini dictation is no longer reachable: the gateway answers `/api/voice/transcribe`)                                                                                                                                                 | none                                                                                     | Job search                                                                                                                                                                                                                                                       | yes                                 |
| `BRAVE_SEARCH_API_KEY`                                        | `runtime/coach/scripts/serve-dist.mjs:91`                                                                                                                                                                                                                                                      | none (search off)                                                                        | Coach Web Search                                                                                                                                                                                                                                                 | yes                                 |
| `WSP_QUESTION_REPORTS_UPSTREAM`                               | `runtime/coach/scripts/serve-dist.mjs:118`, only for the Coach run on its own: the workspace gateway keeps reports itself                                                                                                                                                                      | unset: reports get 503 (`runtime/coach/scripts/serve-dist.mjs:271-275`)                  | HTTPS `.../functions/v1/question-reports` URL                                                                                                                                                                                                                    | treat as private                    |
| `DATABASE_URL`                                                | `resume-builder/server.py:140` (`owner_store`)                                                                                                                                                                                                                                                 | locally a SQLite file, `.private/workspace.db`; hosted, unset: reports and usage get 503 | a Postgres URL (Render: the database's Internal Database URL)                                                                                                                                                                                                    | secret: holds the database password |
| `WSP_OWNER_PASSWORD`                                          | `resume-builder/server.py` (`signed_in`, `sign_in`)                                                                                                                                                                                                                                            | empty: the command center is open locally, closed hosted                                 | 15+ characters; the command center sign-in                                                                                                                                                                                                                       | secret                              |
| `RENDER_GIT_COMMIT`                                           | `scripts/build-api.mjs:3`; `server/http.ts:26`                                                                                                                                                                                                                                                 | none                                                                                     | `/version` SHA                                                                                                                                                                                                                                                   | no                                  |
| `RENDER`                                                      | `runtime/resume/deployment.py:17`; `runtime/resume/job_web_search.py:140`                                                                                                                                                                                                                      | unset                                                                                    | Resume engine treats the process as hosted                                                                                                                                                                                                                       | no                                  |
| `RESUME_APP_PORT`, `RESUME_BIND_HOST`, `RESUME_PUBLIC_ORIGIN` | `runtime/resume/deployment.py:7`; `runtime/resume/deployment.py:29`; `runtime/resume/deployment.py:14`                                                                                                                                                                                         | set by the supervisor (`scripts/start-workspace.py:117`)                                 | Resume engine listener                                                                                                                                                                                                                                           | no                                  |
| `VITE_HIDE_DEMO` (build time)                                 | `src/components/sidebar/DemoMenu.tsx:10`                                                                                                                                                                                                                                                       | unset: the demo menu shows                                                               | Not set by the `Dockerfile` (see U8)                                                                                                                                                                                                                             | no                                  |

### Owner key (`WSP_OWNER_KEY`)

1. Generate a long random value (for example `openssl rand -base64 32`) and set it as
   `WSP_OWNER_KEY` in the hosted service's environment, then let the service restart.
2. In each browser, on each origin, open devtools once and run
   `localStorage.setItem('wsp-owner-key', '<value>')`. Nothing in the app writes this key; it is
   only read (`src/lib/ownerFetch.ts:15`, `resume-builder/embedded.mjs:8`, `coach/embedded.js:39`,
   and `resume-builder/app/wsp-voice.mjs` for Resume voice requests).
3. The app then sends it as `X-WSP-Owner` only on same-origin POSTs to paid paths, with
   `redirect: 'error'` (`src/lib/ownerFetch.ts:3-21`). Blocked storage or no key sends the request
   without it (`src/lib/ownerFetch.ts:23-25`).
4. The gateway accepts exactly one such header (`resume-builder/server.py:654`) and compares
   SHA-256 digests with `hmac.compare_digest`, which is constant-time and hides the length; an
   empty server value never matches (`resume-builder/server.py:200`).
5. **Bypasses** the per-IP bucket and the daily budget for hosted, non-background paid calls
   (`resume-builder/server.py:201-202`).
6. **Does not bypass** `AI_DISABLED` (`resume-builder/server.py:198`), `WSP_MAX_AI_REQUESTS`
   (`resume-builder/server.py:649-650`), `WSP_MAX_REQUESTS` (`resume-builder/server.py:639-642`),
   body caps (`resume-builder/server.py:339`), the Node `AI_MAX_INFLIGHT` cap, or background job
   search admission (`resume-builder/server.py:385`). A wrong key raises no error; normal limits
   apply.
7. **Not forwarded or logged**: the proxy's header allowlist leaves it out
   (`resume-builder/server.py:575`), and the request log has no headers or bodies
   (`resume-builder/server.py:417-422`).
8. **Rotate** by changing `WSP_OWNER_KEY` and redeploying, then setting the new value in each
   browser. The old value stops working when the new process starts.

Locally (no public origin) every call is admitted and the key does nothing
(`resume-builder/server.py:201`).

### Owner data: reports, usage and the command center (`DATABASE_URL`)

The gateway keeps four tables (`resume-builder/store.py`): **reports** (Report a problem on a
question, Send feedback from the profile card, the Coach's own Flag), **events** (usage),
**visitors** (each browser's first and last visit, the name the student gave on the welcome screen,
role and phone/tablet/desktop) and **account_changes** (every name or role change the owner makes,
with what it was before; only added to). Usage is keyed by a random browser ID (the same one reports
carry), and the name sits only on the visitor row, never in an event; no note, answer, chat text or
URL query is sent: active
seconds on each page and question (counted while the tab shows and the student did something in the
last two minutes, with the UTC hour and weekday), answers revealed, marks, each drill's score out of
10, band and which key points it hit, partly made or missed (in the question's order), study
concepts understood or shaky, answered AI turns by mode, study sessions and mock interviews started
and finished, with a finished mock's average (`src/lib/analytics.ts`, hooked into
`src/data/progress.ts` and `src/lib/aiTransport.ts`). The command center shows everyone as a bento
(`src/components/owner/`, `store.summary()`): the range's headline figures with their change from
the range before (practicing, active and new students, drills, AI turns, mocks, active time),
students each week for 12 weeks (new and returning), who's around (active today, 7 and 30 days,
daily over monthly, and everyone split by when last seen, so dormant students don't swell a rate),
every day (students or time), how far students got, when students practice (students per weekday
and hour in the owner's time zone) and the peak hours, retention by first week, drill results,
where the time goes and where students ask the AI; then topics weakest first, questions by time,
lowest score or most marked weak, students and reports, filterable by role. Export downloads the
whole summary as JSON with what each field means, the students as CSV, or copies a Markdown brief
for ChatGPT (`insights.ts`) and each student on their own page (`/command-center?student=<id>`: topics they
do well or badly on, the key points their drills keep missing, time and score trend per question,
study concepts, mocks, reports and recent activity), where the owner can also change the student's
name and role: their app takes the change with the reply to its next usage batch
(`POST /api/owner/student`; until it does, the owner's values stand). Browsers with Global Privacy
Control, the standalone file and the owner's own browser (one that signed in to the command center,
or holds the owner key) send nothing. The welcome screen's name field and the profile card tell
students their name, role and practice are shared with Wall Street Prep.

- **Locally** both live in `.private/workspace.db` (SQLite, git-ignored). The command center is
  open at `http://127.0.0.1:<port>/command-center`, linked from the profile card, unless
  `WSP_OWNER_PASSWORD` is set, which asks for it here too.
- **Sign-in** (`WSP_OWNER_PASSWORD`, 15 characters or more; shorter counts as unset): nothing in the
  app links to `/command-center` for a student. The page asks for the password, compared in
  constant time; a match sets a 12-hour `wsp_owner` cookie (HttpOnly, SameSite=Strict, Secure when
  hosted, Path=/api) signed with a key made from the password, so changing the password signs
  everyone out. Five tries per address and 100 in all every 10 minutes, then 429. Sign out (the
  icon beside Refresh) clears the cookie. Hosted without the password, sign-in answers 503 and every
  read 403. The gateway never forwards cookies to its services, and `scripts/start-workspace.py`
  hides `WSP_OWNER_PASSWORD` and `DATABASE_URL` from them.
- **Hosted** the gateway uses Postgres where `DATABASE_URL` points; without it reports and usage get
  503 and the dialogs say they weren't sent, rather than keep data a restart erases (an instance
  without a disk loses its files at every deploy, restart and spin-down). The browser stops sending
  usage after the first 503.
- **To switch it on** (not done; the owner decides): create a Postgres database (never on Render)
  near the host, set the service's `DATABASE_URL` to it, set `WSP_OWNER_PASSWORD`, and deploy.
  Tables are created on first use. The owner then opens `/command-center` and signs in; the profile
  card links there from then on.
- **Reads and the owner's edits** need the sign-in (else 403): `GET /api/owner/summary?days=7|30|90&role=`,
  `GET /api/owner/visitor?id=<browser id>`, `GET /api/reports` (the latest 500, newest first),
  `POST /api/owner/student` (`{visitor, name, role}`).
- **Writes**: `POST /api/reports` (16 KB; 20 per browser and 300 in all every 10 minutes) and
  `POST /api/events` (32 KB, at most 50 events; 60 batches per browser and 6,000 in all every 10
  minutes, by browser ID because behind a proxy every student arrives from the proxy's address). A
  report retried with the same ID is kept once; so is an event. Malformed events are dropped, the
  rest of their batch kept. A refusal (404, 429, 503) rests the browser's sending for 10 minutes.
- **Size**: events grow about 150 bytes each; nothing deletes them yet. Check the database's disk use
  and add a retention rule before it matters.

### Provider spend caps (user action)

The gateway's limits reset on every restart (below), so each provider console's own cap is the real
backstop. For each, set a hard monthly limit and a usage alert. Whether each console offers a hard
cap, and where, is R:

- [ ] DeepSeek (all text AI): prepaid balance; keep it low and turn off auto top-up. R
- [ ] OpenAI (GPT-Live, spoken lines, dictation): project budget and usage limits. R
- [ ] Google Gemini (job search): Cloud billing budget and API quota. R
- [ ] Brave Search (Coach Web Search): plan request limit. R

### Host limits

| Limit                 | Value                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | Evidence                                                                                                                                                                                                                                                                                                                               |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Instance memory       | 512 MiB, the budget the image is built and checked for                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        | "Deployment" above (`check-small-instance.mjs`)                                                                                                                                                                                                                                                                                        |
| Node heaps            | Coach and Interview API: `--max-old-space-size=64 --max-semi-space-size=4`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | `scripts/start-workspace.py:119`, `scripts/start-workspace.py:121`                                                                                                                                                                                                                                                                     |
| Proxied requests      | `WSP_MAX_REQUESTS` 16 (POST bodies included, so at most 16 sit in memory, apart from the loopback-only 1 KiB internal admission); each further one waits 1 s on its own, then gets JSON 503 `ai_unavailable` with `Retry-After: 1`. Under saturation Resume fonts and API calls fail fast rather than queue                                                                                                                                                                                                                                                                   | `resume-builder/server.py:637-643`, `resume-builder/server.py:326-330`                                                                                                                                                                                                                                                                 |
| Accepted sockets      | 128 per gateway (class constant, no env var). At the cap a new connection closes the oldest of those whose request line and headers have not all arrived yet (normally one that has sent nothing), and that request never runs; more than 128 new connections arriving between a client's connect and its headers can still close that client; only when all 128 have a request being handled does the next get a raw HTTP/1.0 503 for any path. A request being handled, including a slow download, is never closed for room; a socket that sends nothing for 20 s is closed | `resume-builder/server.py:226`, `resume-builder/server.py:242-276`, `resume-builder/server.py:307-313`                                                                                                                                                                                                                                 |
| Listen backlog        | 128 (gateway and Resume engine)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | `resume-builder/server.py:225`; `runtime/resume/server.py:271`                                                                                                                                                                                                                                                                         |
| Paid AI at once       | gateway 4; Node API 8; Resume provider slots 8; voice transport 4                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             | `resume-builder/server.py:193`; `server/request.ts:82-85`; `runtime/resume/provider_guard.py:18`; `resume-builder/live_voice.py:108`                                                                                                                                                                                                   |
| Large uploads         | over 1 MiB: one at a time (others get 503); spooled to a temp file except `/api/import`, which is read into memory                                                                                                                                                                                                                                                                                                                                                                                                                                                            | `resume-builder/server.py:342-358`                                                                                                                                                                                                                                                                                                     |
| Gateway body caps     | 32 MiB default; `/api/voice/transcribe` 6 MiB; `/coach-api/*` 128 KiB (`.../generate` 8 KiB); Node API routes 1 MiB; `/api/job-watch` 4 KiB; internal 1 KiB                                                                                                                                                                                                                                                                                                                                                                                                                   | `resume-builder/server.py:31`, `resume-builder/server.py:132-145`                                                                                                                                                                                                                                                                      |
| Child body caps       | Node API 1 MiB; Coach 128 KiB; reports 8 KiB; DOCX 15 MiB; voice SDP 64 KiB                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   | `server/request.ts:87-88`; `runtime/coach/scripts/deepseek-coach.mjs:252`; `runtime/coach/scripts/serve-dist.mjs:39`; `runtime/resume/docs_service.py:24`; `resume-builder/live_voice.py:27`                                                                                                                                           |
| Gateway timeouts      | client socket 20 s; upstream proxy 600 s; child readiness 15 s; startup 90 s                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | `resume-builder/server.py:270`; `resume-builder/server.py:574`; `resume-builder/server.py:233`; `scripts/start-workspace.py:54`                                                                                                                                                                                                        |
| Child server timeouts | Interview API: request 30 s, headers 15 s. Coach: keep-alive 5 s, headers 10 s, request 15 s                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | `scripts/serve-api.mjs:10-11`; `runtime/coach/scripts/serve-dist.mjs:737-739`                                                                                                                                                                                                                                                          |
| Provider timeouts     | DeepSeek 75 s (drill, study, mock and next-step turns 28 s); OpenAI speech and dictation 45 s; Coach provider 120 s; Brave 15 s; reports upstream 12 s; voice start 20 s, delegate 60 s; Gemini 45 s                                                                                                                                                                                                                                                                                                                                                                          | `server/deepseek.ts:95`, `server/deepseek.ts:177`; `server/voice.ts:23`; `runtime/coach/scripts/deepseek-coach.mjs:2125`; `runtime/coach/scripts/coach-web-search.mjs:30`; `runtime/coach/scripts/serve-dist.mjs:41`; `resume-builder/live_voice.py:107`; `runtime/resume/voice_service.py:42`, `runtime/resume/job_web_search.py:180` |
| Document rendering    | one shared render slot; 5 s wait for it; 80 s per DOCX render (PDF or page image), 30 s per Resume Builder snapshot for the Coach                                                                                                                                                                                                                                                                                                                                                                                                                                             | `runtime/resume/resume_vision.py:13`, `runtime/resume/resume_vision.py:59`; `runtime/resume/docs_service.py:153`, `runtime/resume/docs_service.py:161`                                                                                                                                                                                 |

### Limiter caveats

- **Memory only.** The per-IP buckets, the day and the amount spent live on one in-process object
  (`resume-builder/server.py:190-192`); nothing is stored or shared. At most 4,096 IPs are
  tracked; idle entries are pruned when full (`resume-builder/server.py:176`,
  `resume-builder/server.py:205-208`). V
- **Every restart or deploy resets them**: the object is rebuilt when the gateway starts
  (`resume-builder/server.py:231`), so the budget returns to zero spent and every bucket refills.
  The Node `AI_MAX_INFLIGHT` count and the Resume provider slots are per process too. V
- **The day is UTC**, starting at midnight, not a rolling 24 hours
  (`resume-builder/server.py:192`, `resume-builder/server.py:215-217`). V
- **Per instance.** Each instance keeps its own counters, so more instances multiply the limits.
  One instance is assumed. R
- **Per visitor on Render.** On Render (`RENDER=true`) the client address is Cloudflare's
  `CF-Connecting-IP`; `X-Forwarded-For` is not trusted there because Render appends to what the
  visitor sent. Each address also gets `AI_IP_DAILY_UNITS` (300) of the daily budget,
  `WSP_MAX_REQUESTS_PER_CLIENT` (6) request slots, and per-address caps on usage events,
  reports and document renders. Without that header everyone shares the proxy's address and only
  the overall caps apply (`resume-builder/server.py`, `client_ip`/`client_key`). R
- **Per browser.** Students often share one address (a campus network, or a host's proxy), so
  where the workspace is hosted the app page gives each browser a random cookie, `wsp_visitor`,
  and AI calls (`AI_IP_CALLS_PER_10MIN`, `AI_IP_DAILY_UNITS`), document renders and job-board
  refreshes are counted by it: each browser has its own allowance. Anyone can make a cookie up, so
  an address also has a pool for all its browsers together: `WSP_BROWSERS_PER_ADDRESS` (3)
  browsers' worth, and never more than half of everyone's (the day's budget, the overall renders
  and refreshes). A workspace for one class behind one address sets it to the size of the class
  and raises `AI_DAILY_BUDGET` to match, since the class still ends at half of that; with the
  defaults one address can spend 500 of the day's 1,000 units (300 before browsers were counted).
  A browser is counted by itself while the tables have room (4,096 browsers at once, more than
  the default day's budget can admit); past that it shares its address's allowance.
  Every limit is checked before any is counted, so a browser that keeps asking after its own
  allowance ends costs nobody else a turn. Behind a proxy whose address everyone shares (no
  `WSP_TRUSTED_PROXY_CIDRS`) the pool is ten browsers' worth of AI calls for everyone and the
  day's budget is the only cap on units, so name the proxy's range on any host that has one, and
  let nothing reach the gateway's port except that proxy. A browser without the cookie (the Apple
  app) shares one allowance with the others at its address, as before. The cookie names nobody,
  ends with the browser session and is never stored or logged by the gateway. A second one,
  `wsp_known`, marks a browser that has signed in with the right workspace password: when wrong
  passwords lock its address, it carries on and only new sign-ins wait. Still shared by design:
  the day's AI budget, four AI calls at once, 16 requests at once, six request slots and three
  Resume coach runs per address, and the address caps on usage events and reports. Checked by
  `test_gateway_controls.py`. V
- **Classified by exact path.** Paid routes are matched on the decoded path, so `/api/` and
  `/coach-api/` paths with `;` parameters get 404 (`resume-builder/server.py:635-636`): the Resume
  engine ignores such parameters (`runtime/resume/server.py:469`) and they would otherwise skip
  admission. V

## Data, providers and compliance

| Provider and host                                                                 | Receives                                                                                                                                                                                                                              | Trigger                                                                                                                                                          | Where the data lives locally                                                                                                                                | Retention                                                                                                                                                                      |
| --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| DeepSeek `api.deepseek.com/chat/completions` (Interview API)                      | Question, model answer, the candidate's answer or transcript and conversation history (drills, study sessions, mock interviews, plan, next step); a fixed `user_id` of `wsp_local`, no per-person ID                                  | `server/deepseek.ts:10`, `server/deepseek.ts:49`                                                                                                                 | `localStorage['question-progress']` (`src/data/progress.ts:176`)                                                                                            | Gateway and Node logs hold route, status, time and token counts only (`resume-builder/server.py:417-419`, `server/request.ts:65-72`). DeepSeek's own retention: not in code, C |
| DeepSeek (Coach)                                                                  | Typed message (up to 4,000 characters), up to 40 history messages, question contexts, memory summaries, student context of up to 3,000 characters with name, target bank, goals, progress and weak questions; notes for note clean-up | `runtime/coach/scripts/deepseek-coach.mjs:50`, `runtime/coach/scripts/deepseek-coach.mjs:258-265`; `src/lib/coachContext.ts:19`, `src/lib/coachContext.ts:45-46` | IndexedDB `wspCoach.v1` (`src/data/coachChats.ts:8`)                                                                                                        | C                                                                                                                                                                              |
| DeepSeek (Resume) `{DEEPSEEK_BASE_URL}/responses`                                 | Resume text and page images with contact details masked                                                                                                                                                                               | `runtime/resume/ai_service.py:1120-1126`; `runtime/resume/ai_privacy.py:1-9`                                                                                     | Browser keys such as `ai-resume-builder:team-demo:v1` (`resume-builder/app/state.mjs:5`) and `wsp-recruiting-crm:v1` (`resume-builder/app/crm-state.mjs:1`) | Render temp directories are deleted after each job (`runtime/resume/render_process.py:48`); DeepSeek's retention C                                                             |
| OpenAI GPT-Live `api.openai.com/v1/live/sessions`, then WebRTC                    | The gateway sends the SDP offer and instructions. **Microphone audio goes from the browser straight to OpenAI**; OpenAI returns transcripts and speaks the app's replies                                                              | `resume-builder/live_voice.py:26`; `src/lib/liveVoice.ts:203`, `src/lib/liveVoice.ts:217`; CSP `connect-src` (`resume-builder/server.py:35`)                     | Transcripts become the screen's saved conversation                                                                                                          | API abuse logs up to 30 days; Realtime-specific retention unconfirmed, R                                                                                                       |
| OpenAI speech and transcription `api.openai.com/v1/audio/*` (through the gateway) | Lines to speak (up to 2,000 characters); recorded dictation (up to two minutes, sent only when it held speech)                                                                                                                        | `resume-builder/live_voice.py` `speak`, `transcribe`                                                                                                             | none; audio is not saved                                                                                                                                    | API abuse logs up to 30 days, R                                                                                                                                                |
| Google Gemini `generativelanguage.googleapis.com` (dictation, unreachable)        | none since dictation moved to OpenAI                                                                                                                                                                                                  | `runtime/resume/voice_service.py:15`, `runtime/resume/voice_service.py:37`                                                                                       | none; "audio is not saved" (`runtime/resume/voice_service.py:1`)                                                                                            | C                                                                                                                                                                              |
| Google Gemini with Google Search (job search)                                     | Firm names, careers URLs and the date; no user text found                                                                                                                                                                             | `runtime/resume/job_web_search.py:177`, `runtime/resume/job_web_search.py:207-208`                                                                               | Server file `runtime/resume/tmp/eb-bb-watch.json` (`runtime/resume/watch_jobs.py:17`)                                                                       | C                                                                                                                                                                              |
| Brave `api.search.brave.com`                                                      | The typed Coach message only, as the query (up to 2,000 characters), only when Web Search is on                                                                                                                                       | `runtime/coach/scripts/coach-web-search.mjs:3-18`, `runtime/coach/scripts/coach-web-search.mjs:25-29`                                                            | none                                                                                                                                                        | C                                                                                                                                                                              |
| Browser speech recognition (Chrome, Edge, Safari)                                 | Microphone audio, sent to the browser vendor's recognizer (Chrome: likely Google)                                                                                                                                                     | `src/lib/speech.ts:4-5`                                                                                                                                          | none                                                                                                                                                        | Vendor-side, R                                                                                                                                                                 |

The student model (`src/data/learner.ts`) goes to DeepSeek with every Interview API turn: bands,
counts, dates and recent activity, no name, scores or contact details. The Coach's chat request
carries a larger context built on it, with the student's name and bank.

Problem reports and usage stay with the gateway, with no outside service besides the owner's own
database: Report a problem, Send feedback and the Coach's own Flag keep the question number or page
path, reason, note (up to 1,000 characters), a random browser pseudonym and the user agent; usage
events keep that pseudonym, the page, a question number or study session id, seconds and a few
labels; the visitor row keeps the name the student gave, their role and device class. No IP address
is stored. See Owner data (`DATABASE_URL`).

Server logs: one JSON line per API request (id, route, status, ms, provider), never bodies,
queries or documents (`resume-builder/server.py:414-422`). Render's log retention: R.

### Compliance register (not legal advice)

For counsel. Facts are tagged V; rules and provider practices R; the decision C.

- **EU AI Act Art. 50(1)** (tell people at first interaction that they are dealing with AI;
  applies from 2 August 2026, R). Existing labels: the "AI Coach" nav item (`src/data/nav.ts:44`)
  and "AI Coach can make mistakes" on the Coach start screen
  (`src/components/coach/CoachStart.tsx:310`), plus an "AI transparency" section on the Coach
  bundle's unlinked "Policy & accessibility" screen (`coach/index.html`). No notice found in
  drills, mock interviews or study sessions, and the synthetic voices are not labelled. V / C
- **ePrivacy and localStorage**: browser storage is treated like cookies, R. The stored keys are
  the user's own progress and preferences; no analytics or tracking code was found. The fonts
  are served with the app (`src/assets/fonts/`), not from Google. The main app has no privacy notice; the Coach bundle has
  a "Policy & accessibility" screen, marked "counsel review required before publication", with a
  "Privacy and local data" section (`coach/index.html`). V / C
- **Chrome speech recognition may send audio to Google**: the app uses the browser recognizer and
  its code says audio goes to the vendor (`src/lib/speech.ts:4-5`). V for the use, R for Google's
  processing.
- **OpenAI log retention up to 30 days** for API abuse monitoring; Realtime retention unconfirmed.
  Microphone audio reaches OpenAI directly (see the table). R
- **DeepSeek receives answers, conversations, names and notes**: a cross-border transfer question.
  V / C
- **superdoc is AGPL-3.0** (`runtime/resume/package-lock.json:2849-2853`) and is shipped: its files
  under `resume-builder/app/assets/superdoc/` are served at `/resume-builder/assets/superdoc/`
  (`resume-builder/server.py:688-689`). `@superdoc/docx-engine` 0.15.0 is under a proprietary
  license (`runtime/resume/package-lock.json:673-677`,
  `resume-builder/app/assets/superdoc/engine/DOCX-ENGINE-LICENSE.md:1`). `public/NOTICE.txt:20`
  says the source-disclosure obligations need owner review. No source offer or license link in
  the UI. V / C
- **WCAG 2.2 AA** is the usual yardstick, R. The main app has no skip link and no accessibility
  statement; the Coach bundle's unlinked "Policy & accessibility" screen has an accessibility
  section marked "counsel review required before publication" (`coach/index.html`); the Resume
  Builder has skip links. V / C
- **Microphone permission**: `Permissions-Policy: microphone=(self)`
  (`resume-builder/server.py:509`); no explanation before the browser prompt. V
- **Note copy** (fixed 2026-10-25): the note editor now says notes are "sent to the AI Coach with
  your answer" instead of calling them private, and My questions no longer says "Private to you".
  The copy still does not name DeepSeek (`src/components/questions/QuestionDetail.tsx`). V / C
- **No affiliation or content-ownership statement** found. V / C

## Checks

- **`npm run check`** runs the whole CI gate locally (`scripts/check.sh`). CI runs the same script
  as three parallel jobs, one per stage (`bash scripts/check.sh web|backend|speed`): type check,
  lint, unit tests, the builds and bundle budget, the runtime manifest hashes, the API check, the
  question-data lock, whitespace, the gateway tests, the Coach patch checks, the Resume runtime's
  offline tests, `npm audit` (the root app's production dependencies and, as the image installs
  them, all of the Resume runtime's) and `pip-audit` on both Python requirements files (install it
  first: `python3 -m pip install pip-audit==2.10.1`). Run it before a push; for a change, run the
  focused check that covers it.
- Unit tests: `npm test` (Vitest). Gateway and launcher: `python3 -m unittest discover -s
resume-builder -p 'test_*.py'`. Interview API: `node scripts/check-api.mjs`. Small instance:
  `node runtime/coach/scripts/check-small-instance.mjs`.
- Browser checks (`scripts/check-*.mjs`, `resume-builder/check-*.mjs`, `coach/check-*.mjs`) use the
  Playwright in `.workspace-runtime/resume`, so start the workspace once first, and point them at
  it with `WSP_WORKSPACE_ORIGIN=http://127.0.0.1:<port from .workspace-port>`. They use isolated
  synthetic browser storage and reject non-local origins.
- Speed: `node scripts/measure-load.mjs http://127.0.0.1:<port>` times how the app opens (the
  log-in, Home on a first and a repeat visit, a link straight to Questions) and responds (taps,
  each key of a search, scrolling and the menu's animation in frames per second) on a slow 4G
  phone, and with `--profiles 4g,desktop,3g` on a desktop and a slow 3G phone too, as medians over
  cold-cache runs. To compare two builds, run it against each on the same idle machine, in
  alternation: single medians of five differ by up to a quarter between runs. `--check` holds the
  build to the loading budgets (see Loading budgets above). The gateway sends text files
  coded itself, as Brotli where the build made the copies and as gzip otherwise (`built_copy`,
  `gzip_copy` in `resume-builder/server.py`; see "Compression" under Module loading), so the
  numbers hold without a compressing proxy in front. `npm run build` fails if the files the log-in, the app's frame or
  Home need grow more than 5% (`scripts/check-bundle.mjs`).
- Module speed: `node scripts/bench-modules.mjs` times how the Coach, Resume Builder and Networking
  open (see "Module loading"; all rows, 5 runs, about 35 minutes). `--check` measures only the
  budgeted rows, once, and fails over budget; the gate runs it (`scripts/check-speed.mjs`).
- How the app's files load: the page's one script is `src/boot.ts`, a few kB that waits for
  nothing. A visit that opens on the log-in gets the log-in's file (`src/main.tsx`) and React
  first, and the app's frame and the landing page behind them. A visit that goes straight in (a
  reload, a deep link) has boot ask for the frame and the landing page at once, alongside the
  log-in's file and React, and shows its first screen in one step (`src/lib/lazyPage.tsx`).
  The build fails if boot grows past 8,000 bytes gzip, which it would if it imported React.
- Module checks are listed in `coach/README.md` and `resume-builder/README.md`.

## Open decisions

- Product: the open decisions in `PRODUCT.md` "Capabilities and Constraints".
- The one-version merge's remaining waves: `docs/unified-version-plan.md`.
- Keep or remove Gemini and ElevenLabs: [ADR-0001](adr/0001-gemini-and-elevenlabs.md) (proposed).
- **Pending approvals.** Each gap changes what a learner sees, so none is built; each needs an
  explicit yes:

| Item | Missing disclosure or state                                                                                 |
| ---- | ----------------------------------------------------------------------------------------------------------- |
| U1   | Privacy, Terms, AI use, Affiliation, Licenses and Contact links; link to the Coach's existing policy screen |
| U2   | First-interaction AI notice in drills, mock interviews and study sessions                                   |
| U3   | Microphone explanation before the prompt, naming Google, OpenAI and Gemini                                  |
| U4   | Notice in Report a problem; correct the "Private to you" note copy                                          |
| U5   | Erase all local data, storage-full notice and history caps (only the progress reset exists)                 |
| U6   | Crash, offline, not-found and `<noscript>` states                                                           |
| U7   | Skip link and accessibility statement                                                                       |
| U8   | `VITE_HIDE_DEMO=true` in the image build, so the demo menu is hidden                                        |
| U9   | Correct the hosted Coach's message that points to the local launcher                                        |
| U10  | Version in the UI (`/version` exists) and an HTML 404 page                                                  |
| U11  | Link-preview tags, theme color and a favicon set                                                            |
