# WSP Interview Prep: Product Overview

A guide to the prototype for engineers and product people. Read it alongside the live app: it walks
through every part of the product, what it does, and why it's built the way it is. It's a product
document, not an engineering spec; where it touches how something works, it's to explain behavior
you'll see.

- **Live prototype:** https://wsp-interview-app.vercel.app
- **Code:** https://github.com/smccarthy-wsp/wsp-interview-app (`main`)
- **Status:** a working prototype. Everything described here runs, but some things are deliberately
  simplified for now (see [What's simplified in the prototype](#whats-simplified-in-the-prototype)).

---

## Contents

1. [What this is](#what-this-is)
2. [The ideas the whole product rests on](#the-ideas-the-whole-product-rests-on)
3. [A tour of the app](#a-tour-of-the-app)
4. [Question Bank](#question-bank)
5. [Drills](#drills)
6. [Study Sessions](#study-sessions)
7. [Mock Interviews](#mock-interviews)
8. [Report Card](#report-card)
9. [Things that work across the app](#things-that-work-across-the-app)
10. [The content](#the-content)
11. [How the AI is used](#how-the-ai-is-used)
12. [Key decisions and why](#key-decisions-and-why)
13. [What's simplified in the prototype](#whats-simplified-in-the-prototype)
14. [Open questions and next steps](#open-questions-and-next-steps)
15. [Glossary](#glossary)

---

## What this is

A practice tool for people preparing for finance interviews: investment banking, private equity,
restructuring, equity research and hedge funds, corporate FP&A, and sales and trading. It covers
the technical questions interviewers ask (accounting, valuation, M&A, LBOs, modeling, markets), plus
brainteasers, industry judgment and behavioral questions.

The core problem it solves: most candidates prepare by **reading** answers. Interviews test whether
you can **say** an answer, clearly, under pressure, to a person who pushes back. So the product is
built around speaking answers out loud to an AI interviewer and getting honest feedback, with
reading and studying in support.

It has four parts, each a different way to practice:

| Part                | What you do                                                      | Coaching?               |
| ------------------- | ---------------------------------------------------------------- | ----------------------- |
| **Question Bank**   | Browse 2,020 questions with ideal answers; drill any one of them | Yes, per question       |
| **Study Sessions**  | Learn the ideas behind the questions with an AI tutor            | Yes, it teaches         |
| **Mock Interviews** | Sit a realistic interview, many questions in a row               | No, feedback at the end |
| **Report Card**     | See how you're doing for your role and what to do next           | (Summary)               |

The way they fit together: **drill** a question to see how you'd answer it; if you're missing an
idea, **study** it with the tutor; **test** yourself under interview conditions in a **mock
interview**; and the **report card** tells you where you stand and points you to the next thing.

---

## The ideas the whole product rests on

These come up again and again below; most design decisions trace back to one of them.

**1. Say it, don't just read it.** Every practice mode works by voice (or typing, if you prefer).
Answers are spoken like in a real interview, and the AI judges them the way an interviewer would.

**2. One complete answer is what counts.** A drill scores one answer said in one go, not pieces
assembled over a back-and-forth. In an interview you get one shot at the full answer.

**3. Concepts are the shared unit.** Every scored part of an answer (a _key point_) is tagged with
the _concept_ it tests: for example, "Depreciation's tax shield". That's what lets the app tell the
difference between "you blanked on this question" and "you don't understand this idea", and link a
missed idea in a drill to the study session that teaches it. Every topic is tagged.

**4. Practice, not prediction.** The app measures how well you handle practice questions. It never
claims you're "ready" for an interview, because AI practice can't promise that. The Report Card's
language is about practice, not outcomes. The milestones use WSP career titles as a tongue-in-cheek
ladder; they don't imply actual seniority.

**5. Tailored to your role.** You choose the role you're preparing for. It changes which topics
matter most, what gets suggested, how questions are ordered, and how your progress is weighed.

**6. Honest, specific feedback.** The coach gives one pointer at a time without giving the answer
away, doesn't invent flaws in a good answer, and doesn't call a taught answer interview-ready.

**7. Always a next step.** Every screen ends with something to do: drill again, study the missing
idea, take a mock interview, practice what you haven't tried.

---

## A tour of the app

**The sidebar** (always there):

- The six pages: **Progress**, **Question Bank**, **AI Coach**, **Resume Builder**, **Networking**,
  **Books**.
- **New conversation**: the AI Coach start screen on its last tab (Chat or Sessions), fresh and
  ready to type.
- **Search history** (also **⌘K / Ctrl+K**): search study sessions, mock interviews and chats.
- **Study sessions**, **Mock interviews** and **Chats** (the embedded Coach's own chats, read from
  its storage), as collapsible lists with counts, newest activity first. They update as you work,
  each row shows in progress or done, and the open one is marked. Opening a chat goes to Chat;
  selecting that exact chat waits on a Coach bundle update.
- A light/dark theme switch and the reviewers' **demo progress** menu (the flask icon; see
  [What's simplified](#whats-simplified-in-the-prototype)).

**Each section remembers where you were.** Leave the Question Bank on a question, go to Study
Sessions, come back: you're on that question again, with your filters. Clicking the section you're
already in takes you to its top level.

**Everything has an address.** Topics, filters, sort, search, page, questions, sessions and
conversations are all in the URL, so reloading, the browser's Back button and shared links all land
in the same place. (Page size is a per-browser preference instead.)

**"Preparing for" (your role)** sits at the top right of the Question Bank, Study Sessions, Mock
Interviews and the Report Card. It's one setting for the whole app: change it anywhere and it
changes everywhere.

---

## Question Bank

The full library of interview questions. It opens on **your list**, the questions that matter most
for your role, with every question one tab away under **All questions**.

### What's in it

- **2,020 questions** across **10 topics**: Accounting; EV / Equity Value / Capital Structure;
  Valuation; M&A; LBO / Sponsors; Financial Modeling / Excel Logic; Corporate Finance / Markets;
  Brainteasers; Industry / Deal Judgment; Behavioral / Practical Judgment.
- Each question has a **permanent number** (ACC-12, VAL-3) that never changes under any filter, so
  people can refer to questions unambiguously.
- Each has an **ideal answer**, written the way a strong candidate would say it out loud (not as
  notes), and **key points to remember**: the must-say parts the drill scores.
- A **difficulty** (Easy, Medium, Hard), and for each role a **tier**, shown to students as how
  often it comes up in interviews for the role: **Always asked** (must-know: you'll almost certainly
  be asked it), **Frequently asked** (essential: likely for your role), or neither. The tiers are in
  `src/data/tiers/` (design: [DATA_ARCHITECTURE.md](DATA_ARCHITECTURE.md); open review items:
  [TIER_REVIEW.md](TIER_REVIEW.md)).
- **Variants:** many Accounting questions are asked in several wordings (189 so far; other topics
  don't have variants yet) ("Why is depreciation added back?" /
  "Walk me through why D&A is a non-cash add-back"). These are listed under "N wordings", and
  drills rotate through them. Real duplicates were merged; variants exist only where real.
- Some key points start with **"Watch out:"**, a common trap (e.g. saying depreciation _creates_
  cash). These aren't scored, but the coach watches for them.

### Your list (the default)

- The **Always asked** and **Frequently asked** questions for your role: about 45 always asked and 150
  in all, out of 2,020.
- **One list**, no topic headers or groups. Each row says how often it's asked (**Always asked** /
  **Frequently asked**) to the left of its difficulty. Sorted by question number by default (topics in
  role order, then number); see Sort below.
- **Topic pills** with how many questions each has on your list. It opens on the role's first topic
  (Accounting for Investment Banking); **All topics** is last.
- **Search** (the first box in the toolbar) searches your list across every topic. With no match on your
  list it offers **Search all questions**.
- A question opened from here steps through your list, as filtered and sorted, with Previous and
  Next.

### All questions

- **Topic tabs**, ordered by how much each topic matters for your role, each with its number of
  questions. One topic at a time.
- **Search** (the first box in the toolbar) looks across every topic (people often search because they
  don't know where something lives), current topic first, then the rest in role order.

### Study states, filters, sort and paging (both tabs)

- Beside the search, **your tags**: **Mastered**, **Weak** and **Starred** show the questions you
  marked that way, and add up when more than one is on. Each says what it shows on hover and
  keyboard focus. Mastered and Weak are your own call, set from each row; they never change a
  question's score, which only drills set and Progress reports.
- One **Filters** button opens a menu; each facet opens its options to the side and shows what it's
  set to under its name:
  - **Frequency** (Your list only): Always asked, Frequently asked.
  - **Difficulty**: Easy, Medium, Hard.
  - **Score** by your latest drill: Not drilled, <5, 5–7, 8–10 (<5 is how you find the questions you
    did badly on).
  - **Sort**: # low to high (the default), # high to low, Frequency (most or least asked first),
    Difficulty (hardest or easiest first), Score (high to low or low to high). Ties go by number;
    questions without a score go last.
  - **Clear all** (filters and sort; not the search).
- One option per facet at a time: pick another to switch, or the one that's on to turn it off.
  Facets combine (e.g. Always asked + Hard + Not drilled).
- What's on shows beside the button as **removable chips** (a non-default sort too), with a Clear all
  link once there's more than one. The search isn't a chip: the box shows it.
- Clicking a row shows its ideal answer inline, without leaving the list; its arrow opens the
  question. Each row shows its last score, read-only, and the crown, triangle and star tag it
  Mastered, Weak (one or the other) or Starred.
- **Pages** of 50 on both tabs ("1–50 of 148"), with a choice of 50, 100, 150, 250 or 500 per page,
  remembered per browser.
- The question page's **Filters** panel has the same filters as segmented buttons, plus your tags
  and Starred (no Sort).

### The question page

- A study card: the breadcrumb (topic / section / number) and difficulty, then the question, large
  and centered.
- **Reveal answer** (or **Space**) shows the ideal answer, the other ways it's asked ("Also asked
  as") and the key points. The answer starts hidden on every question so you test yourself first.
- **Mastered**, **Weak** and **Star** beside it, and a **…** menu with **Report a problem** (sent
  to the Coach's question-reports service; the page says whether it went).
- **Back / Next** under the question with where you are ("3 of 226"), plus the arrow keys and a
  Shortcuts list; on phones they're a bar at the bottom of the screen.
- **Filters** and **Contents** at the top: Contents lists every question in the list you're
  stepping through (searchable, with a Starred view and topic switch).
- **Ask Coach about this question** beside the card opens the drill (typed or out loud) in a panel
  beside it on a laptop, full screen on tablets and phones.

**Why:** the page is built for self-testing, which is how people actually prepare: read the
question, try it (out loud), then check. The drill lives right on this page so practicing is one
click away.

---

## Drills

A drill is a one-question practice with an AI interviewer, right on the question page.

### How it works

1. **The interviewer asks the question**, in one of its wordings, chosen at random (never the same
   one twice in a row).
2. **You answer**, by voice or chat.
3. **What happens next depends on the answer:**
   - **A strong, complete answer** is scored right away.
   - **A partial or wrong answer** gets **one** short coaching pointer toward the most important gap
     (without stating the answer), and you give the whole answer again from the top. The retry is
     scored.
   - **A fragment** (you only added the missing piece, or answered the pointer like a follow-up
     question) isn't scored: the interviewer asks once more for the whole answer, start to finish.
   - **A non-answer** ("I don't know") is re-asked in a different wording. Still stuck? The
     interviewer teaches it briefly and you say it back; that counts, but capped at 4/10 since you
     were helped.
4. **The result**, written like a chat reply:
   - **Score out of 10**, plus your first try's score if there was a retry.
   - The interviewer's **debrief**: what you nailed and at most one thing to tighten (never an
     invented flaw on a good answer).
   - **What you missed**, as plain sentences.
   - **A stronger version**: the ideal answer (left out on a 10/10).
   - **What do you want to do next?** Try again (in another wording), Study the concepts, or Next
     question.
5. You can keep **asking about the answer** afterward in the same chat.

### Scoring

- Each key point is judged **covered** (full credit), **partly covered** (half) or **missed**. The
  score is the share of points earned, scaled to 10.
- Judged on meaning, not wording, and speech-to-text errors ("EBIT DA") aren't held against you.
- The score feeds everything else: the Score filter, the Report Card, mock interview suggestions,
  and Study Sessions' For you.

### Voice and chat

- **Voice:** the interviewer speaks (a natural ElevenLabs voice), listens, and you go back and forth
  hands-free; an orb shows who's talking. The message box stays below it, with Mute microphone and
  End voice in place of send, and anything typed there (Enter) goes to the interviewer too.
- **Chat:** type, or tap the mic to dictate into the box.
- "Drill this question" starts the way you answered last (voice or chat). Show answer and End drill
  are always there (Show answer goes away once the drill becomes a study session).
- The drill takes over the space under the question, down to the footer, the same height in either
  mode.

### Study the concepts, in place

**Study the concepts** switches the drill into a study session right there (going off-topic twice
offers a **Continue as study session** button instead of switching on its own),, on the concepts behind the question. The conversation so far stays above. See
[Study Sessions](#study-sessions).

**Why the drill is built this way:** it mirrors a good mentor before a real interview. One pointer,
not a lecture, keeps you thinking. Requiring one complete answer matches the real thing. Teaching
when stuck (and capping that score) keeps it encouraging without pretending you knew it.

---

## Study Sessions

Learning the ideas behind the questions, with an AI tutor, one concept at a time.

### The library

- **107 study sessions** in **26 sections** across the 10 topics.
- **Two tabs**, like the Question Bank's:
  - **For you** (the default): up to six sessions to concentrate on, across topics: sessions that
    teach your weak spots, one you've started, and unstarted sessions that teach the most of your
    list. The cards are the library's: nothing on them says why each was picked.
  - **All sessions**: the library a topic at a time, with smaller topic tabs (each with its number
    of sessions), and a **Filters**
    menu (the same component as the Question Bank's) with **Status**: In progress, Not started,
    Done. What's on shows as a removable chip.
- **Search:** a box like the Question Bank's, on both tabs (beside Filters on All sessions). It
  searches every
  session (current topic first), so typing on For you moves to All sessions; Status still applies.
- Each card shows its status as an icon (half circle in progress, check when complete). There's no
  progress bar or concept count: the tutor tracks concepts and says what a session covers.

### Inside a session

- **The concept list:** each session teaches 5–12 core concepts in order (most have 10–12; all 107
  sessions have one). The tutor tracks where you are (understood, shaky, the one you're on,
  and the rest), but the list isn't shown: if you want to know what's left, ask.
- **How it opens:** the tutor says what the session covers and what your drills show about its
  concepts (nothing drilled yet, which ones need work, or all solid, plus anything from an earlier
  session or the drill you came from), then asks where you'd like to start. It doesn't start
  teaching until you answer.
- **How it teaches:** Socratically: one question at a time, building on what you say, short
  explanations when you're stuck.
- **The quick check:** when you seem to have a concept, the tutor asks one check question. Answer it
  correctly _with the reasoning, in your own words_ and it's **understood**; need it explained (or
  give a bare "December") and it's **shaky**.
- **Conversations are saved**, like a normal AI chat. Opening a session resumes your latest
  unfinished conversation (from the past week). **New conversation** (in "In this session", once
  you've said something) begins a fresh one; earlier ones stay saved and are found through Search history.
  Starting from a drill or the Report Card always starts a new conversation.
- **Your own notes:** the composer's **+** adds text files (.txt, .md, .csv, .json; up to 3, 12 KB
  each, as in Chat) to your next message, for the tutor to discuss. Only their names are saved in
  the conversation. On the AI Coach's Study, a message sent with files opens the best-matching
  session as a new conversation that starts with it.
- **Inline from a drill:** the same tutor, saved the same way, but it carries on from the drill:
  "OK, this question is covered in our … study session. You can always find it under Study
  Sessions, but we'll start it right here."

**Why:** reading a model answer doesn't teach you _why_. A tutor that checks understanding concept
by concept turns a session into measurable progress, and the concept marks connect directly to the
Report Card and the drills.

---

## Mock Interviews

A realistic interview: many questions in a row, no coaching until the end.

### Setting one up

The Mock Interviews page is a **Start a Mock Interview** button, **Recommended for You** cards and
the **Suggested Mock Interviews** cards.
Either opens a full-screen chat with the interview coordinator (original build spec:
[MOCK_INTERVIEW_AGENT.md](MOCK_INTERVIEW_AGENT.md)).

- **Start a Mock Interview** is a custom interview. It opens with "Let's set up a mock interview",
  and the coordinator asks one thing at a time, in a card above the message box with numbered
  options. The role comes from the app's setting, so it starts with what to practice (Full
  Interview, Technical-Heavy, Behavioral-Heavy, or Focus on Specific Topics), then difficulty. Every card also has **Something else** (answer in your own words), and all but the
  confirm and adjust cards have **Skip** (take the recommended default). Then it confirms the whole setup in one sentence: **Start
  interview** or **Adjust setup**.
- **In your own words, any time:** type or say what you want ("A tough 20-minute PE round on LBOs")
  and the AI applies it to the setup, skipping whatever it already answers. It says so in one line
  when something can't be done (e.g. firm-specific questions).
- **The role picked here is for that interview only**; it doesn't change the app's role setting.
- **Suggested interviews** are the same setup, filled in. Clicking one says its prompt and goes
  straight to the confirmation, so you can still adjust it or ask for something else. The role is
  the career you're preparing for; a card is the kind of interview within it, so cards never repeat
  the role and the whole catalog changes when you switch roles (`src/data/mockCatalog.ts`):
  - **Recommended for You**, from your record: **Strengthen Your Weak Areas** (questions you scored
    under 6, plus your weak spots), a **Tune-Up** on your one or two weakest topics, **Your Starred
    Questions** (all of them, up to 40), and, before there's anything to work on, **Always-Asked
    Questions You Haven't Tried** (from your list). The weak-areas and not-tried ones pick 8.
  - **Suggested Mock Interviews**, 5 or 6 per role. Investment Banking: First Round, Technical
    Screen, Superday, Behavioral & Fit, Technical Deep Dive, with Accounting & Statements, Valuation,
    M&A, LBO Fundamentals, Brainteasers & Mental Math and Practical Judgment under More interviews.
    Private Equity: First Round, LBO Technical, Investment Judgment, Deal Walkthrough, Behavioral &
    Fit, Advanced Interview. Restructuring, HF/ER, FP&A and S&T each have their own.
  - Each card draws its questions from your list (the always-asked and frequently-asked questions
    for your role; see [DATA_ARCHITECTURE.md](DATA_ARCHITECTURE.md)) in the Question Bank's topics,
    always-asked ones most often, so an interview tests what the Question Bank and Report Card point to. The bank
    stays organized by knowledge area while mock interviews are organized by real recruiting
    experiences.
- **Starting** keeps the setup conversation on screen and the interviewer takes over below it.
- **A setup has five settings** (role, plus):
  - **Questions:** Full interview (behavioral and technical), Technical, or Behavioral & fit,
    optionally narrowed to topics.
  - **Length:** Quick round (about 8), Standard (about 15), Superday (4 rounds of 12), or all of a
    list.
  - **Difficulty:** Standard (a typical first round), Advanced (tougher, with follow-ups), or
    Adaptive (adjusts to how you're doing; the default).
  - **Questions from:** your list, or one of your own lists (what needs work, starred, not tried); a
    short one tops up from your list, then the rest of the bank.

### During the interview

- Just the interviewer and you: **no scores, hints or answers on screen**, and no coaching. The
  interviewer acknowledges each answer and moves on.
- **Follow-ups:** at Advanced (or once Adaptive has stepped up), the interviewer may ask one real
  follow-up ("What would make a lender comfortable at 6x rather than 4x?"). Your follow-up answer
  counts toward the question's score.
- **Adaptive:** a strong answer (8+) steps the next question harder, a weak one (4 or less) steps it
  easier.
- **A full interview** opens each round with a behavioral question and has another later on.
- **Superday:** 4 rounds, each with a more senior interviewer (Associate up to Managing Director),
  with a break screen between rounds showing how the last one went.
- **Chat or voice:** type (or tap the mic to dictate), or **Talk it through** for a hands-free voice
  view where the interviewer speaks and your answer goes in after a pause, like drills.
- **End interview** any time; you get results on what you answered.

### Results

- **Average score** (per round for a Superday), an honest **assessment** (how it went, what went
  well, what to work on), and **each question** with its score and what it missed.
- **Every answer counts like a drill**, so the Report Card and your scores update.
- Past interviews are listed in the sidebar and found in Search.

**Why:** drills coach; mock interviews test. Keeping them separate (no help mid-interview) is what
makes a mock feel like the real thing, and reusing drill scoring means practice under pressure
shows up in your progress.

---

## Report Card

How you're doing on the material that matters for your role, and what to do next.

### Your level

- Measured on the **always-asked (must-know) questions on your list** (47 for Investment Banking; see
  [DATA_ARCHITECTURE.md](DATA_ARCHITECTURE.md)), the same list the Question Bank opens on, not
  everything that might come up.
- Two numbers, shown as rings:
  - **Coverage:** how many of the always-asked questions you've practiced.
  - **Strength:** your average latest score on the ones you've practiced.
- Your **level** is the lower of what the two support, so a few great drills can't look advanced,
  and lots of shaky ones can't either:

| Level             | Coverage         | Average score                                  |
| ----------------- | ---------------- | ---------------------------------------------- |
| Intern            | (starting point) |                                                |
| Analyst           | 25%              | 6+                                             |
| Associate         | 60%              | 7.5+                                           |
| Managing Director | 85%              | 8.5+, and half your frequently-asked questions |

- **Managing Director is the goal**; the other levels are milestones. The level line fills by how
  far you are toward the next milestone, and a line names the goal and what's left, in order
  ("Goal: Managing Director. Left: practice 40 more always-asked questions · raise your average
  to 8.5 · practice 51 frequently-asked questions"). The ⓘ explains it all.

### The rest of the page

- **By topic:** one table, every topic on your list, in the same order as the Question Bank's topic
  tabs. Each row has its level, your average on its always-asked questions, how many you've
  practiced (under the level), a bar for how close it is to Managing Director, and **the next
  step toward that goal**, in order:
  1. **Practice its always-asked questions** ("Start: 6 to practice", "Practice 3 more"; the number
     is how many more reach 85%), opening on the ones you haven't drilled.
  2. **Raise the average to 8.5** ("Redo 2 under 5", then "Redo 3 scored 5–7": just those; if
     everything is 8+ but the average is still short, "Raise to 8.5+" opens your lowest-scoring one).
  3. **Practice half its frequently-asked questions** ("Practice 7 frequently asked").
  4. Done: a check and "Managing Director".

  A topic with nothing practiced shows "Not tested" in place of a level.

  Each step opens straight into practice: the first of its questions with the drill already started,
  browsing Your list filtered to just those questions, so Next goes to the next one and Back to that
  short list.

  Clicking the topic opens it on Your list. A topic with only frequently-asked questions for your
  role isn't graded ("Not graded", with how many of those you've practiced); its action is practicing
  half of them, then "Done". The Red Book's topic priorities (Core, Important,
  Light, Depends on group) aren't shown: your list already reflects them. There's no separate "Not
  tested yet" list; the table's actions cover it.

**Why:** a single "score" would mislead (it can't tell "barely started" from "weak at it"), and a
"you're ready" claim isn't one the app can stand behind. Two honest measures, a level named for
practice, and concrete next steps make the page useful without overpromising.

---

## Things that work across the app

### Your role

Six roles: Investment Banking, Private Equity, Restructuring, Hedge Fund / Equity Research,
Corporate FP&A, Sales & Trading. Behind the scenes each role rates the topics high, medium or low
priority (Industry varies by group), from the WSP guide's "Prioritize Based on the Specific Role"
table (Modeling, Brainteasers and Behavioral are our estimates). Those ratings sized each role's
list and set the topic order; they aren't shown as labels. The role changes:

- your list, and topic order, in the Question Bank;
- For you in Study Sessions;
- the suggested and ready-made mock interviews, and the questions they draw on;
- what the Report Card measures (your list's always-asked questions) and its next steps.

### Weak spots

A **concept** you keep missing: missed in 2+ different questions, or one you needed taught, or one
left shaky in a study session. It **clears** after you get it right twice in a row. Missing one
question once isn't a weak spot (that might just be that answer). Weak spots drive For you in Study
Sessions and "What needs work" in mock interviews.

### Search history

⌘K or the sidebar's Search history: finds study sessions by title, study conversations by what was
said, mock interviews by their transcripts, and Coach chats by title, with the matching words highlighted. A study
conversation opens at the matching message; a mock interview opens at its results.

### Your progress

Scores, stars, study progress, conversations and mock interviews are saved as you go. In the
prototype they're kept in your browser (see below).

---

## The content

- **Questions:** 2,020, built around WSP's interview prep material. The licensed source documents
  stay out of the code repository.
- **Variants:** the Accounting sections (189 questions with variants) were reviewed for real
  duplicates (merged, keeping both numbers working) and genuine alternate wordings.
- **Spoken answers:** about 256 ideal answers were rewritten from notes ("Income statement: …") into
  how a candidate would actually say them, with every number checked.
- **Concepts:** every topic has a concept map: about 1,000 concepts in all, every scored key point
  tagged with the concept it tests, and a concept list for each of the 107 study sessions
  (`src/data/concepts/`; the tutor works from it, but it isn't shown to students). Accounting's was audited by hand; the other nine are a first pass awaiting
  review.
- **Behavioral answers** are still written as coaching advice ("A strong approach: …") rather than
  sample answers; how to handle them is an open question.

---

## How the AI is used

- **DeepSeek** plays every role, each with its own instructions (`server/deepseek.ts`: the fast
  flash model scores drills; the expert model tutors, interviews and plans):
  - **The drill interviewer:** scores against the key points, coaches one pointer at a time, writes
    the debrief, what was missed and a short summary for your progress.
  - **The study tutor:** teaches concept by concept, runs the quick checks, opens sessions from your
    record.
  - **The mock interviewer:** asks without coaching, follow-ups, end-of-interview assessment.
  - **The interview coordinator:** turns what the student says in plain words into changes to the
    setup. Clicking an option doesn't call the AI, so those steps are instant.
- **Structured replies:** every AI turn returns a fixed shape (scores per key point, quality, what
  to say), so the app, not the AI, controls the flow (e.g. at most one retry).
- **Fallbacks:** if AI isn't available, drills score by matching key terms, sessions use scripted
  replies, and voice uses the browser's own voice, so the prototype still works.
- **Voice:** OpenAI GPT-Live for live voice in the Coach, study sessions and mock interviews
  (DeepSeek still writes every answer); in drills and mock setup, the browser's speech
  recognition, with replies read by ElevenLabs when it is configured, otherwise by the browser.
- **Keys stay on the server:** the AI runs behind the app's own endpoints; only live-voice audio
  goes from the browser straight to OpenAI, over a session the server opens.
- **QA agents** (`npm run qa`): simulated students with set behaviors (in drills: strong, hedging,
  partial, falling into the trap, fragment retries, "I don't know"; in sessions: quick learner,
  struggler, one-word replies, going off topic) run real drills and sessions against the AI; rule checks and a
  judge agent grade every transcript. Running these caught real issues: two pointers in one, giving
  the answer away, overpraising a taught answer, marking "understood" on bare answers.

---

## Key decisions and why

| Decision                               | Why                                                                          |
| -------------------------------------- | ---------------------------------------------------------------------------- |
| Voice first, chat available            | Interviews are spoken; typing is a fallback, not the default                 |
| Score one complete answer              | That's what an interview asks for; fragments get one ask for the whole thing |
| One coaching pointer, never the answer | Keeps the candidate thinking; a list of fixes is a lecture                   |
| Taught answers capped at 4/10          | Honest without being discouraging; the question comes back around            |
| Scores out of 10, not labels           | Easy to read and compare; labels like "Needs work" felt judgmental           |
| Concepts tag every key point           | Tells "weak idea" from "weak answer", and links drills to sessions           |
| A weak spot needs 2+ questions         | One miss is just one answer                                                  |
| Study tutor checks before marking      | "Understood" should mean you said it yourself                                |
| Mock interviews don't coach            | Testing, not teaching; that's what makes it realistic                        |
| Report Card levels named for practice  | The app can't promise interview readiness, so it doesn't claim it            |
| Level = lower of coverage and strength | Neither a few great drills nor many weak ones should look advanced           |
| Measured on your list's always-asked   | ~45 questions per role is a realistic target; ~2,000 isn't                   |
| One role setting, everywhere           | Role shapes everything; picking it per page would be confusing               |
| URLs for every view                    | Reload, Back and shared links all work                                       |
| Ideal answers written as speech        | They're the model for what to say out loud                                   |

---

## What's simplified in the prototype

- **Progress lives in the browser.** Scores, conversations and interviews are saved locally, per
  browser; a production version needs accounts and a database.
- **No sign-in.** The user is a placeholder ("Scott").
- **Demo progress for reviewers.** The flask icon at the bottom of the sidebar loads a made-up
  student partway through preparing for the current role (every Report Card state, a few stars, a
  finished and a part-way study session, a finished mock interview), or resets to a fresh start.
  It replaces that browser's progress, asking first if there's any. Hidden when built with `VITE_HIDE_DEMO=true`.
- **The live link is open:** anyone with it can use the AI on our account.
- **"Build your own study session"** exists in the code but is switched off.

---

## Open questions and next steps

- **Review the first-pass content:** the per-role tiers and the nine newer concept maps (see
  [TIER_REVIEW.md](TIER_REVIEW.md)).
- **Behavioral answers:** keep as coaching advice, or rewrite as first-person sample answers?
- **Longer sessions:** most now cover 10–12 concepts; should some be optional extras?
- **Past drill attempts** on each question (reread what the coach said).
- **Report Card trend** (vs. last week) needs a daily snapshot of scores.
- **Accounts, saved progress, and access control** for anything beyond a prototype.
- **Resume-based questions** in mock interviews (needs a resume on the account).

---

## Glossary

- **Key point:** a must-say part of an ideal answer; the drill scores each one.
- **"Watch out:" point:** a common trap the coach looks for; not scored.
- **Concept:** an idea a key point tests (e.g. "Depreciation's tax shield"); shared by drills,
  sessions and the Report Card.
- **Weak spot:** a concept you keep missing (2+ questions, taught, or shaky); clears after two right
  in a row.
- **Variant:** another wording of the same question.
- **Fragment:** a retry that's only a piece of the answer; asked once more for the whole thing.
- **Always asked / Frequently asked:** how often a question comes up for your role; in the data,
  must-know / essential.
- **Your list:** a role's always-asked and frequently-asked questions (about 150); what the
  Question Bank opens on, mock interviews draw from, and the Report Card measures.
- **Coverage / Strength:** how many of your always-asked questions you've practiced / how well you
  score on them.
- **Understood / shaky:** a study session concept you explained yourself / needed help with.
- **For you:** suggestions tailored to your record and role (Study Sessions' For you tab; Mock
  Interviews' Recommended for You).
