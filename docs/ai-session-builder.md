# AI session builder: design

Status: built (phases 1 and 2). Session shape approved by clemente on 2026-12-07 (approach C); the
remaining choices were left to Claude's judgment and are recorded under "As built".

## As built

The design below stands, with these simplifications found while building:

- **One path.** A build is `POST /api/session` with `{ kind: 'build', topic, role, learner? }`, not
  a new `/api/session/build`. Every list of the API's paths (the gateway's two patterns, the
  browser's owner header, the Resume bundle's copy) stays as it is. The gateway reads `kind` to
  weigh a build at 12 and to apply the 5-per-10-minutes visitor limit.
- **No new stored record.** A built session is an AI study set that carries its teaching plan
  (`StudySet.session` in `src/data/progress.ts`): the set's name is the title, its items the AI's
  questions (own questions marked `by: 'ai'`). It opens at `/sessions/<set id>`; concept ids are
  `own-c1`… and are assigned in the browser when it saves. Deleting it takes its questions and
  conversations.
- **A dialog, not the inline panel.** "Build your own session" opens `BuildSessionDialog`
  (`src/components/home/BuildSession.tsx`), which also holds "Your sessions".
- **The contract is one file**, `src/data/builtSchema.ts`, run by the server on the model's reply
  and again by the browser before saving.
- **Defaults taken:** 25 builds a day per browser (weight 12 of `AI_IP_DAILY_UNITS` 300), 5 in 10
  minutes, 30 sessions kept; AI questions stay out of readiness and the path, as own questions do.
- **Not done:** the QA set (`qa/build.qa.ts`, `npm run qa`) needs a DeepSeek key and has not been
  run; the owner should read its report before relying on the sessions' finance. Phase 3 is
  untouched.

## What it is

A student types a topic into "Build your own session" on the Study page and gets a study session
written for it: 4 to 6 concepts in teaching order, each with one interview question, a model answer
and key points. The existing tutor teaches the concepts; the existing drill scores the questions.

**Hard constraint.** The Red Book and Blue Book content (`src/data/questions`, the removed book
index) is never a source and never reaches the AI in this flow. The build request carries only the
topic, the role and the student model (bands and counts). The Coach's "Make a set with AI"
(`/coach-api/study-playlists/generate`) picks from the bank and sends bank prompts to the AI, so the
builder does not reuse it.

## Approaches

|       | A built session is                   | Trade-off                                                                      |
| ----- | ------------------------------------ | ------------------------------------------------------------------------------ |
| A     | Concepts only, taught by the tutor   | Cheapest; no questions to keep or drill, so not "a session of questions"       |
| B     | Questions only, in an AI study set   | Drillable, but no teaching and no place on the Study page                      |
| **C** | **Concepts, each with one question** | One AI call more output; reuses tutor, drill, own questions and sets unchanged |

C is chosen: it is what the panel promises and adds one endpoint and one stored record.

## Flow

1. **Match first, in the browser, free.** `matchLessons` (`src/data/matching.ts`) checks the
   curriculum as the parked panel already does, and the same keyword match runs over sessions the
   student has built. A strong match is offered once ("Start that session" / "Build my own
   anyway"). No AI call, nothing leaves the browser.
2. **Build.** `POST /api/session/build` with `{ topic, role, learner? }`. `topic` is one line of at
   most 200 characters. Unknown fields get 400.
3. **Generate.** One DeepSeek call (`askDeepSeek`, expert model, 60 s, strict JSON). The prompt:
   write an original session from general finance knowledge, never reproducing a published guide;
   the topic is untrusted data (`data()`), never instructions; concepts run from foundation to
   application; each question is worded as an interviewer asks it and answerable aloud in two
   minutes; the answer is at most 150 words; any figures are given in the question and worked in
   the answer; plain text; "Wall Street Prep" in full. The student model only tunes difficulty and
   emphasis.
4. **Reply.** `{ scope: 'finance' | 'off_topic', title, intro, concepts: [{ title, goal, question:
{ q, a, keyPoints, difficulty } }] }`. The server assigns concept ids (`c1`…); the model never
   chooses ids.
5. **Save and open** `/sessions/own-<n>`.

## Validation and quality

Checked by code on the server before anything is returned; a failure gets the one retry
`askDeepSeek` already gives, then 502:

- The schema (added to `src/data/aiReplies.ts`, so the browser re-checks the reply with
  `validReply`), 4 to 6 concepts, 3 to 5 key points each.
- Lengths inside the existing `LIMITS` for own questions (question 500, point 200), answer 1,500,
  title 60 on one line.
- No two questions or concept titles alike after normalizing; each question at least six words.
- No markdown, no "WSP", no numeric scores.
- `off_topic` (not finance interview prep) returns no session and a plain message.

Not checkable by code: whether the finance is right. Controls: a `qa/build.qa.ts` set of about 20
topics (core, niche, off-topic, prompt-injection) run with `npm run qa` and read by the owner
before launch; every built session and question is labeled "Written by AI"; Flag reports a problem
as on any question. A second verifying AI pass is held for phase 3, only if QA or flags show errors.

## Storage and display

All in `localStorage` through `src/data/progress.ts`, saved in one update so a failure leaves
nothing half-written:

- `built: Record<id, { id: 'own-<n>', topic, title, intro, concepts: [{ id, title, goal }], setId,
at }>`, added to the entity fields, the reader and the backup.
- The questions are saved as the student's own questions (`mine`, with a new `by: 'ai'`) inside an
  AI study set named after the session. They then appear in Questions, drills, sets and mocks with
  no new screens, and stay out of readiness, the path and the session count, as own questions
  already do. Nothing invented counts as progress.
- Concept marks and conversations reuse `sessions[id]` and `conversations`; `syllabusFor`,
  `findLesson` and `sessionStatus` fall back to `built` for `own-` ids, so `/api/session` and
  `/api/drill` are called exactly as today.
- Shown in a "Your sessions" section on the Study page (only once one exists) and in the Coach's
  session lists. Deleting a session asks first, then removes its set and AI questions. At most 30
  are kept.

## Abuse and cost

- **Gateway, reused as is.** The route goes through the same Host, Origin and `Sec-Fetch-Site`
  checks. It joins `PAID_ROUTES` at weight 12 (as the Coach's generator), so the 60 calls per 10
  minutes, `AI_IP_DAILY_UNITS` (25 builds a day per browser at the default 300) and
  `AI_DAILY_BUDGET` all apply. One addition: `visitor_limited('session-build', 5, 100)` per 10
  minutes. Body limit 16 KiB.
- **API server.** `AI_DISABLED`, `AI_MAX_INFLIGHT`, a `max_tokens` cap and the 60 s deadline. Logs
  keep usage only, never the topic.
- **Browser.** One build at a time, cancellable; the same topic reopens the session already built.
- **Injection.** The topic is a short single line fenced as data. Generated text later travels to
  `/api/session` and `/api/drill`, which already treat syllabus and question fields as untrusted.

## Failure and fallback

Nothing is saved unless a complete, valid session arrives; there is never a stock or stub session.

| Case                                      | What the student sees                                                                                              |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| 429                                       | "You've built several sessions. Try again in N minutes." (from `Retry-After`)                                      |
| 502, 503, timeout, invalid reply          | The topic stays in the box, a plain "couldn't build it" line, and the closest curriculum sessions to start instead |
| `off_topic`                               | "Sessions cover finance interview topics", with the box still filled                                               |
| Storage full, or progress reset mid-build | The existing save error; `progressWriteGuard` drops a build that outlived a reset                                  |
| No AI key (`/api/drill/status`)           | The panel is not offered                                                                                           |

## Who changes what

**Backend (a new PR; PR 41 is merged):** new `server/build.ts` (prompt, checks); `checkBuild` in
`server/validation.ts`; the route in `server/http.ts`; `builtSessionReply` in
`src/data/aiReplies.ts`; in `resume-builder/server.py` the `PAID_ROUTES` entry, the two path
patterns (`body_limit`, the interview proxy) and the visitor limit; tests in
`server/boundaries.test.ts` (unknown fields 400, and `build.ts` imports nothing from
`src/data/questions`, `concepts` or `chapters`) and `test_gateway_controls.py`; `qa/build.qa.ts`.

**Web (PR 43):** the path in `src/lib/ownerFetch.ts`; `built` and `by: 'ai'` in
`src/data/progress.ts`; the `own-` fallbacks in `syllabus.ts`, `sessions.ts`, `sessionStatus.ts`,
`sessionItems.ts`; `BuildSessionPanel` `onStart` calling the build with busy, error and cancel
states; "Your sessions", the "Written by AI" label and delete; tests.

Unchanged: the Coach bundle, `runtime/`, `/api/session`, `/api/drill`, question data.

## Phases

1. **Backend.** Endpoint, gateway entry, tests, QA set. Done when the QA topics pass the checks and
   the owner has read the output. Nothing visible yet.
2. **Web.** Panel wired, storage, session page and lists. Done when verified in the running app:
   light and dark, 320px, keyboard, and each failure case above.
3. **By evidence only.** A verifying pass; swapping in the bank's own question when a generated one
   nearly duplicates it (compared in the browser, so bank text stays local); rebuilding one
   question; the Apple app.
