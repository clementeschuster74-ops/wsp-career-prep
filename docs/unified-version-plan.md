# One version: merge plan (final)

Plan, 2026-10-16. It replaces the 2026-10-12 plan (`86a865c`; its Appendix A, mapping upstream
`f66b52b..b9fd8d7`, is in Git history). **Rule for this merge: Scott's version wins on features
and content; our version wins on UX flow and the design system.**

| Input                                          | State                                                                                                                                                  | Role                                      |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------- |
| **Ours:** `career-workspace-release`           | `9381912` (3 commits ahead of `origin`, unpushed). Render auto-deploys on push.                                                                        | **Target.** Everything lands here         |
| **Scott's:** `smccarthy-wsp/wsp-interview-app` | `main` = `c1e105b`, the build live on wsp-interview-app.vercel.app (Vercel Production, 2026-10-16). Readable only with the `cs4652-cl` GitHub account. | Features and content, re-implemented here |

There is no shared Git history, so nothing is `git merge`d: every feature is rebuilt in our UI.
Scott's superseded commits need no port; only the final behaviour at `c1e105b` matters.

## Status (2026-11-08)

Merged and live. `unified-merge` (last recorded at `b18b137`) is in the history of
`career-workspace-release` (checked: `b18b137` is an ancestor of `03e13f09`), which Render deploys
(`docs/CURRENT_STATE.md`, "Hosting"). No `unified-merge` branch remains. The tables below keep the
plan as written on 2026-10-16/17; where the code differs, an "As built" note says how.

- **Built:** M1 content (1,852 questions; the 252 merged ones remapped through
  `src/data/merged.json`), M2 ratings, bands and readiness, MP palette, MV voice fixes (the orb no
  longer hard-codes the blue gradient), M4 sealed drills (Core / Depth sets, sealed-drill
  addresses, hidden never-asked questions with "Show Them", multi-select filters), M5 Home, M6 mock
  formats and pressure, M7 badges and Brain Teasers, M8 History, the delivery scoring and "Past
  attempts" of M3, and the student model (N17).
- **Built differently:** the sidebar has eight items, not six (Home, Path, Questions, AI Coach,
  Resume Builder, Networking, Applications, Books; `src/data/nav.ts`). Your path is its own page
  at `/path` (`src/components/home/PathMap.tsx`), not `/home/path`, and Home's card is titled
  "Your next step". The Questions tabs are All questions, My questions, Sets, Paper LBO and Brain
  Teasers (`src/components/questions/QuestionBank.tsx`).
- **Not built:** the M4.2 Drills landing tab (category rows, Study by Topic, "Less common for",
  Extra Practice; old `list=drills` links open All questions, `src/lib/routes.ts`); Redo Shaky as a
  drill set (the set kinds are core, depth, lesson, starred, story, stories; Redo Shaky is only a
  path task line, `src/data/path.ts`); the firm brief in mock setup (M9.4).
- **Still open:** M0.3 / N10, closing the live site (`render.yaml` still sets
  `WORKSPACE_PUBLIC_ACCESS: 'true'`). Not rechecked here: live AI QA, the real-microphone and
  iPhone voice check (MV), and the sync routine with Scott (N11).

## Where the work happens (nothing existing is touched)

- **Branch `unified-merge`**, cut from `career-workspace-release` at `9381912`, is the new merged
  version. Every step below branches from it and merges back into it. `career-workspace-release`
  (the live Render site) and every other branch stay exactly as they are until you approve the
  final merge.
- **Remote `scott`** = `smccarthy-wsp/wsp-interview-app`, fetch only (its push URL is disabled).
  `scott/main` = `c1e105b` sits in this repo, so every upstream SHA in this plan opens with
  `git show`. Fetch with the `cs4652-cl` account:
  `git -c credential.helper= -c "http.extraheader=Authorization: basic $(printf 'x-access-token:%s' "$(gh auth token --user cs4652-cl)" | base64)" fetch scott`.
- **Nothing is pushed to Scott's repo.** Pushing a branch there is Scott's call (N11). Our own
  `origin` gets `unified-merge` only when you say so; it does not deploy (Render deploys
  `career-workspace-release` only).
- Why ours as the base, not Scott's: our UX, DeepSeek server, gateway, Coach, Resume Builder,
  standalone HTML and iPhone app all live here; his features are the smaller port.

## Facts the plan rests on (verified 2026-10-16 by scripts and code reading; nothing built or run)

**Content**

- Our 2,104 questions = upstream's **1,852 kept** (same id and number) **+ 252 merged** into 206 kept
  questions. Nothing new, renumbered or dropped without an alias. 103 merges cross category.
- Every wording survives: a merged question's text is a variant of the kept one, its number an
  alias. On kept questions upstream changed 5 answers and 8 key-point lists.
- Upstream resolves merges **by number only** (`aliases` + `questionByNumber`). Everything keyed by
  **id** (drills, stars, tags, notes, focus, sets, placement) is orphaned, upstream included. 82 of
  the 252 old ids no longer exist in upstream data, so the remap must be built from our released data.
- Ratings were redone for every role. IB always / usually / sometimes goes from 28 / 287 / 1,319 to
  63 / 146 / 124. A student's list changes: IB "Focused" 315 → 209, and 55 of the old list are now
  "never".
- Importing upstream `concepts/` brings back 62 of the 63 concept-tag defects we trimmed. Our
  placement labels need 252 stale keys deleted.
- The always-loaded question data shrinks about 17 KB gzipped, the lazy answers about 61 KB.

**Features** (upstream ids F01–F39 from the research inventory, mapped in Appendix A)

- New since our last plan: the five-stage Home path with Up next, Technical + Behavioral readiness,
  Profile (statistics, Weak Spots, mock history), achievements with a toast, Brain Teasers (Group It,
  Order Up), Core / Depth sets and sealed drills, the Concepts Understood rule, the three-mock pass
  rule, hidden not-asked questions, chip counts, one Recent list.
- **Still unported from before `b9fd8d7`:** score bands, delivery scoring, answer modules, the
  last-drill line, tutor rules, Coffee Chat and Resume Story, the answer clock and follow-ups.
- Upstream removed Focused / Comprehensive and the dark theme. We have both.
- Upstream bug not to copy: Difficulty and Score filters keep only the first option
  (`readQuestionView` → `pick` → `slice(0,1)`).

**Server**

- Upstream's AI is Anthropic (`server/claude.ts`); ours is DeepSeek only (binding). Only prompt text
  and reply shapes port. One prompt line changed since `b9fd8d7` (Superday is 4 rounds of 6).
- Our strict request validator returns 400 on unknown fields, so `framework`, `format`, `long` and
  `delivery` need `server/validation.ts`, `src/data/aiReplies.ts` and prompts changed in one commit.
- Upstream gates its site with per-person access codes; ours is public
  (`render.yaml` `WORKSPACE_PUBLIC_ACCESS: 'true'`).

**Our infrastructure every step must respect**

- The progress store (`src/data/progress.ts`) **drops unknown top-level fields** on read: badges,
  games and active days need validators first, or they are erased on the next load.
- Bundle gate (`scripts/check-bundle.mjs`): new screens (Home path, achievements, games) load lazily.
- Content lock: `src/data/manifest.json` changes only in a reviewed content commit
  (`node scripts/question-hashes.mjs --write`).
- Downstream of content: placement labels, `build:coach` (`WSP_COACH_SOURCE`), `package-runtime`,
  `build:single`.
- Saved attempts are capped at 6 per question (`KEEP_ATTEMPTS`), notes at 2,000 characters
  (`LIMITS.note`). Attempt `points[i]` credits the concept at the same position (`focus.ts`).
- UX rules: fixed six-item sidebar that never scrolls, one `AIComposer` everywhere, Highlighter Rule,
  flat at rest, no boxed icons, one action per intent, twin themes, never "WSP" in visible text.

## Decisions

Decided by you on 2026-10-16 or 2026-10-17 (D), or adopted by default from the recommendation (R; say if not).

| #   | Decision                        | Outcome                                                                                                                                                                                                                                                                                                                                                                                                  |
| --- | ------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| N1  | Navigation (D)                  | **Keep our fixed six-item sidebar.** Progress becomes Home (`/home`, `/progress` kept as an alias) and holds Profile's parts; achievements behind "View all". Brain Teasers is a tab in Questions (R). **As built:** eight items (adds Path and Applications). |
| N2  | Home: path vs our plan (D: mix) | **Mix the two.** From Scott: the five-stage path, Up next, the practice-streak **week calendar with dated day tiles and his flame icon**, Jump Back In, where-you-stand. From ours: Welcome, Your level, Score trend, By topic, data controls (Weak Spots is Scott's, with Learn / Test Yourself). **Our year heatmap (Practice grid) is removed.** Our AI week plan stays and schedules the path (N14). |
| N3  | Readiness wording (D)           | **Intern → Managing Director stays** as the level on Home. Scott's rule (Technical + Behavioral milestones, five stages) decides it underneath; no "Ready / Not ready yet" copy.                                                                                                                                                                                                                         |
| N4  | 1,852-question set (R)          | Adopt, with the id remap and migration in M1. Ratings are agent-written; log that in `TIER_REVIEW.md`.                                                                                                                                                                                                                                                                                                   |
| N5  | Focused / Comprehensive (D)     | **Removed.** The prep is always + often asked; rarely asked is extra practice.                                                                                                                                                                                                                                                                                                                           |
| N6  | Theme and palette (D)           | **Keep dark mode. Make the whole app less green**, moving toward Scott's palette without copying it (MP).                                                                                                                                                                                                                                                                                                |
| N7  | Score display (D)               | **Scott's bands, no numbers:** Shaky / Almost There / Nailed It (and Not Drilled). Asked labels: Always / Often / Rarely asked. A mock's average is the one number left, as in Scott's.                                                                                                                                                                                                                  |
| N8  | Merging a student's records (R) | Attempts merge in time order (newest sets the band); notes are joined, with the old number as a heading.                                                                                                                                                                                                                                                                                                 |
| N9  | Brain Teasers content (R)       | Ship Scott's 5 Group It puzzles; log "about 365 needed" (his TODO 6).                                                                                                                                                                                                                                                                                                                                    |
| N10 | Close the live site (R)         | Yes, shared sign-in first, per-person codes later (M0.3). Production change: needs your go-ahead when it runs.                                                                                                                                                                                                                                                                                           |
| N11 | One version afterwards (R)      | This repo; freeze at `c1e105b`; weekly review of Scott's new commits via `git fetch scott`. Agree it with Scott.                                                                                                                                                                                                                                                                                         |
| N12 | Who picks the next step (D)     | **The AI keeps picking it** (`/api/plan/next`, DeepSeek), now from the current stage's unfinished path items; Scott's rule (first unfinished item) is the fallback with no key or a failed reply.                                                                                                                                                                                                        |
| N14 | The AI study plan (D)           | **Kept; it is crucial.** The path says what readiness takes; the AI week plan schedules it toward the interview date. The plan stays the seed of the later student model (Later, below).                                                                                                                                                                                                                 |
| N13 | Voice (D)                       | **Fix the glitches and polish it; the orb takes the new palette** (MV).                                                                                                                                                                                                                                                                                                                                  |
| N15 | Home layout (D, 2026-10-17)     | **A one-screen dashboard, not path-first** ("a screen that without sliding you can see everything"): streak, this week, your level and achievements across the top, then Up next, four numbers and the path as a strip; weak spots, mocks, trend and topics below. Stages and checklists move to Your path (`/home/path`). Supersedes N2's order. **As built:** Your path is the Path page, `/path`, with its own sidebar item. |
| N16 | Design rules (D, 2026-10-17)    | Prep Cyan is the brand, green only for progress marks; no skeleton loaders; a question card keeps one fixed frame in every state; one icon per concept; repeat patterns; dense layouts; rounded rows; bands, not numbers (a mock's average excepted). Written as rules in `DESIGN.md`.                                                                                                                   |
| N17 | Student model (R)               | One compact picture of the student (bands, counts, dates, never scores), built in the browser and sent with every AI turn, the Coach's context included. It tailors replies only. No server store or accounts. The first step of "Later" below.                                                                                                                                                          |
| N18 | Study tutor offline (R)         | No canned stock replies: when the AI can't be reached the tutor says so.                                                                                                                                                                                                                                                                                                                                 |

## Workstreams

Each step ships on its own branch off `unified-merge` and must pass before the next. **Merging a
step into `unified-merge` needs an explicit yes; `unified-merge` goes into
`career-workspace-release` (a production deploy) only once, at M9, with your yes.** Exception: **M1 ships as one branch and one merge** (M1.1 alone fails the content-lock
check, and shipping it before M1.3 hides history in production). M0.3 runs alongside, not in
front: it only has to land before M3.3. Every step finishes with `npm run typecheck`, the focused tests named for it and
`npm run build` (bundle gate). UI steps add an in-app browser check of the named route at 320, 390
and 1440 px, light and dark, keyboard and 200% zoom. Each workstream ends with `npm run check` and an
independent adversarial review.

### M0: Baseline and safety

| Step | What                                                                                                                                                                                                                                           | Done when                                                                                                                                                                       |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| M0.1 | Push or set aside the 3 unpushed release commits (needs OK), so the merge starts from what is live.                                                                                                                                            | `origin/career-workspace-release` = local                                                                                                                                       |
| M0.2 | Record the baseline: `npm ci`, `npm run check` counts, bundle sizes.                                                                                                                                                                           | Numbers in this doc, so later failures are told apart from old ones                                                                                                             |
| M0.3 | N10, in two parts. (a) Now: `WORKSPACE_PUBLIC_ACCESS: 'false'` with the gateway's existing shared Basic auth (`WORKSPACE_USERNAME`/`PASSWORD`, `server.py`). (b) Later, if wanted: per-person access codes, as new gateway work. Both need OK. | Gateway unittest; live URL asks for a sign-in; `/healthz` stays open; the Coach and Resume Builder frames, the manifest and the iPhone Home Screen app still load after sign-in |

**M0.2 baseline, recorded 2026-10-16** on `unified-merge` at `371bbe8` (code = `9381912`), macOS,
Node 22.23.1, after `npm ci`. Every `scripts/check.sh` step was run, continuing past failures.

| Step                                                     | Result                                                                                                                                                                                                                                                                                                                                                                                                                          |
| -------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| typecheck, lint, format                                  | Pass                                                                                                                                                                                                                                                                                                                                                                                                                            |
| vitest                                                   | Pass: 62 files, 349 tests, 2 skipped (176 s)                                                                                                                                                                                                                                                                                                                                                                                    |
| build + bundle gate                                      | Pass: initial JS 250,454 B gzip (limit 957,554); **all JS 1,162,067 B (limit 1,209,335: 47 KB of headroom)**                                                                                                                                                                                                                                                                                                                    |
| build:api, build:single                                  | Pass; `WSP Interview Prep.html` is 4,521,238 bytes                                                                                                                                                                                                                                                                                                                                                                              |
| runtime manifest, check-api, question hashes, whitespace | Pass                                                                                                                                                                                                                                                                                                                                                                                                                            |
| Coach guards (provider, native search, student context)  | Pass                                                                                                                                                                                                                                                                                                                                                                                                                            |
| npm audit (root, Resume runtime)                         | Pass                                                                                                                                                                                                                                                                                                                                                                                                                            |
| Resume runtime offline tests                             | Pass: 16 tests, on Python 3.12 with `runtime/resume/requirements.txt` (as CI). Fails on the Mac's default Python 3.14 only because those packages aren't installed there.                                                                                                                                                                                                                                                       |
| Gateway unittest (98)                                    | **1 error on macOS only:** `test_asset_burst_is_queued_before_accepting`. The stock-server half of the test expects a full listen backlog to time out; macOS resets the connection instead (Linux, where CI runs, times out). CI passed on `73415ee`, and the 3 unpushed commits don't touch the gateway. On Python 3.14 a second test (`test_unbounded_length_and_deep_json_are_client_errors`) also fails; it passes on 3.12. |

What this means for the merge:

- **Run local checks on Python 3.12** (`~/.local/share/uv/python/cpython-3.12-macos-aarch64-none`, venv with
  `runtime/resume/requirements.txt`), and treat `test_asset_burst_is_queued_before_accepting` as a known macOS
  failure; CI on Linux is the authority for it.
- **The all-JS budget is the tight one:** 47 KB gzip of headroom before the gate fails. Brain Teasers, achievements and
  the Home path must fit inside it or the baseline must be raised in a reviewed commit with the measured cost.

### M1: One question set (content and saved progress)

| Step | What                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | Files                                                                        | Check                                                                                                                                          |
| ---- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| M1.1 | Copy upstream `questions/`, `variants/`, `concepts/`, `askTiers/` verbatim; re-trim the 62 extra tags (keep the 5 real fourth tags: EV-56, FM-5, FM-53, MA-56, VAL-217); delete the 252 merged placement keys, carrying a merged question's quick label to its kept question where the kept one has none (6 cases). Import `docs/ask-tiers/` as the audit trail.                                                                                                                                                                                                                                      | `src/data/*`, `docs/ask-tiers/`                                              | `questionData`, `placement`, `relevance` tests at 1,852 / 63 / 146                                                                             |
| M1.2 | `src/data/merged.json`: `{ids, numbers}`, 252 each, generated by a committed script from the 2,104 release. Cumulative; a key is never a live id.                                                                                                                                                                                                                                                                                                                                                                                                                                                     | `scripts/merged-map.mjs`, `src/data/merged.json`                             | Invariants: keys never live, values always live; every 2,104-era number resolves; each alias once                                              |
| M1.3 | Migration inside `read()`: re-key drills (merge attempts deduped by `at`, newest 6 kept under `KEEP_ATTEMPTS`, newest sets the band, union `asked`, tag moved attempts `from`), union stars, later focus, kept tag, joined notes trimmed with a visible "…" at the 2,000 limit (N8); map `sets`, `placement`, `log`, plan numbers. Also tag `stale` the existing attempts on the 8 kept questions whose key points or tags changed. Write `v: 2`. Backup of the raw v1: download prompt in the export menu rather than a second localStorage copy, so the quota never flips the store to memory-only. | `progress.ts`, `focus.ts` (concept credit skips `from` and `stale` attempts) | Storage test: a v1 store with merged ids loads with history on the kept id, idempotent, stale-tab write heals; backup export/import round-trip |
| M1.4 | Labels (N7: Often / Rarely asked); update count assertions and the two tests that name merged numbers (ACC-111, VAL-2).                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | `questionMeta.ts`, tests                                                     | `npm test -- --run src/data src/App.test.tsx`                                                                                                  |
| M1.5 | Reviewed content commit: `question-hashes.mjs --write`, `build:coach` (1,852 rows, 253 aliases), `node scripts/package-runtime.mjs`, `build:single`.                                                                                                                                                                                                                                                                                                                                                                                                                                                  | `manifest.json`, `coach/`, `runtime/`                                        | CI hash and runtime-manifest steps pass                                                                                                        |

**M1 as built (branch `m1-content`, 2026-10-17)**, where it differs from the steps above:

- Placement: the 6 kept questions whose merged twin was a quick item (ACC-31, EV-21, BT-39,
  IND-21, ACC-34, MKT-160) keep their own `quick: false` label; their own classification wins.
- No `stale` tag: 7 of the 8 questions whose key points changed only appended points, so old
  attempts still line up. On MA-50 an old attempt's third point now credits
  `ma-nwc-peg-mechanics`, a sibling of the concept it tested. Accepted.
- No raw v1 copy: old code reads the v2 store, so a rollback keeps working. The migration drops
  only a merged question's tag when the kept one has its own, attempts beyond the newest six, and
  joins notes. Students can still export a backup from Progress.
- Six concepts are now tested by no question (`beh-weigh-stakes`, `ind-cyclical-pe`,
  `lbo-returns-attribution`, `ma-negative-goodwill`, `ma-earnout-rationale`, `mkt-duration-uses`);
  study sessions still teach them. Logged for the content review.
- A placement test in progress across the deploy that held both a merged question and its kept
  one shows 49 items. Accepted.

### M2: Prep model and readiness

| Step | What                                                                                                                                                                                    | Upstream                     | Check                                                                     |
| ---- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------- | ------------------------------------------------------------------------- |
| M2.0 | Score bands first (moved from M3): `bandOf` and N7 labels, since readiness, behavioral milestones, the pass rule and the path all read them.                                            | `d033135`, `questionMeta.ts` | `questionMeta`, `progress`, `drill`, `FilterControls`, `ReportCard` tests |
| M2.1 | N5: remove Focused / Comprehensive; port upstream `prepTierOf` (`src/data/asked.ts`) into `relevance.ts`, the single owner, as the prep everywhere (lists, placement, Coach context).   | F06 (`ff3f40d`)              | `relevance.test`, `Sidebar.test`; new cases for the profile sheet         |
| M2.2 | Concepts Understood: a concept counts once hit in a drill or marked understood in a session; the latest evidence wins.                                                                  | F29                          | ported `focus.test` + a `from` case                                       |
| M2.3 | Readiness: Technical (Locked In bar) + Behavioral milestones (`behavioral.ts`: Your Story, four stories, signature piece per role); Behavioral leaves Technical. Level names stay (N3). | F11, F12                     | `readiness`, `behavioral`, `demo` tests                                   |
| M2.4 | Mock pass rule (finished, ≥4 answers, ≥75% Almost There, no always-asked Shaky); three kinds; Superday 4 × 6 in prompt and catalog.                                                     | F37                          | `mock.test`, `server/deepseek.test`                                       |

### M3: Practice feedback (carried over, never ported)

| Step | What                                                                                                                                                                                          | Upstream             | Check                                                                                                |
| ---- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------- | ---------------------------------------------------------------------------------------------------- |
| M3.1 | Answer modules: framework steps and coaching tip under the ideal answer, from the lazy answers data. Behavioral answers read "How to answer".                                                 | `8ba4270`, F35       | `QuestionDetail.test`; `/questions/ACC-4`, a behavioral question                                     |
| M3.2 | Bands everywhere a score still shows as a number (after M2.0); map old `?score=` ids in `routes.ts`.                                                                                          | `d033135`            | `navigation.test`, `QuestionRow` render                                                              |
| M3.3 | Delivery scoring on DeepSeek: `framework` in the request, `delivery` + `delivery_note` in the reply, a fail caps at 9. Validator, reply schema, prompt and `attempt` validator in one commit. | `33ed031`            | `server/boundaries`, `deepseek`, `drill.test`; then `npm run qa` before/after (live calls, needs OK) |
| M3.4 | Last-drill line plus collapsed "Past attempts (n)" on the question page.                                                                                                                      | `6386650`            | `QuestionDetail.test` with 0, 1, several attempts                                                    |
| M3.5 | Tutor rules: the full answer or where you are on request; say "drill"; hint in the placeholder.                                                                                               | `c323de8`, `5cc3447` | `SessionView.test`; `npm run qa` session agent (needs OK)                                            |

### MP: Palette, less green (before any UI step)

Today every neutral is green-tinted and Bankers' Green carries most accents. Scott's neutrals are
cool blue-grey, with cyan for study and coral for always-asked. Move toward his, keep our contrast.

| Step | What                                                                                                                                                                                                                                                                                                                                   | Check                                                                                             |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| MP.1 | Neutrals to cool grey in light and dark: `--color-page` `#fafbfa` → about `#f6f8f9`, `--color-sidebar` `#f1f4f2` → white with a `#e8ebee` border, borders, rows, tabs and the dark page `#101614` → about `#0f1216`. Muted text stays at our darker values (Scott's `#99a1a8` fails AA on white).                                      | `scripts/check-contrast` or an equivalent token check: body text ≥ 4.5:1, UI ≥ 3:1, both themes **As built:** page `#f6f8f9` / dark `#0f1216` in `src/index.css`; no `check-contrast` script (see `scripts/check-dark-text.mjs`). |
| MP.2 | Green only where it means progress (the Highlighter Rule, narrowed): Nailed It, Mastered, done checks, Your level. Selection, current tab, focus ring, links and meters move to Scott's cyan family (`#0b8ecc`, darkened where it fails contrast). Always-asked takes his coral flame. Lime is a fill under dark ink only, never text. | Before/after screenshots of Home, Questions, a drill, AI Coach at 390 and 1440 px, light and dark |
| MP.3 | `DESIGN.md` tokens and rules rewritten to match; the Resume Builder frame and Coach bundle get the same tokens (theme posted to frames).                                                                                                                                                                                               | Resume Builder and AI Coach pages in both themes                                                  |

### MV: Voice, fixed and polished

| Step | What                                                                                                                                                                                                                                                                                               | Check                                                                      |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| MV.1 | Reproduce and list the glitches with you on a real mic: connect, listening / thinking / speaking switches (`liveVoice.ts` `orbState`), mute, interrupting the coach, ending, errors, iPhone. Each becomes a failing test in `liveVoice.test.ts` where it can be. Live GPT-Live calls need your OK. | Written glitch list with the steps to reproduce                            |
| MV.2 | Fix them in `liveVoice.ts`, `waveform.ts`, `VoiceView.tsx`: no flicker between states, a clear connecting state, smooth level animation, clean end.                                                                                                                                                | Regression tests pass; the same steps on desktop and iPhone show no glitch |
| MV.3 | The orb takes the palette: `Orb.css` hard-codes a royal-blue gradient (`#2a55e0` → `#cfdcfd`); move it to tokens from MP (cyan family, a dark-theme variant), shared by AI Coach, drills, mocks and Resume Coach. Reduced motion keeps a still orb.                                                | AI Coach voice and Resume Coach voice in both themes, reduced motion on    |

### M4: Drills inside our Questions screen

| Step | What                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              | Upstream     | Check                                                                                         |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------ | --------------------------------------------------------------------------------------------- |
| M4.1 | Port `drillOrder.ts` (Core = always, Depth = often, Redo Shaky, ordered and less-common topics, start where you left off) as data, with its tests.                                                                                                                                                                                                                                                                                                                                                | F27, F28     | new `drillOrder.test.ts` (upstream has none), plus the matching upstream `App.test.tsx` cases **As built:** no Redo Shaky set kind; Core and Depth are built. |
| M4.2 | Questions gets a **Drills** landing tab: a row per category with Core / Depth drilled, then the category's Core, Depth and Redo Shaky as one action each, and Study by Topic rows (Concepts Understood meter; Study opens the AI Coach session, D9), with Drill These Questions and Extra Practice in the row's one overflow menu, and "Less common for [role] (n)" folded at the end. The AI Coach study session header gets Drill N Questions. In our components and tokens, without gradients. | F26–F28, F30 | `/questions?list=drills` at 320/390/1440, light and dark **As built:** not built; Questions has no Drills tab. |
| M4.3 | Sealed drills in our `QuestionDetail`: one back link to where you came from, the set name, contents limited to the set, frozen order (`run:<url>` in sessionStorage), Finish with a summary. Starred Questions as a sealed drill.                                                                                                                                                                                                                                                                 | F32, F18     | `QuestionDetail.test`; a drill from Home and from Drills                                      |
| M4.4 | All questions: hide questions never asked for the role with Show Them; chip counts follow filters; options within a group add up (without upstream's bug).                                                                                                                                                                                                                                                                                                                                        | F10, F33     | `FilterControls`, `navigation` tests                                                          |

### M5: Home (Progress becomes Home)

| Step  | What                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            | Upstream                | Check                                                                                                                                                       |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| M5.1  | N1: rename the destination to Home at `/home` (aliases `/progress`, `/report-card`); Welcome gate unchanged.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | F01 (destinations only) | `navigation.test`, `App.test`                                                                                                                               |
| M5.2  | The five-stage path with checklists, short statuses and per-item task lines (`path.ts`, `steps.ts` `Item.task`). The AI week plan stays (N14) and is rebuilt on the path: `server/plan.ts` and `planSchema.ts` plan path items (Core / Depth sets, behavioral milestones, mocks) into weeks before the interview date, with the rule-based fallback doing the same. Up next stays AI-picked (N12), constrained to the current stage, with Scott's rule as fallback. The placement test sets where the path starts: it reads the prep (M2.1), leaves Behavioral out of Technical, and feeds the plan. Home shows the plan's current week beside the path; the plan dialog stays. | F13, F14                | `path.test`, `plan.test`, `planSchema` cases, `placement.test`, `server/deepseek.test` (plan schema); `/home` with the demo student, with and without a key **As built:** `Item.task` is in `src/data/path.ts` (there is no `steps.ts`); the path is the Path page. |
| M5.2b | Plan compatibility: `progress.plan` from before the merge still loads (old week items are mapped through `merged.json` and shown until the student rebuilds); a "Plan out of date" line offers a rebuild after M1's ratings change. The Resume Builder interview date still triggers a replan; `coachContext.ts` keeps sending `studyPlan` to the Coach.                                                                                                                                                                                                                                                                                                                        | —                       | `plan.test` with a v1 plan; Resume Builder date change reaches Home and the plan                                                                            |
| M5.3  | Where-you-stand (level name + stages done), practice streak as Scott's week calendar (last seven days as dated tiles) with his flame icon (grey at 0) and Best (port `streaks`, which Profile also reads), derived from our `activity.ts` practice days, so existing students keep their streak (no new store unless games need it), Jump Back In for sets and sessions.                                                                                                                                                                                                                                                                                                        | F15, F16, F17           | `activity.test`; `/home` at 320/390/1440                                                                                                                    |
| M5.4  | Profile section on Home: four statistics, Weak Spots (Learn / Test Yourself), mock history. Removed in the same change: Your level panel's old gauges, MockSummary and ReportCard WeakSpots; and our year heatmap (`Practice.tsx` grid), replaced by the week calendar; kept: Welcome, Your level (Intern → Managing Director), ScoreTrend, By topic, ProgressMenu (export, import, reset).                                                                                                                                                                                                                                                                                     | F19–F21                 | `ReportCard` → `Home` tests                                                                                                                                 |

### M6: Mock interviews (carried over)

| Step | What                                                                                                                                          | Upstream             | Check                                                     |
| ---- | --------------------------------------------------------------------------------------------------------------------------------------------- | -------------------- | --------------------------------------------------------- |
| M6.1 | Coffee Chat and Resume Story cards; `format` in the request schema and the `mock` validator; each card shows its last result and pass status. | `ef3eec1`, `ca13083` | `mock`, `MockInterviews`, `server/boundaries` tests       |
| M6.2 | Pressure: answer clock with a cut-in, follow-ups past the easy questions, delivery per answer (M3.3).                                         | `ef3eec1`            | `InterviewRunner` and race tests; voice and typed by hand |

### M7: Achievements and Brain Teasers

| Step | What                                                                                                                                                                                                                                                                 | Upstream | Check                                                                                                |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ---------------------------------------------------------------------------------------------------- |
| M7.1 | `badges` store (validator first, included in backups), earned from saved progress, the toast (badge check behind a deferred import so `badges.ts`, readiness and games stay out of the entry chunk), "View all" achievements, in our flat style (no framed emblems). | F22      | ported `badges.test`; backup round-trip; bundle gate                                                 |
| M7.2 | Brain Teasers tab in Questions: Group It and Order Up, the week view and archive, `games` store (validator first), streak and badge credit. Lazy-loaded. Input uses our components, not a second composer.                                                           | F24, F25 | new `games.test.ts` (upstream has none): day pick, first result wins, week lock; bundle gate; 320 px |

### M8: Sidebar History

M8.1: History gains drill sets (reopen where they pick up) next to chats, sessions and mocks, keeping
the fit-to-room rows and flyouts (F02). Check: `Sidebar.test`; sidebar never scrolls at 390 and 1440 px.

### M9: Close out

| Step | What                                                                                                                                                                                                                   |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| M9.1 | Docs: `PRODUCT.md`, `CLAUDE.md`, `README.md`, `docs/CURRENT_STATE.md`, `DESIGN.md` (counts, rules, Home). Fix the doc drift the research found (boxed CoachStart icons, "Claude" in `MockCoordinator.tsx`).            |
| M9.2 | Final rebuild (`build`, `build:api`, `build:single`, `build:coach`), `npm run check`, one integrated pass with the demo student: placement → Home path → Core drill → mock → Home, desktop and iPhone Home Screen app. |
| M9.3 | N11: agree the one version with Scott; record the sync routine for his later commits.                                                                                                                                  |
| M9.4 | WSO item left from the old plan: firm brief in mock setup (old W5.3), after M6. **As built:** not built. |

## Later (not in this merge): an AI that knows the student

The goal after this merge: one AI with a constant representation of each student (attempts, concept
evidence, bands, mocks, plan, resume and target firms) that tailors which questions come up more
often and recommends courses. This merge must not block it. **First step built (N17):** the student
model (`src/data/learner.ts`, `server/learner.ts`) is built in the browser from saved progress and
sent with every AI turn. It tailors replies and never changes scoring or question order. Still to
do: use it to weight which questions come up and to recommend courses. Guardrails for that work:

- keep every signal it needs in the validated progress store (attempts with `delivery`, concept
  evidence, mock answers, the plan), keyed by stable question ids through `merged.json`;
- keep one owner for "what to practise next" (`/api/plan/next` and the plan), which now already
  reads the student model, so later work changes its inputs, not its callers;
- question order inside sealed drills stays a pure function (`drillOrder.ts`), so a later weighting
  can be passed in.

Where the student model lives (browser only today, or a server store with sign-in) is the first
decision of the rest of that work; per-person sign-in (M0.3 b) is its prerequisite.

## Order

```
M0 → M1 → M2 → MP → M3 → M4 → M5 → M8 → M9
                   ↘ MV (any time after MP)
                         ↘ M6 (after M3.3)
                               ↘ M7 (after M5.3)
```

M1 and M2 are the backbone: every list, meter and readiness number reads them. M3 and M6 change AI
calls, so their QA runs need your OK.

## Risks

| Risk                                                                                        | Mitigation                                      | Check                       |
| ------------------------------------------------------------------------------------------- | ----------------------------------------------- | --------------------------- |
| History hidden on 252 merged questions                                                      | M1.2 remap + M1.3 migration                     | storage test                |
| Moved attempts credit the wrong concepts (190 of 252 differ, plus 8 kept questions changed) | `from` tag; concept credit skips them           | `focus.test`                |
| Lists, readiness and plans swing with the new ratings                                       | N2/N3 decided before M1 ships; release note     | updated `relevance.test`    |
| AI requests rejected (400) after client changes                                             | validator, schema and prompt in one commit      | boundary and http tests     |
| New stores erased by our validator                                                          | validators land before the feature              | round-trip tests            |
| Bundle gate                                                                                 | lazy routes for Home path, achievements, games  | `npm run build`             |
| Scott keeps committing                                                                      | freeze at `c1e105b`; cumulative remap; N11 sync | invariants M1.2             |
| Live site public while AI cost grows                                                        | M0.3 before M3.3                                | live URL asks for a sign-in |

## Retired (not ported)

Scott's navigation structure and sidebar styling, colours, gradients, framed emblems, 8 px corners
and other style-only commits (41); dark theme off; Vercel `middleware.ts` and `server/access.ts` (the
idea moves to the gateway in M0.3); `server/claude.ts` and the Anthropic SDK; the Difficulty/Score
first-option-only filter bug; superseded iterations (Welcome / Welcome back, Do This Next, rings,
stacked meters, two accordions).

## Definition of done

- One question set (1,852, all 2,104 old numbers resolving) feeds the app, placement, the Coach
  bundle and the standalone HTML; no student loses history (storage test).
- One prep (always + often), one readiness (Technical + Behavioral under our level names), one path,
  one scoring model (key points + delivery, Scott's bands, no numbers) for drills and mocks.
- The palette is less green in both themes and passes contrast; voice has no known glitch and the orb
  uses the palette.
- Every feature in Appendix A has landed or is listed as retired, inside our UX rules.
- Our own features still work: placement test, AI Coach and its bundle, Resume Builder and CRM (interview
  date → Home), notes, Mastered / Starred / Weak marks, My questions, study sets, Paper LBO, ⌘K
  search, Pinned / History, voice, the demo student, standalone HTML, the iPhone Home Screen app, and
  backup export / import with every new field (round-trip test).
- `npm run check` passes; the integrated pass is recorded; docs state the new counts and rules.

## Appendix A: upstream features → steps

| Upstream feature                                            | Step                 |
| ----------------------------------------------------------- | -------------------- |
| F01 nav (destinations only)                                 | M5.1, M7.2           |
| F02 Recent                                                  | M8.1                 |
| F04 one role at a time                                      | done (D7)            |
| F05 dark theme off                                          | retired (N6)         |
| F06 Focused / Comprehensive removed                         | M2.1                 |
| F07 tier labels                                             | M1.4                 |
| F08 dedupe and aliases, F09 retag                           | M1.1–M1.3            |
| F10 hidden not-asked questions                              | M4.4                 |
| F11 readiness, F12 behavioral milestones                    | M2.3                 |
| F13 path, F14 Up next (with our AI plan kept)               | M5.2, M5.2b          |
| F15 where you stand, F16 streak, F17 Jump Back In           | M5.3                 |
| F18 Starred drill                                           | M4.3                 |
| F19 Profile, F20 Weak Spots, F21 mock history               | M5.4                 |
| F22 achievements, F23 emblems (style)                       | M7.1                 |
| F24 Group It and Order Up, F25 week archive                 | M7.2                 |
| F26 hub tiles, F27 Core / Depth / Redo Shaky, F28 topics    | M4.1, M4.2           |
| F29 Concepts Understood                                     | M2.2                 |
| F30 category header                                         | M4.2                 |
| F31 place + filters, F32 sealed drills                      | M4.3                 |
| F33 chip counts, multi-select                               | M4.4                 |
| F34 question page bar (Close Drill, counter opens contents) | M4.3                 |
| F35 behavioral How to answer                                | M3.1                 |
| F36 study session links                                     | M4.2 (via AI Coach)  |
| F37 three mocks to pass, Superday 4 × 6                     | M2.4, M6.1           |
| F38 log out, auth gate                                      | M0.3 (gateway)       |
| F39 demo student                                            | updated in each step |
| Pre-`b9fd8d7`: bands, delivery, modules, last drill, tutor  | M2.0, M3.1–M3.5      |
| Pre-`b9fd8d7`: Coffee Chat, Resume Story, clock, follow-ups | M6.1, M6.2           |
