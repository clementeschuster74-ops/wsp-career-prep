# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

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

An investment banking (and wider finance) interview prep workspace for WSP Select. Most candidates
prepare by reading answers; interviews test whether you can say one clearly, under pressure, to
someone who pushes back. The product is built around speaking answers to an AI interviewer and
getting honest feedback, with reading and studying in support, plus the recruiting tools around
the interview (resume, networking).

Success: a candidate knows what to study for their role, practices effectively, and can see their
improvement.

## Positioning

It runs on Wall Street Prep's own curriculum: 1,852 canonical questions with ideal answers written
as speech, a per-role rating of how often each question is asked (always, usually, sometimes,
never), concept maps drawn from the WSP Red Book, and every scored key point tagged with the concept
it tests. That concept tagging lets the app tell "you blanked on this question" from "you don't
understand this idea" and send a missed idea in a drill straight to the study session that teaches
it.

## Operating Context

Six-item sidebar (`src/data/nav.ts`), with New conversation, Search, Pinned and History below it:

- **Progress** (the landing page, at `/progress`), in three groups: today (practice: a year-long
  grid with 7-day / 30-day / all-time figures, and a Topics view; one next step; this week against
  the student's weekly goal and their interview date, both set by them, saved in the browser, and a
  study plan built from a placement test), where they stand (their level for the role, a weekly
  score trend, mock interview results), and what to work on (weak spots, each topic's next step).
- **Questions**: browse questions by topic in "Your list" (the role's always- and often-asked
  questions; Comprehensive depth adds rarely-asked), "All questions", My questions and Sets;
  filters, Weak / Starred / Mastered, drill any question.
- **AI Coach**: one AI workspace with a Chat | Study switch: Chat (open coaching) and Study, whose
  picker starts a Study session (tutored concept sessions) or a Mock interview (realistic, no
  coaching until the end).
- **Resume Builder**, **Networking**: embedded modules for the rest of recruiting.
- **Books**: an empty library in this release.

Also: practice tools such as Paper LBO. One role and depth (Focused or Comprehensive) setting
applies everywhere. Every view has a URL so reload, Back and shared links work. Voice first, typing
always available.

## Capabilities and Constraints

- Stage: a prototype. The parts are still being defined; current focus is refining the UI and
  making sure every part works as intended. Not a launch with accounts.
- Progress, conversations and interviews live in the browser (`localStorage`; Coach chats in
  IndexedDB); no sign-in yet. Accounts, a database and access control are future work.
- AI (DeepSeek for all text AI: scoring, tutoring, mocks, the study plan, the Coach and Resume AI;
  OpenAI GPT-Live for live voice; ElevenLabs for spoken replies in drills and mock setup; Gemini for
  Resume dictation and job search; Brave for Coach web search) uses keys held on the server only;
  live-voice audio streams from the browser straight to OpenAI. Whether to keep ElevenLabs and
  Gemini is an open decision (`docs/adr/0001-gemini-and-elevenlabs.md`). Without keys the app falls
  back to rule-based scoring and scripted replies.
- Locked content: question prompts, answers, IDs, classifications, difficulty, order and
  relationships never change.
- Locked meanings: Mastered, Starred and Weak are the student's own tags, never derived from or
  changing the score (drills set it; Progress reports it); Flag is for reporting a problem.
- Scores are out of 10. Taught answers are capped at 4/10. A weak spot is a concept that fell short
  in 2+ questions, needed teaching, or was left shaky in a study session.
- Distributed as a standalone HTML file and as a combined workspace hosted on Render.
- Open decisions: Wealth Management role; behavioral answers as advice vs first-person samples;
  Progress trend; resume-based mock questions; past drill attempts per question.

## Brand Commitments

An official Wall Street Prep product. The Wall Street Prep name and logo, the WSP Red Book / Blue
Book as the source curriculum, and WSP career titles as a tongue-in-cheek milestone ladder are
binding. Voice is direct, rigorous, calm, practical and finance-focused: an official WSP learning
product, not a startup template or AI demo. Red Book / Blue Book PDFs are licensed and never leave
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
3. **Tailored to your role.** The role shapes what matters, what's suggested and how progress is
   weighed.
4. **Honest, specific feedback.** One pointer at a time, no invented flaws, no giving the answer
   away.
5. **Always a next step.** Every screen ends with something useful to do.
6. **Focused on teaching the questions.** A feature earns its place only if it helps candidates
   learn and say the answers better, and it lives in an existing surface rather than a new page
   or mode. Most feature ideas (from competitors or elsewhere) are declined.

## Accessibility & Inclusion

Every UI change must work in light and dark themes, from 320px phones to large desktops, at 200%
zoom, with full keyboard access, visible focus, 44px touch targets and reduced motion.
