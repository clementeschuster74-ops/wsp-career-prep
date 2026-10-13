# One version: merge plan

Plan, 2026-10-12. The goal is **one version of everything**. Three inputs become one codebase:

| Input | What it is | Role in the merge |
| ----- | ---------- | ----------------- |
| **Refactored release** | `career-workspace-release` at `dd9c0fc`, after the Waves 2R–4 refactor: lazy question data, versioned progress, validated AI requests and replies, gateway quotas, bundle budget, CI | **Target.** Everything lands here (D1) |
| **Upstream prototype** | `smccarthy-wsp/wsp-interview-app`, main at `b9fd8d7`; what `localhost:5173` served. 88 commits since our fork | Content and workflows, ported in |
| **WSO report** | [wso-academy-gap-analysis.md](wso-academy-gap-analysis.md): 107 competitor capabilities mapped, 4 build items | 4 items, folded into existing surfaces |

Nothing ends up running in parallel. Every upstream commit lands as a step or is retired in favor of
our equivalent; [Appendix A](#appendix-a-every-upstream-commit-mapped) maps all 88. Symbols are named
rather than line numbers, because the code is still moving.

## Facts the plan rests on (verified 2026-10-12, before W1)

**Upstream**

- **No shared Git history.** We forked from about upstream `f66b52b` (2026-10-05). Every port is a
  re-implementation, not a `git merge`; the screens have diverged too far for patches.
- **Content merges cleanly.** Our `src/data/{questions,variants,concepts,tiers,chapters}` are still
  byte-identical to upstream at the fork. CI's "I1 question data unchanged" gate has kept them locked.
- **Upstream content since the fork:**
  - 84 new questions (2,020 → 2,104), with no ID or number collisions;
  - `framework` steps on 1,888 questions and a `coachTip` on all 2,104;
  - 8 answer fixes, with key-point text changed on 7 of them (counts and tags unchanged);
  - a per-role "how often asked" rating for every question (`askTiers/`: always, usually, sometimes,
    never).

  None of the new text says "WSP". The question and variant JSON grows from about 2.2 MB to 3.1 MB.
- **One data defect upstream:** 63 of the 84 new questions carry 4 concept tags for 3 scored key
  points. `focus.ts` would count the extra concept as missed on every attempt; upstream has the same
  bug.
- **Server:** upstream uses Anthropic; we use DeepSeek only (binding). Only prompt text and reply
  schemas port.

**What the refactor changes in this plan**

| Refactor fact | Consequence |
| ------------- | ----------- |
| `scripts/question-data.mjs` builds the question data as virtual modules. `virtual:wsp-data/questions` (eager) carries every field except `a`; `virtual:wsp-data/answers` (lazy) carries `a` only. | Copied verbatim, `framework` and `coachTip` would land in the **eager** chunk. They must move into the lazy answers projection (W1.2). |
| `npm run build` enforces a bundle gate (`scripts/check-bundle.mjs`): initial JS gzip must stay within 5% of 911,956 bytes. | W1.2 has to keep the initial bundle inside the gate; measure it. |
| The `tiers` projection already strips the review notes (`why`), and `askTiers` files have the same `{tiers, why}` shape. | Switching to askTiers is mostly pointing the projection at a new folder (W2.1). |
| CI (`.github/workflows/ci.yml`) checks that question data is unchanged since `57b62a8`, and lints and whitespace-checks against `57b62a8`. | W1.1 must move that baseline to the merge commit, and that needs D2. (Since replaced: CI locks question data with `src/data/manifest.json`, refreshed by `node scripts/question-hashes.mjs --write` in a reviewed content commit, and lints and whitespace-checks the whole tree.) |
| The progress store is versioned, and each record is checked by a validator (`attempt`, `drill`, `mock` in `progress.ts`). | New fields (`delivery`, mock `format`, `brief`) need validator entries. |
| AI replies are checked against `src/data/aiReplies.ts`; request bodies against `server/validation.ts`, where a question is `{q, a, keyPoints}`. | `framework`, `delivery`, `format` and `brief` must be added to both schemas, or requests get a 400 and reply fields are rejected. |
| The gateway has a daily AI budget (`AI_DAILY_BUDGET`, default 1000), quotas and the `AI_DISABLED` kill switch. | The open live site is now bounded in spend. Closing it (D10) is still advised, but less urgent. |
| The Coach release pinned in `coach/provenance.json` (`e99e7d7`) exists, clean, at `~/.codex/worktrees/6ef8/WSP - HTML` and 4 other Codex worktrees. | `build:coach` is unblocked with `WSP_COACH_SOURCE`. **Keep one copy** when cleaning up Codex worktrees (D11). |
| `WSP Interview Prep.html` was last rebuilt in `66b4117`; `dd9c0fc` only changed a Coach patch. | The standalone file is current today; W1.4 and W6.2 rebuild it. (Since replaced: it is build output, not in git; `npm run build:single` builds it, so W1.4 and W6.2 no longer commit it.) |
| Resume Builder CRM and saved-jobs files are byte-identical to `~/Desktop/render-deploy-wsp`, which has uncommitted changes. | W5 edits go there, then `npm run build:resume` (D12). |

## Decisions needed before starting

Each decision has a recommendation; a **bold** decision blocks the workstream named in brackets.

| #   | Decision | Recommendation |
| --- | -------- | -------------- |
| **D1** | Which repo is the one version? [all] | **This repo.** Upstream is frozen afterwards with a pointer here, and content work continues here. Coordinate with its author. |
| **D2** | Lift the content lock (PRODUCT.md, CLAUDE.md, CI gate I1) for upstream's content: 84 new questions, 8 answer fixes, frameworks and tips, ratings. [W1] | **Accept.** Reword the rule to "changes only through reviewed content commits", and move the I1 baseline to the merge commit. Upstream marks the ratings and new questions as agent-written, "needs instructor review", so log that in `TIER_REVIEW.md`. |
| **D3** | askTiers becomes the only frequency system, and `tiers/` is deleted. [W2] | **Accept.** For Investment Banking, Your list goes from 148 to 315 questions (28 always + 287 usually), and the always-asked base the Report Card measures from 47 to 28. Labels become "Always asked" / "Usually asked". |
| D4  | Readiness. | Keep our **level names** (Intern → Managing Director; brand-binding). Adopt upstream's **top-level criteria**: every always-asked question drilled with none weak, 90% of usually-asked drilled, 8.5 average. That is much harder; confirm. |
| D5  | Score display and bands. | **Label and number** ("Almost there · 8/10"), using upstream's bands: 0–6 Shaky, 7–9 Almost there, 10 Nailed it. |
| D6  | Delivery scoring: a complete but badly built answer is capped at 9. | **Adopt** after W1, gated on a `npm run qa` comparison on DeepSeek flash. That run makes live calls and needs your OK. |
| D7  | Multi-role (up to 3 roles). | **Stay single-role in this merge.** The placement test, plan, readiness and AI context all assume one role. |
| D8  | Navigation. Upstream replaces the Question Bank with a "Question Drills" hub. | **Keep our six-item sidebar** and fold the hub's behavior into Questions, Progress and AI Coach. |
| D9  | Study the Concepts from a question. | **Through the AI Coach handoff** (one pattern everywhere). |
| D10 | Close the live site: `WORKSPACE_PUBLIC_ACCESS=false` plus one shared login. | **Yes, soon.** Spend is capped now, but anyone can still use it. It's a production deploy, so it needs your go-ahead. |
| D11 | Coach source for `build:coach`. | Use `~/.codex/worktrees/6ef8/WSP - HTML`, and move a copy somewhere that won't be cleaned up. |
| **D12** | `~/Desktop/render-deploy-wsp` has uncommitted changes. [W5] | Commit or set aside that work first. |
| D13 | Upstream's "Hear the answer" voice. | **Later.** Live voice is off for interview audio. |

## Definition of done

- One question set (2,104) feeds the app, the placement test, plan validation, the Coach bundle and
  the standalone HTML.
- One frequency system (askTiers); `src/data/tiers/` is deleted.
- One scoring model, shared by drills and mocks: key points plus delivery, with the same bands and
  labels.
- Every upstream commit has landed or been retired (Appendix A), and the four WSO items have shipped.
- CI passes on the new baseline. Docs state the new counts and rules. Upstream is frozen (D1).

## Workstreams

Each step ships on its own branch and must pass before the next. Merging into
`career-workspace-release` needs an explicit yes each time; a push is a production deploy.

Every step finishes with:

- `npm run typecheck`, the focused tests named for the step, and `npm run build` (bundle gate);
- for UI steps, an in-app browser check of the named route at 320, 390 and 1440px, light and dark,
  keyboard, and 200% zoom.

At the end of each workstream, run the CI gates locally.

Status, checked on 2026-10-13 against Git history and the code:

- **Done:** W1.1–W1.4 (`5557a7c`; CI baseline `b621906`, since replaced by
  `src/data/manifest.json`); W2.1–W2.4 (`d37f47e`: `src/data/askTiers/` replaces the deleted
  `src/data/tiers/`; standalone rebuilt in `469937c`); W5.1 and W5.2 (`5557a7c`).
- **Partly done:** W6.1. `CLAUDE.md`, `README.md`, `docs/CURRENT_STATE.md` and `PRODUCT.md` state
  2,104 questions and askTiers; the content-lock rule is not reworded (D2) and `docs/ask-tiers/` is
  not imported.
- **Not started:** W0.2 (`render.yaml` still sets `WORKSPACE_PUBLIC_ACCESS` to `"true"`),
  W3.1–W3.7, W4.1–W4.2, W5.3, W6.2.
- **Not verified:** W0.1, W6.3.

### W0: Baseline and safety

| Step | Change | Verify |
| ---- | ------ | ------ |
| W0.1 | `npm ci`; record typecheck, test and bundle numbers at `dd9c0fc`, so later failures can be told apart from pre-existing ones. | Recorded counts |
| W0.2 | D10: `render.yaml` `WORKSPACE_PUBLIC_ACCESS: "false"`, with `WORKSPACE_USERNAME`/`WORKSPACE_PASSWORD` set in Render. Retires upstream `041cb78`. | `python3 -m unittest discover -s resume-builder -p 'test_*.py'`; the live URL asks for a login |

### W1: One question set (content)

| Step | Change | Files | Verify |
| ---- | ------ | ----- | ------ |
| W1.1 | Copy upstream `questions/`, `variants/`, `concepts/` verbatim. Trim the 63 extra "Watch out" tags. Add an invariant test: tags = scored key points, unique ids, known concepts. Move CI's I1 baseline (D2). | `src/data/{questions,variants,concepts}/`, `src/data/questionData.test.ts` or `focus.test.ts`, `CoachStart.test.tsx` (2020 → 2104), `.github/workflows/ci.yml` | `npm test -- --run src/data src/components/coach/CoachStart.test.tsx`. Lists don't change yet: new questions are untiered until W2 |
| W1.2 | Answer-side fields go in the lazy projection. `virtual:wsp-data/answers` carries `{a, framework?, coachTip?}`, and the eager `questions` projection drops `framework` and `coachTip`. Add `framework`/`coachTip` to `Question`, not to `QuestionInfo`. | `scripts/question-data.mjs`, `src/data/derived.d.ts`, `src/data/questions.ts`, `questionMeta.ts` | `questionData.test.ts`, `src/lib/drillAI.loading.test.ts`; `npm run build`: the initial gzip stays inside the gate |
| W1.3 | Classify the 84 new questions for the placement test (`placement-and-plan.md` §5, now `docs/CURRENT_STATE.md` "Content and data model"). Add an invariant: every number has exactly one entry; today a missing one is silently left out. | `src/data/placement/*.json`, `src/data/placement.test.ts` | `npm test -- --run src/data/placement.test.ts` |
| W1.4 | Regenerate: `WSP_COACH_SOURCE=<D11 path> npm run build:coach`, then `npm run build:single`. | `coach/`, `runtime/coach/src/data/*`, `WSP Interview Prep.html` | `runtime/coach/src/data/questions.json` has 2,104 rows; the CI runtime-manifest step passes |

### W2: One frequency system and readiness

| Step | Change | Files | Verify |
| ---- | ------ | ----- | ------ |
| W2.1 | Copy `askTiers/` and point the `tiers` projection at it. Fold upstream `asked.ts` (`askTierOf`, `inPrep`, `prepList`) into `relevance.ts` as the single owner. **In one change:** (a) rename `ListTier` to `always`/`usually`; (b) switch every consumer; (c) rename `'frequently'` → `'usually'` in the plan schema and server prompt together; (d) add a one-way `?tier=must-know/essential` alias in `routes.ts`; (e) delete `tiers/`. Consumers: `readiness`, `placement`, `plan`, `planSchema`, `server/plan.ts`, `mock`, `demo`, `forYou`, `nextStep`, `routes`, `YourList`, `QuestionBank`, `MockCoordinator`, `PlacementTest`, `ReportCard`, `MetaIcons`. | as listed, plus `scripts/question-data.mjs`, `derived.d.ts`, and a ported `asked.test.ts` (every question rated for all 6 roles) | `npm test -- --run src/data src/App.test.tsx src/components/mock`; update the always-asked count assertions (47 → 28); `/questions` and `/progress` with the demo student |
| W2.2 | Show the Asked filter on All questions too (`8fd22c1`). | `QuestionBank.tsx` (facet guard) | `FilterControls.test.tsx`, `src/navigation.test.tsx`; `/questions?topic=accounting` |
| W2.3 | Focused / Comprehensive depth (`079529c`) in the profile card. Comprehensive adds "Sometimes asked" to Your list. | `ProfileMenu.tsx`, `src/lib/role.ts`, `relevance.ts`, `questionMeta.ts` | `Sidebar.test.tsx`, `plan.test.ts`, `placement.test.ts` |
| W2.4 | Readiness on the new ratings (D4): upstream's top-level criteria under our level names. Export the 8.5 goal constant, which W3.7 also uses. Add "Concepts understood" with a hover note to the Progress topic rows. | `readiness.ts` (`NEEDS`, `measure`), `ReportCard.tsx` | `readiness.test.ts`, `demo.test.ts`, `ReportCard.test.tsx`; `/progress` demo student |

### W3: Practice feedback

| Step | Change | Files | Verify |
| ---- | ------ | ----- | ------ |
| W3.1 | Answer modules: framework steps and coaching tip under the ideal answer, read from the lazy answers data, rendered only when present, in DESIGN.md type and color. | `QuestionDetail.tsx` (beside `KeyPoints`) | `QuestionDetail.test.tsx`; `/questions/ACC-4` and a new question (LBO-179) |
| W3.2 | Score bands and labels (D5): ids `shaky`/`almost`/`nailed`, shown as "label · n/10". Map the old `?score=` ids. Align the tutor wording. | `questionMeta.ts` (`SCORE_BANDS`), `progress.ts` (`scoreLabel`), `QuestionRow.tsx`, `DrillPanel.tsx`, mock results, `routes.ts`, `nextStep.ts`, `server/session.ts` | `progress.test.ts`, `drill.test.ts`, `DrillPanel.ai.test.tsx`, `FilterControls.test.tsx`, `ReportCard.test.tsx` |
| W3.3 | Delivery scoring (D6). Server: the drill prompt judges structure against `framework`; the reply adds `delivery` + `delivery_note`. Client: a delivery fail caps the score at 9; each attempt stores `delivery`, and the result shows the note. **Schemas:** `framework` in `server/validation.ts`; `delivery` in `aiReplies.ts` (`drillAttemptReply`) and in the server reply schema; the `attempt` validator in `progress.ts`. | `server/drill.ts`, `server/validation.ts`, `src/data/aiReplies.ts`, `src/data/drill.ts` (`outOf10`), `activity.ts`, `progress.ts`, `src/lib/drillAI.ts`, `DrillPanel.tsx` | `server/deepseek.test.ts`, `server/boundaries.test.ts`, `drill.test.ts`, `progress.test.ts`, `node scripts/check-api.mjs`; then the `npm run qa` before/after (live calls, needs OK; add a "complete but rambling" persona to `qa/drill.qa.ts`) |
| W3.4 | One "last drill" area on the question page. It merges upstream `6386650` (latest band + what it missed, above Drill it again) with WSO item 2 (a collapsed "Past attempts (n)": date, score, wording, helped, takeaway, delivery). Attempts are stored already; the page doesn't read them today. | `QuestionDetail.tsx` (header) | `QuestionDetail.test.tsx` with 0, 1 and several attempts; `/questions/ACC-4` after a drill |
| W3.5 | Tutor rules (`c323de8`, `5cc3447`): give the full answer, or say where you are, on request; say "drill"; the hint goes in the placeholder. | `server/session.ts` (tutor prompt), `SessionView.tsx` | `SessionView.test.tsx`; `npm run qa` session agent (needs OK) |
| W3.6 | Study the Concepts before drilling (D9): the Coach handoff from the question page opens on this question's concepts and passes the last takeaway. | `QuestionDetail.tsx` (`openCoach`), `src/lib/coachContext.ts` | `src/lib/coachContext.test.ts`; `/questions/ACC-4` at 390 and 1440 |
| W3.7 | WSO item 1: a goal line on the score trend at the exported constant, plus "1.3 below 8.5 target" in the week description. | `ScoreTrend.tsx` | new `ScoreTrend.test.tsx`; `/progress` |

### W4: Mock interviews (`ef3eec1`, `ca13083`)

| Step | Change | Files | Verify |
| ---- | ------ | ----- | ------ |
| W4.1 | Coffee Chat and Resume Story formats as two catalog cards. Resume Story stays generic; resume-based questions remain an open product decision. Each card shows its last result. Add `format` to the `mock` validator and to the interview request schema. | `src/data/mock.ts`, `mockCatalog.ts`, `suggestions.ts`, `progress.ts` (`mockTitle`, `mock` validator), `server/validation.ts` | `mock.test.ts`, `MockInterviews.test.tsx`, `MockActivity.test.tsx`, `server/boundaries.test.ts` |
| W4.2 | More pressure: an answer clock with a cut-in on long answers, follow-ups once past the easy questions, delivery per answer (reusing W3.3), coordinator wording "shaky". | `InterviewRunner.tsx`, `src/lib/interviewAI.ts`, `server/interview.ts`, `aiReplies.ts` (`interviewAnswerReply`), `progress.ts` | `InterviewRunner.test.tsx`, `InterviewRunner.race.test.tsx`, `server/deepseek.test.ts`; `/mock-interviews/new`, voice and typed. There's no interview QA agent, so check by hand |

### W5: Recruiting edges (WSO items 3 and 4; needs D12)

Edits go to `~/Desktop/render-deploy-wsp`, then `npm run build:resume`. The bridge goes in
`resume-builder/embedded.mjs` / `ResumeBuilder.tsx`. W5.1 and W5.2 can run in parallel with W1–W4.

| Step | Change | Files | Verify |
| ---- | ------ | ----- | ------ |
| W5.1 | Application stage in a **sidecar key**, `wsp-resume-job-stages:v1` (a missing entry means Saved). Add stage counts and the stage on the CRM job line. "Set interview date" posts to the parent, which calls `saveGoals`. | `saved-jobs.mjs`, `app.js` (`renderSavedJobs`), `crm.mjs`, `ResumeBuilder.tsx` | new stage-store unit test; `resume-builder/check-navigation.mjs`; Progress shows the date |
| W5.2 | Outreach draft from a contact or due follow-up: template, Copy, `mailto:`, and a separate "Log as sent". Drafts live in `wsp-recruiting-crm-drafts:v1`. AI wording waits for an endpoint decision. | `crm.mjs` | new draft-store test; `resume-builder/check-navigation.mjs` |
| W5.3 | Firm brief in mock setup (after W4 and W5.1): a CRM firm or an Interviewing job becomes a `brief` snapshot on the mock setup. Only fit and Coffee Chat prompts read it. Add `brief` to the request schema and the `mock` validator. | `MockCoordinator.tsx`, `progress.ts`, `server/interview.ts`, `server/validation.ts` | `mock.test.ts`, `server/boundaries.test.ts`; brief shown in mock results |

### W6: Close out

| Step | Change |
| ---- | ------ |
| W6.1 | Docs: counts and rules in `PRODUCT.md`, `CLAUDE.md` (2,104 questions; `npm run qa` uses DeepSeek), `README.md`, `DATA_ARCHITECTURE.md` (tiers → askTiers), `placement-and-plan.md`, `PRODUCT_OVERVIEW.md` (the last three now merged into `docs/CURRENT_STATE.md`). Optionally import `docs/ask-tiers/` as the ratings' audit trail. |
| W6.2 | Final rebuild (`build`, `build:api`, `build:single`, `build:coach`), all CI gates locally, and one integrated pass on the demo student: placement test → plan → drill → mock → Progress. |
| W6.3 | Freeze upstream with a README pointer here (D1; its author's call). |

## Order and parallel work

```
W0 → W1 → W2 → W3.1–3.3 → W3.4 → W4 → W5.3 → W6
                 ↘ W3.5, W3.6, W3.7 (any time after W2.4)
W5.1, W5.2: in parallel with W1–W4, once D12 is settled
```

W1 and W2 are the backbone. Until the one question set and the one frequency system land, every
later step would be built twice.

## Appendix A: every upstream commit, mapped

88 commits, `f66b52b..b9fd8d7`.

| Destination | Upstream commits |
| ----------- | ---------------- |
| W1.1 content | `686a983` 84 questions · `09690fc` `b21c168` `f25b875` `6cdf3a2` frameworks and tips · `37893d0` review fixes · `0de9aef` answer fixes |
| W2.1 ratings | `c59d483` `e79b6d7` `989af27` `ffc8e96` `091f54b` `3da0c84` `f4202b7` `c5f9107` ratings · `4267087` lists read ratings |
| W2.2 | `8fd22c1` Asked filter |
| W2.3 | `079529c` Focused / Comprehensive |
| W2.4 | `221d2f0` `597499a` readiness criteria (names retired, D4) · `60f6cf7` `99fccd1` `650a37d` `1ce3100` concept meter and hover note |
| W3.1 | `8ba4270` answer modules · `416a544` tip text size |
| W3.2 | `d033135` score labels (bands from 8ba4270) |
| W3.3 | `33ed031` delivery scoring · `1a41f04` its plan |
| W3.4 | `6386650` `249f5b1` last-drill line |
| W3.5 | `c323de8` `5cc3447` tutor rules |
| W3.6 | `b9fd8d7` Study the Concepts in place |
| W4 | `ef3eec1` formats and pressure · `ca13083` last result on cards |
| D7 (deferred) | `4f6a856` up to three roles |
| W0.2 (retired: host-specific) | `041cb78` invite-only sign-in → gateway login |
| Retired: ours already does it | `a037bfe` "drill" wording · `5714ac7` typing opener · `e842886` `256fc36` breadcrumbs · `59bd64c` settings in profile card · `46b7244` topic switcher (topic pills) · `d10279d` `899f18a` Jump Back In (Coach pick-up list; Questions stays in the nav) · `2600753` Up Next (`nextStep`) · `bb05ecc` star placement |
| Retired: replaced by our surfaces (D8) | `9bd18f9` `4234642` `ce39613` Question Drills hub · `13f9c59` bank becomes All Questions · `617cf7b` Report Card page (Progress) |
| Retired: upstream reverted it | `861e6c0` session ratings (removed in 079529c) |
| Retired: visual styling (DESIGN.md governs) | `ea04e04` `05e8d5b` `2d94a3a` `f1e4f54` `6fcf355` `62497f6` `9bc8cfd` `f51fc48` `3deb1cc` `c727fa4` `b50d957` `0df2e49` `c828a77` `89da12d` `02232ac` `a0c22c5` `c08e331` `98a1642` `d85a6ba` `9f8ea0b` `d08854f` `ab5cd97` `156b628` `630adb4` `0a50751` `e6b90d8` `2f599fa` `a0b09c8` `bc984f6` `2d875ed` `707f2f5` `5a54bce` `fb80301` `fac3e7b` |
