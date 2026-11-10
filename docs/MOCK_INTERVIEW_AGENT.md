# Mock Interview Agent: build spec

How the mock interview agent should behave and look, from the Mock Interviews home screen through setup, the interview itself, and the results. Written so an engineer can hand it to Claude Code and build it.

> **Status (October 5, 2026): built.** This is the original spec, kept for its reasoning. Where it
> and the app differ, the app (and [CURRENT_STATE.md](CURRENT_STATE.md#product-and-navigation)) is
> current. The main differences:
>
> - **Role isn't asked.** It comes from the app's setting and is pre-filled; setup opens on what to
>   practice ("What kind of interview would you like to run?"). Changing it here applies to that
>   interview only.
> - **Questions come from your list, not the whole bank.** The default source is labeled "Your
>   list" (the role's always-asked and usually-asked questions, always-asked weighted most); short
>   pools top up from the list. Topics show "(N always asked)", not "core"; the topic card has no
>   default or Skip, just Done.
> - **Recommended for You** picks 8 for What needs work and Always-Asked Questions You Haven't Tried
>   (the latter only when nothing needs work), up to 40 starred, and adds a weak-topic **Tune-Up**.
>   Suggested cards come from `src/data/mockCatalog.ts` (e.g. "First Round"), and the confirmation is
>   a template (`pickedLine`), not an AI call.
> - **Voice shipped:** the interview has a hands-free GPT-Live voice view (`LiveVoiceView`, started
>   from the chat). There's no mute or read-aloud control in the chat view, and no voice button
>   during setup (just the mic).
> - **Setup turns are saved** with the interview and shown above it.
> - **No Report Card link** into a mock; old `?source=` links still open the coordinator.
> - **Types and API differ in detail:** `MockSetup` has no `role` (it's separate state) and adds
>   `whole`, `format`, `from` and `list` (`src/data/mock.ts`); the coordinator request sends `topics`
>   and the question text being answered, and has no `filled` field; the response is flat fields
>   with an "unchanged" sentinel, and `start: true` can begin the interview.
> - **The AI is DeepSeek, not Claude.** The coordinator runs through `askDeepSeekJson` in
>   `server/interview.ts` on the default expert model with a 28 s timeout; the "low effort, under
>   3 seconds" target below was not kept.
> - **Two more formats:** Coffee chat and Resume story are suggested interviews with a fixed short
>   script and their own answer clock (`FORMATS` in `src/data/mock.ts`, cards in
>   `src/data/mockCatalog.ts`). They are not part of the five-settings model below.
> - Smaller copy and layout differences (card title 14.5px; the setup composer reads "Describe the
>   mock you want" and the interview composer "Answer the interviewer"; results have a single "New
>   mock interview" button; a Superday shows its round in the header counter, "Round 1 of 4 · 1 of
>   48", with no divider).

**Reference:** the setup should feel like Claude's own question flow:

- a short reply in the thread;
- a question card docked above the composer, with numbered options, "Something else" and Skip;
- once answered, the card collapses into the thread as a small "question → answer" block.

---

## 1. The model in one paragraph

There is one agent and one setup. Every mock interview is the same five settings:

1. role
2. what to practice
3. difficulty
4. length
5. where the questions come from

**Start a mock interview** fills them in by asking. **A suggested interview** arrives with them already filled in and skips to the confirmation. In both cases the student can say anything in their own words at any point, and the agent folds it into the setup. Starting the interview switches the same thread from the setup agent to the interviewer. Feedback always comes at the end.

---

## 2. Entry points

| Entry                                                 | First user message (injected)                                           | Settings pre-filled     | First agent turn                             |
| ----------------------------------------------------- | ----------------------------------------------------------------------- | ----------------------- | -------------------------------------------- |
| **Start a mock interview** (main CTA)                 | "Let's set up a mock interview"                                         | none                    | Asks for the role                            |
| **Suggested interview card**                          | The card's prompt, e.g. "Give me a quick first-round technical screen." | All five, from the card | Says what it will do, then "Ready to begin?" |
| **Report Card → "Mock interview on what needs work"** | The What-needs-work card's prompt                                       | All five                | Same as a suggested card                     |

**Route:**

- **Setup:** `/mock-interviews/new`, plus `?start=<suggestion id>` for a card. `?q=<question numbers>&name=<name>` (`mockListUrl`) opens a fixed list of questions the same way, at the confirmation: the pool is exactly that list, in an interview's order; changing difficulty keeps it, changing length, source or what to practice makes it a standard interview.
- **Interview:** after Start, the URL replaces to `/mock-interviews/<id>`, so Back from the interview returns to the Mock Interviews home, not to setup.

**Home screen:** only the CTA and the Suggested mock interviews grid, with For you cards first. In-progress and completed interviews may be added as cards later. They're out of scope here.

---

## 3. The setup conversation (custom interview)

### 3.1 The steps

The agent asks one question at a time, in this order, and skips any step that's already filled.

| #   | Question card title                                                                                                                                                                            | Options (in order)                                                                    | Default / Skip     |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- | ------------------ |
| —   | _Role: not asked._ It comes from the app's "Preparing for" setting, so the opening is just the first question, with no greeting. It can still be changed through Adjust setup or by saying so. |                                                                                       | Current role       |
| 2   | **What kind of interview would you like to run?**                                                                                                                                              | Full Interview · Technical-Heavy · Behavioral-Heavy · Focus on Specific Topics        | Full Interview     |
| 2a  | _(only after Focus on Specific Topics)_ **Which topics?**                                                                                                                                      | The role's technical topics, core topics first. **Multi-select**, with a Done button. | Role's core topics |
| 3   | **How challenging should I make it?**                                                                                                                                                          | Adaptive (recommended) · Standard · Advanced                                          | Adaptive           |
| 4   | **Ready to begin?**                                                                                                                                                                            | Start interview · Adjust setup                                                        | n/a (no Skip)      |

**Length and question source aren't asked.** They default to Standard length (about 15 questions) and the whole question bank. The student changes them through **Adjust setup** or by saying so ("make it 20 minutes", "use my starred questions").

### 3.2 What each agent turn says

Each turn has a **one-line acknowledgment** of the last answer, then the **question in bold**, plus an optional one-sentence recommendation. Keep it short, like the screenshots:

> **Turn 1.** **What kind of interview would you like to run?** (The role comes from the app's setting.)

> **Turn 2.** Investment Banking it is.
> **What kind of mock interview do you want to run?**

> **Turn 3.** Technical-heavy, got it.
> **How challenging should I make it?** (Adaptive is marked "(recommended)" in the card.)

> **Confirmation turn.** Here's your interview: a technical-heavy Investment Banking interview, about 15 questions, adaptive difficulty. Feedback comes at the end.
> **Ready to begin?**

**Rules for the agent's voice:**

- **Address the student directly** and use plain words: no jargon in the setup, no exclamation marks, no filler ("Great question!").
- **Never ask two things at once.**
- **Don't repeat the options in the message text.** They're in the card.
- **The confirmation always restates the full setup in one sentence** and says feedback comes at the end.

### 3.3 Free-form input ("Something else" and the composer)

The student can type or dictate at any point, two ways:

- **"Something else" row:** in the question card, answering _this_ question in their own words.
- **Composer ("Or reply directly…"):** saying anything.

Both go to the AI. The agent:

1. **Updates whichever settings the message implies.** It can be several at once: "A tough 20-minute PE round on LBOs" sets role, mix, topics, difficulty and length.
2. **Acknowledges in one line** what it took from the message.
3. **Moves to the next unfilled step,** or straight to the confirmation if everything's filled.

It also handles:

- **Off-topic or impossible requests** (e.g. "Goldman-specific questions"): it says what it can do instead, in one sentence ("I don't have firm-specific questions, but I can make it a tough Investment Banking round"), and carries on.
- **Ambiguity:** it picks the most likely reading and says so, rather than asking a clarifying question. The student can correct it.

**Yes, this is the right behavior.** It's what makes the Start button a true custom interview: our options are suggestions, not limits. The only hard limits are what the question bank contains. The agent can't invent questions or firms, so it maps every request onto the five settings and says so when something doesn't fit.

### 3.4 Skip

**Skip** takes the step's default, which is the recommended option, and moves on. The collapsed block in the thread shows the question with "Skipped: Adaptive", so the student can see what was chosen.

### 3.5 Adjust setup

Adjust setup stays conversational; it isn't a form. Picking it asks:

> **What do you want to change?** Role · What to practice · Difficulty · Length · Where the questions come from · Something else

**Picking a setting re-asks that one question:**

- **Length options:** Quick round (~15 min, about 8 questions) · Standard (~30–45 min, about 15) · Superday (4 rounds of 12, a new interviewer each round).
- **Source options:** The whole bank · What needs work · Starred · Not tried yet. Each list shows its question count and is disabled when the student has none; a disabled option says why on hover.

After the answer it goes back to **Ready to begin?** with the updated sentence.

---

## 4. Suggested interviews (pre-configured)

**Same logic, different starting point:** a card is a saved set of the five settings plus a prompt. Clicking one:

1. Opens the setup thread with the card's prompt as the student's message.
2. The agent replies with what it will do and why, then **Ready to begin?**:

> You picked **First-round technical**. I'll run a quick technical screen for Investment Banking: about 8 questions at a typical first-round level, mostly accounting and valuation. Feedback at the end.
> **Ready to begin?** Start interview · Adjust setup · Something else

**The exit hatches are the same as in a custom setup:**

- **Adjust setup:** change any setting.
- **Something else / composer:** say what they want instead.
- **Back:** return to the home screen.

**Yes, this is a good idea.** One flow, one confirmation card and one agent means a suggestion is only a shortcut, never a separate mode. It also means a suggestion can never start an interview without the student seeing and confirming what it is.

**For You cards** (What needs work, Not tried yet, Starred) say what's in the list:

> You have 23 questions you scored under 6 or that test your weak spots. I'll ask all of them, about 1 hour. Feedback at the end.

**List size cases:**

- **Over 40 questions:** "I'll take 40 of them, the most commonly asked first."
- **Shorter than the length:** "the rest will be core questions for Investment Banking."

---

## 5. How it looks

### 5.1 Screen

- **Full-height chat column:** max ~820px, centered, and the sidebar stays.
- **Header:**
  - Back chevron.
  - "Mock interview · Setup". This becomes the setup summary once the interview starts.
  - No other chrome.
- **No "coordinator" label above agent messages.**

### 5.2 Thread elements

| Element               | Look                                                                                                                                                             |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Student message**   | Right-aligned bubble, soft fill (`bg-student`), 15px                                                                                                             |
| **Agent message**     | Left, no bubble, 16px. The question sentence is semibold; acknowledgment and recommendation are regular.                                                         |
| **Thinking**          | A muted one-line status in the thread while the AI works ("Setting up your Investment Banking interview…"), with the animated dots. Not shown for instant steps. |
| **Answered question** | A bordered block in the thread: question in muted 13px, answer in 15px ink. This replaces the question card once it's answered and isn't interactive.            |

### 5.3 The question card

The card is docked directly above the composer, the same width as the composer, rather than inline in the thread.

- **Title row:** the question in 15px. There's no close button: the card stays until the question is answered, since Something else and the composer already take free-form answers.
- **Options:** numbered rows, `1`, `2`, `3`…, each in a small square badge.
  - **Height:** about 44px each, with dividers between.
  - **Detail line:** optional, in muted text (e.g. "Behavioral and technical, like the real thing").
  - **Recommended option:** marked "(recommended)".
- **Focus:** the first row starts focused, with a blue ring, light fill and a ↵ hint on the right.
- **Last row:** a pencil icon and "Something else", which turns into an inline text field on click. A **Skip** button sits on the right of that row.
- **Multi-select (topics):** checkboxes instead of numbers, and the Skip button becomes **Done**.
- **Keyboard:**
  - ↑/↓ move between rows.
  - Enter picks the focused row.
  - The number keys 1–9 pick an option directly.
- **Hover:** `bg-row`, as everywhere in the app.

### 5.4 Composer

- Placeholder "Or reply directly…" while a question card is open; "Message your interviewer…" during the interview.
- **Mic:** dictation into the text field.
- **Voice button:** hands-free voice, for the interview. It can ship later; leave room for it.
- Enter sends; Shift+Enter starts a new line.

---

## 6. Starting and running the interview

**Start interview:**

1. Creates the interview record (`startMock`) and replaces the URL with `/mock-interviews/<id>`.
2. Keeps the thread on screen and adds a divider ("Interview started"). For a Superday, "Round 1 of 4 · with an Associate".
3. The interviewer's first message follows: greeting plus first question.

**Header during the interview:**

- Back.
- The setup summary.
- "3 of 15".
- Mute / read aloud.
- End interview.

**During the interview:**

- **The interviewer only interviews.** No scores, hints, model answers or coaching, and no option cards. The student answers in the composer by typing or dictating.
- **Follow-ups** come on Advanced, and on Adaptive when the student is doing well.
- **Every answer is still scored silently** and saved like a drill, so the Report Card updates.

**Results:**

- **Superday:** a short round break between rounds shows the round's average and the next interviewer.
- **The end:** the results show in the same place: overall average, a short written assessment (what went well / what to work on), and each question with its score and one-line takeaway.
- **Actions:** **New mock interview** and **Back to Mock Interviews**.

---

## 7. How the agent works (implementation)

**Recommendation: hybrid.**

- **Clicks are instant and handled in the client.** Picking an option, Skip and Done advance the state machine locally, with template acknowledgments ("Investment Banking it is."). No network call, no wait.
- **Words go to the AI:** "Something else", anything in the composer, and the suggested-card confirmation message. The AI returns structured output that the client validates and applies.

This keeps the click path as fast as a form, while anything the student says gets an actual agent.

### 7.1 Setup state

```ts
type Setup = {
  role: Role
  mix: 'full' | 'technical' | 'behavioral'
  topics: Chapter[] // only when targeting topics
  difficulty: 'standard' | 'advanced' | 'adaptive'
  length: 'quick' | 'interview' | 'superday'
  source: 'all' | 'needs-work' | 'starred' | 'not-tried'
  count?: number // "all of a list", capped at 40
}
type Step = 'role' | 'mix' | 'topics' | 'difficulty' | 'confirm' | 'adjust' | 'length' | 'source'
type Filled = Partial<Record<keyof Setup, true>> // which settings have been decided
```

**Next step:** the first of role → mix → (topics, if mix is technical with targeting) → difficulty that isn't filled, then confirm.

**Starting fill:**

- **Custom setup:** nothing filled.
- **Suggestion:** everything filled.

### 7.2 Thread state

```ts
type Turn =
  | { from: 'student'; text: string }
  | { from: 'agent'; text: string; bold?: string } // acknowledgment + question
  | { from: 'answered'; question: string; answer: string; skipped?: boolean }
  | { from: 'status'; text: string } // transient "thinking" line
  | { from: 'divider'; text: string } // "Interview started"
```

The open question card is derived from the current step, not stored in the thread.

### 7.3 AI call: `POST /api/interview`, `kind: 'coordinator'`

Replaces today's `kind: 'setup'`.

**Request:**

```json
{
  "kind": "coordinator",
  "message": "make it a tough LBO round, 20 minutes",
  "answering": "difficulty",
  "setup": { ... }, "filled": { ... },
  "role": "Private Equity", "roles": [...], "chapters": [...],
  "lists": { "needs-work": 23, "starred": 4, "not-tried": 118 },
  "history": [ { "from": "agent", "text": "..." }, ... ]
}
```

**Response** (JSON schema, enforced):

```json
{
  "patch": { "topics": ["LBO / Sponsors"], "difficulty": "advanced", "length": "quick" },
  "reply": "A tough 20-minute LBO round, got it.",
  "note": "I don't have firm-specific questions, so I'll keep it general to Private Equity."
}
```

- **Client side:**
  - Validates the patch: known enums, topics in `chapters`, and a list source only if it has questions.
  - Applies it and marks those settings filled.
  - Shows `reply` (and `note` if any), then the next step's question.
- **The server doesn't choose the next question,** so the order stays predictable and testable.
- **Model:** originally `askClaude(..., effort: 'low')` with a target under 3 seconds. Built as `askDeepSeekJson` (default expert model, 28 s timeout).
- **AI unavailable or invalid output:** the agent says "I couldn't follow that. Pick an option, or try saying it another way." and re-opens the same question card.

**Suggestion confirmations** use fixed templates built from the setup (`setupSentence(setup, role)`), not AI. They're instant and always accurate.

### 7.4 Role

**Recommendation:** picking a role in setup applies to **this interview only** and doesn't change the app-wide "Preparing for" setting.

**Why:** a student who mostly preps for IB but tries one PE mock shouldn't find their Question Bank and Study Sessions re-sorted.

**This is a decision for you to confirm.** The current build changes the app-wide role.

### 7.5 Persistence

- **The setup conversation isn't saved.** Leaving before Start discards it.
- **Once started,** the interview record holds the setup and the interview turns, as today. The setup turns could be saved with it, so a reopened interview shows how it was set up; that's optional.

---

## 8. Files

| File                                      | Change                                                                                          |
| ----------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `src/components/mock/MockCoordinator.tsx` | Rebuild around the state machine, thread turns and docked question card                         |
| `src/components/mock/QuestionCard.tsx`    | **New.** Numbered options, Something else, Skip/Done, keyboard                                  |
| `src/components/mock/InterviewRunner.tsx` | Render inside the same thread layout. Divider plus interviewer turns; no layout jump on Start.  |
| `src/components/mock/suggestions.ts`      | Each suggestion keeps `prompt` + full `setup`. Add `setupSentence()` for the confirmation text. |
| `src/data/mock.ts`                        | `setupSentence(setup, role)`, step order helpers, and the defaults per step                     |
| `server/interview.ts`                     | Replace `kind: 'setup'` with `kind: 'coordinator'` (request/response above)                     |
| `src/lib/interviewAI.ts`                  | `aiCoordinator(...)` client call                                                                |
| `src/components/report/ReportCard.tsx`    | Link stays `/mock-interviews/new?start=needs-work`                                              |
| `docs/CURRENT_STATE.md`                   | Update the Mock Interviews section                                                              |

---

## 9. Acceptance criteria

**Custom setup:**

1. Clicking **Start a mock interview** opens `/mock-interviews/new` with "Let's set up a mock interview" as the first student message and the role question card open.
2. Each option click shows an answered block, a one-line acknowledgment and the next question card, with no loading state.
3. **Target a topic** opens a multi-select topic card; **Done** is disabled until one is picked.
4. **Skip** takes the recommended default and shows "Skipped: <default>".
5. **"Something else" / composer:**
   - Typing "a tough 20 minute LBO round for PE" updates role, topics, difficulty and length.
   - It acknowledges in one line.
   - It goes straight to **Ready to begin?** when nothing's left to ask.
6. **AI failure** re-opens the same question with a one-line apology, and the setup isn't lost.

**Confirmation and Adjust:**

7. The confirmation sentence always matches the setup that **Start interview** will run.
8. **Adjust setup** asks what to change, re-asks just that setting, then returns to the confirmation.
9. **Source options** with no questions are disabled, with a reason.

**Suggestions:**

10. A **suggested card** opens with its prompt, a "You picked…" summary and **Ready to begin?**, with no other questions asked.
11. **For You cards** state the list size, "all of them" vs "40 of them", and any top-up.

**Starting and the interview:**

12. **Start interview** replaces the URL with the interview's id; Back from the interview returns to the home screen.
13. During the interview there are no scores, hints or option cards. Results come at the end.
14. Answers are saved as drills; the Report Card reflects them.

**Card behavior and look:**

15. **Keyboard:** ↑/↓ and Enter work in the question card, and number keys pick an option.
16. **Hovers** use `bg-row`. There's no "coordinator" eyebrow, and the confirmation has no eyebrow label.

## 10. Out of scope (later)

- In-progress and completed interview cards on the home screen.
- Hands-free voice mode in the interview (the composer's voice button).
- Resume or CV-based questions, and firm-specific interviews.
- Saving setup conversations.

## Sources

[`src/data/mock.ts`](../src/data/mock.ts) (`MockSetup`, `LENGTHS`, `FORMATS`, `setupSentence`) ·
[`src/data/mockCatalog.ts`](../src/data/mockCatalog.ts) ·
[`src/components/mock/MockCoordinator.tsx`](../src/components/mock/MockCoordinator.tsx) ·
[`src/components/mock/InterviewRunner.tsx`](../src/components/mock/InterviewRunner.tsx) ·
[`src/lib/interviewAI.ts`](../src/lib/interviewAI.ts) ·
[`server/interview.ts`](../server/interview.ts) ·
[`src/lib/routes.ts`](../src/lib/routes.ts) (`mockListUrl`)
