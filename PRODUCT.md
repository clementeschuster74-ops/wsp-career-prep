# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

The native iPhone, iPad and Mac app has its own record, `Apple/PRODUCT.md` (platform `ios`).

## Users

Wall Street Prep Select participants preparing for finance interviews. The primary user is an
investment banking candidate (Investment Banking is the default role). Private Equity, Sales &
Trading, Corporate FP&A and the other finance roles are important secondary audiences and must be
recognized, not treated as afterthoughts.

The app currently supports six roles (`ROLES` in `src/data/curriculum.ts`): Investment Banking,
Private Equity, Restructuring, Hedge Fund / Equity Research, Corporate FP&A, Sales & Trading.
Wealth Management is named by the owner as an important role but is not in the app yet (open
decision; do not add it without new content).

Their job: learn what to study for their role, practice saying answers out loud the way an
interview demands, and see whether they are improving. They use it on laptops and phones.

## Product Purpose

An investment banking (and wider finance) interview prep workspace for Wall Street Prep Select. Most candidates
prepare by reading answers; interviews test whether you can say one clearly, under pressure, to
someone who pushes back. The product is built around speaking answers to an AI interviewer and
getting honest feedback, with reading and studying in support, plus the recruiting tools around
the interview (resume, networking).

Success: a candidate knows what to study for their role, practices effectively, and can see their
improvement.

## Positioning

It runs on Wall Street Prep's own curriculum: 1,852 canonical questions with ideal answers written
as speech, a per-role rating of how often each question is asked (always, often, rarely, never),
concept maps drawn from the Wall Street Prep Red Book, and every scored key point tagged with the
concept it tests. That concept tagging lets the app tell "you blanked on this question" from "you don't
understand this idea" and send a missed idea in a drill straight to the study session that teaches
it.

## Operating Context

Six-item sidebar (`src/data/nav.ts`), with New conversation, Search, Pinned and History below it
(History lists drill sets, study sessions, mock interviews and chats):

- **Home** (the landing page, at `/home`; the old `/progress`, `/report-card` and `/focus-areas`
  links land there): a dashboard that fits one screen. Across the top: the practice streak (the last
  seven days and the best run), this week (the weekly goal, the interview date and the AI study plan
  line), the student's level (Intern to Managing Director) and achievements. Then Up next (the AI's
  pick among the unfinished items of the path stage the student is on), four numbers (questions
  drilled and nailed, study sessions completed, mock interviews passed) and Your path as a strip of
  five stages. Below: Jump back in, Weak spots, mock interview history, the score trend and each
  topic. **Your path** (`/home/path`) opens the five stages (Your Story, Core Technicals, Depth,
  Behavioral Stories, Mock Interviews) with their checklists, and **Achievements**
  (`/home/achievements`) lists every badge.
- **Questions**: opens on **Drills**: each category with its Core (always asked) and Depth (often
  asked) sets, Redo Shaky, and its study topics (Drill These Questions, Extra Practice). A drill is
  sealed: it steps through its set in a fixed order, says where it came from, and ends with a short
  summary. All questions browses by topic with multi-select filters and Weak / Starred / Mastered;
  questions never asked for the role stay hidden until "Show Them". Brain Teasers (daily games) is
  a tab here too.
- **AI Coach**: one AI workspace with a Chat | Study switch: Chat (open coaching) and Study, whose
  picker starts a Study session (tutored concept sessions) or a Mock interview (realistic, no
  coaching until the end; standard interviews plus a Coffee chat and a Resume story).
- **Resume Builder**, **Networking**: embedded modules for the rest of recruiting.
- **Books**: an empty library in this release.

Also: practice tools such as Paper LBO. One role setting applies everywhere. Every view has a URL
so reload, Back and shared links work. Voice first, typing always available.

## Capabilities and Constraints

- Stage: a prototype. The parts are still being defined; current focus is refining the UI and
  making sure every part works as intended. Not a launch with accounts.
- Progress, conversations and interviews live in the browser (`localStorage`; Coach chats in
  IndexedDB); no sign-in yet. Accounts, a database and access control are future work.
- One student model: every AI turn (study tutor, drill coach, mock interviewer, next step, week plan,
  and the Coach's context) carries the same compact picture of the student, built in the browser
  from saved progress at send time. It is bands and counts, never scores, and it only tailors
  replies; it never changes scoring. This is the first step toward one AI that knows each student,
  tailors which questions come up and recommends courses; that later work needs a place to keep it
  (an open decision) and is not built.
- AI (DeepSeek for all text AI: scoring, tutoring, mocks, the study plan, the Coach and Resume AI;
  OpenAI for all voice: GPT-Live conversations, every spoken line and all dictation; Gemini for job
  search; Brave for Coach web search) uses keys held on the server only; live-voice audio streams
  from the browser straight to OpenAI. ElevenLabs and Gemini dictation were removed
  (`docs/adr/0001-gemini-and-elevenlabs.md`). Without keys the app falls
  back to rule-based scoring and scripted interviewer lines; the study tutor says it can't be
  reached rather than giving a stock reply.
- Locked content: question prompts, answers, IDs, classifications, difficulty, order and
  relationships never change.
- Locked meanings: Mastered, Starred and Weak are the student's own tags, never derived from or
  changing the score (drills set it; Home reports it); Flag is for reporting a problem.
- Results show as bands, never numbers: Shaky, Almost There, Nailed It (Not Drilled before a first
  try). Underneath, a score is 0 to 10 and a taught answer is capped at 4. The one number left is a
  mock interview's average, on its results. A weak spot is a concept that fell short in 2+
  questions, needed teaching, or was left shaky in a study session.
- Distributed as a standalone HTML file and as a combined workspace hosted on Render.
- Open decisions: Wealth Management role; behavioral answers as advice vs first-person samples;
  the score trend; resume-based mock questions; past drill attempts per question; where the student
  model lives once it outgrows the browser.

## Brand Commitments

An official Wall Street Prep product. The Wall Street Prep name and logo, the Wall Street Prep Red
Book / Blue Book as the source curriculum, and finance career titles (Intern to Managing Director)
as a tongue-in-cheek milestone ladder are binding. Visible text always says "Wall Street Prep",
never "WSP". Voice is direct, rigorous, calm, practical and finance-focused: an official Wall
Street Prep learning product, not a startup template or AI demo. Red Book / Blue Book PDFs are licensed and never leave
the machine.

## Evidence on Hand

- 1,852 canonical questions: `src/data/questions/` and `src/data/variants/` (252 near-duplicates
  merged into others in 2026-10; `src/data/merged.json` moves their saved work).
- Per-role ratings, concept maps, study sessions: `src/data/askTiers/`, `concepts/`, `chapters/`,
  `curriculum.ts`.
- Demo progress for reviewers (a made-up student): `src/data/demo.ts`.
- No real users, testimonials, outcome data or pass rates exist. Never claim interview readiness
  or invent metrics.

## Product Principles

1. **Say it, don't just read it.** Speaking an answer is the core practice; reading supports it.
2. **Practice, not prediction.** Measure practice honestly; never promise interview readiness.
3. **Tailored to your role and to you.** The role shapes what matters, what's suggested and how
   progress is weighed; the student model tailors each AI reply to what the student has done.
4. **Honest, specific feedback.** One pointer at a time, no invented flaws, no giving the answer
   away.
5. **Always a next step.** Every screen ends with something useful to do.
6. **Focused on teaching the questions.** A feature earns its place only if it helps candidates
   learn and say the answers better, and it lives in an existing surface rather than a new page
   or mode. Most feature ideas (from competitors or elsewhere) are declined.

## Accessibility & Inclusion

Every UI change must work in light and dark themes, from 320px phones to large desktops, at 200%
zoom, with full keyboard access, visible focus, 44px touch targets and reduced motion.
