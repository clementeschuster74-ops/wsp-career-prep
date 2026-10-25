# Questions surface: behavioral spec for the SwiftUI port (phase 1)

Source of truth: the React web app on branch `apple-native`. All paths are relative to the repo root. Every `file:line` ref points to the code read for this spec. This document is meant to replace reading the React code for the Questions surface. The drill itself (DrillPanel) is phase 2 and is only named here.

Product name in all visible copy: "Wall Street Prep" (never the abbreviation).

Conventions used below:
- "id" = a question's internal id (bank: `acc-advanced-001`; own: `my-3`). All progress maps are keyed by **id**, never by number.
- "number" = the permanent public reference (`ACC-60`, `MY-3`), used in URLs, the UI, the Coach and reports.
- Copy in `code quotes` is exact, including curly quotes (’ “ ”), the ellipsis character (…) and en dash (–).

---

## 0. Feature inventory (parity checklist)

Every row must have a native home. "Hidden" means present in code but switched off on the web; keep it trackable.

| # | Feature / state | Web source |
|---|---|---|
| F1 | Page header "Questions" + role picker ("Preparing for" + Role select) | QuestionBank.tsx:586-595, RolePicker.tsx:7-31 |
| F2 | Depth setting (Focused / Comprehensive), lives in profile menu, drives tiers | role.ts:6-14, ProfileMenu.tsx:126-150 |
| F3 | View tabs: Your list, All questions (short "All"), My questions (short "Mine"), Sets, Paper LBO | QuestionBank.tsx:599-648 |
| F4 | Topic chips with counts (Your list: list counts + "All topics"; All questions: topic totals); phone ≤700px: "Topic" select | QuestionBank.tsx:716-739, ChapterTabs.tsx:8-81, index.css:2287-2306 |
| F5 | Search box (per view label), Escape / × clears | QuestionBank.tsx:747-751, ListSearch.tsx:5-38 |
| F6 | Toolbar toggles: Mastered, Weak (multi), Starred, each with tooltip | QuestionBank.tsx:752-787 |
| F7 | Filters menu: Frequency, Difficulty, Score, Sort, Clear all; removable chips; Clear all link when ≥2 chips | QuestionBank.tsx:788-813, FilterControls.tsx:95-424 |
| F8 | Concept filter (`concept=` from Progress), chip "Testing: …" | QuestionBank.tsx:180, 390-399 |
| F9 | 8 sort orders | questionMeta.ts:54-63, questionOrder.ts:10-43 |
| F10 | Pagination: page size 50/100/150/250/500 (remembered), range text, page buttons with gaps | QuestionBank.tsx:222-255, 879-1012 |
| F11 | Search across topics in All questions: "No matches in X.", "Also in other topics", per-topic headings with counts | QuestionBank.tsx:187-203, 833-857 |
| F12 | Empty states with cause text, "Search all questions", "Clear filters" | QuestionBank.tsx:520-575 |
| F13 | Question row: number, wording, meta line (tier, Yours, difficulty, last score, Your note, N wordings chip), inline answer reveal (one at a time), marks, star, open chevron | QuestionRow.tsx:21-210 |
| F14 | Scroll position restored when coming back from a question | QuestionBank.tsx:150-155, 278-294 |
| F15 | Question page: top bar (Questions back, Filters panel, Contents), breadcrumb, difficulty, Shortcuts popover | QuestionDetail.tsx:237-302, 863-914, 1149-1228 |
| F16 | Reveal / Hide answer; Key points (with "Watch out:" styling); Your note; Full answer chip; N wordings chip | QuestionDetail.tsx:304-402, KeyPoints.tsx:1-35 |
| F17 | Marks on question page (Mastered, Star, Weak), Ask Coach, "…" More actions | QuestionDetail.tsx:403-459 |
| F18 | More actions: Leave a note / Edit your note, Add to set…, Report a problem (bank) or Edit question + Delete question (own) | QuestionDetail.tsx:742-794 |
| F19 | Back / "N of M" / Next; phones: fixed bottom bar; card edge tap zones; keyboard ←/→, Space/Enter, Esc | QuestionDetail.tsx:206-228, 465-515, index.css:2596-2620 |
| F20 | Contents drawer: topic picker, browsing line, find field, Starred-only toggle, topic run headers | QuestionDetail.tsx:917-1070 |
| F21 | Filters panel on question page: browsing chips (removable), position, "Show all in X", filter buttons, Clear all | QuestionDetail.tsx:1074-1134, 1149-1228; QuestionBank.tsx:361-437 |
| F22 | Coach drill entry point ("Ask Coach about this question"), docked/resizable on wide screens, `?drill=1` auto-start | QuestionDetail.tsx:173-182, 558-737 (phase 2) |
| F23 | Note dialog (save, cancel, delete note) | QuestionDetail.tsx:798-860 |
| F24 | My questions list, Add question dialog, edit, delete with cascade, MY-n numbering, listing in chosen topic | QuestionBank.tsx:671-711, MyQuestionDialog.tsx, progress.ts:840-904 |
| F25 | Study sets: list (newest first), New set, Make a set with AI, set page, Practice in order, Rename…, Delete…, Add to set dialog | StudySets.tsx |
| F26 | Report a problem dialog with honest success/failure states | ReportProblem.tsx |
| F27 | Paper LBO tab (separate tool, needs its own spec) | PaperLbo.tsx, lib/paperLbo.ts |
| F28 | Activity log entries (star, unstar, mastered, weak, untag, note, reveal, set-add, set-remove, set-delete, mine-delete) | progress.ts:64-77, 724-726 |
| F29 | Hidden: "Covered in study session(s):" links under the card (`SHOW_SESSIONS = false`) | QuestionDetail.tsx:79-81, 518-535 |

Not part of Questions: `src/components/FilterMenu.tsx` is a different small dropdown used only by `src/components/home/RolePriority.tsx`. The Questions surface uses `FilterMenu` from `src/components/questions/FilterControls.tsx`.

---

## 1. Data model and invariants

### 1.1 Question (bank)

`src/data/questionMeta.ts:5-28`

| Field | Type | Notes |
|---|---|---|
| `id` | string | e.g. `acc-advanced-001`. Topic is derived from it: strip `/-\d+$/` to get the data section id, then map section id to topic (questionCatalog.ts:4-7). |
| `number` | string | e.g. `ACC-60`. Permanent. |
| `lesson` | string | Main study session id. Used for the breadcrumb's section title via `findLesson(x.lesson).section.title` (QuestionDetail.tsx:126, sessions.ts:64-73). |
| `lessons?` | string[] | More sessions (hidden feature F29). |
| `q` | string | Main wording. |
| `a` | string | Ideal answer; paragraphs separated by one or more `\n` (AnswerText.tsx:4-15: split on `/\n+/`, drop blank, one paragraph each, 12pt spacing). |
| `keyPoints?` | string[] | 3-4 must-say points; last may start with `Watch out:` (case-insensitive, regex `/^Watch out:\s*/i`). |
| `framework?`, `coachTip?` | | Not shown on the Questions surface. |
| `difficulty` | `easy`/`medium`/`hard` | |
| `variants?` | string[] | Other wordings. Wording count shown = `variants.length + 1`. |
| `aliases?` | string[] | Old numbers; `questionByNumber` also resolves these (case-insensitive) (questionCatalog.ts:22-29). |

Lookup rules:
- `questionByNumber(n)`: case-insensitive on number and aliases (questionCatalog.ts:22-29).
- `questionsByIds(ids)`: maps each id to a bank question or an own question; **unknown ids are dropped silently** (questions.ts:21-22).
- `TOPIC_QUESTIONS[topic]`: all questions of the topic's curriculum sections, sorted by `Number(number.replace(/\D/g,''))` ascending, stable (questionCatalog.ts:13-20). Test asserts 2,104 bank questions (relevance.test.ts:16).

### 1.2 Own question ("My questions") as a Question

`ownQuestions(mine)` turns each `MyQuestion` into a Question with `lesson: ''`, sorted by the numeric part of the id (`my-2` before `my-10`) (progress.ts:865-875). `isOwn(x)` = `x.id.startsWith('my-')` (progress.ts:877). Own questions have no variants, no section, no concepts, no tier (`askTierOf` returns `never`, so tier is `other`).

Topic of any question for list purposes (QuestionBank.tsx:76-77): own → `mine[id].topic` (may be undefined); bank → `chapterOf(x)`.

### 1.3 Role and depth

`src/lib/role.ts`
- localStorage `role`: one of ROLES (curriculum.ts:78-85): `Investment Banking`, `Private Equity`, `Restructuring`, `Hedge Fund / Equity Research`, `Corporate FP&A`, `Sales & Trading`. Missing/invalid → first (`Investment Banking`) (role.ts:20-27, 36).
- localStorage `depth`: `focused` | `comprehensive`; missing/invalid → `focused` (role.ts:37-40).
- DEPTHS copy (role.ts:7-14): `Focused` / `Always- and usually-asked questions for your role.`; `Comprehensive` / `Adds the questions that sometimes come up.`
- Both are global app settings; changing either re-renders Questions immediately.

Topics (curriculum.ts:19-30), canonical order: `Accounting`, `EV / Equity Value / Capital Structure`, `Valuation`, `M&A`, `LBO / Sponsors`, `Financial Modeling / Excel Logic`, `Corporate Finance / Markets`, `Brainteasers`, `Industry / Deal Judgment`, `Behavioral / Practical Judgment`.

`chaptersFor(role)` (curriculum.ts:160-166): topics sorted by priority rank high(0) < medium(1) < low(2) < varies(3), **stable** (ties keep canonical order). `Industry / Deal Judgment` is always `varies` (last). Priority table at curriculum.ts:91-158.

### 1.4 Tiers (how often asked)

`src/data/relevance.ts`
- Per question per role an ask tier from data files (`src/data/askTiers/*.json`, keyed by number): `always`/`usually`/`sometimes`/`never`. Unrated (own questions) → `never` (relevance.ts:25-26).
- `tierOf(role, depth, x)` (relevance.ts:28-31): `never` → `other`; `sometimes` at `focused` → `other`; else the tier.
- `TIER_RANK`: always 0, usually 1, sometimes 2, other 3 (relevance.ts:33).
- Labels (questionMeta.ts:40-45): `Always asked`, `Usually asked`, `Sometimes asked`. Icons: always = red flame, usually = blue repeat loop, sometimes = muted dashed circle (MetaIcons.tsx:97-114).
- `yourList(role, depth)` (relevance.ts:50-57): for each topic in `chaptersFor(role)` order, `{topic, always, usually, sometimes}` each filtered from `TOPIC_QUESTIONS[topic]` (so by number); topics with no list questions are dropped. `listQuestions(t)` = always ++ usually ++ sometimes (relevance.ts:60-64).
- `topicQuestionsFor(role, depth, topic)` = `TOPIC_QUESTIONS[topic]` stable-sorted by tier rank (relevance.ts:36-39).

### 1.5 Progress store: `localStorage['question-progress']`

Key `question-progress` (progress.ts:176). Written as `JSON.stringify({ ...progress, v: 1, _sync })` (progress.ts:526-530). On read, each field is validated and malformed entries are silently dropped (progress.ts:378-396).

Exact shape of the fields the Questions surface reads/writes (other fields `focus`, `sessions`, `conversations`, `mocks`, `placement`, `plan` must be preserved untouched):

```json
{
  "starred": { "acc-statements-004": true },
  "tags": { "acc-statements-002": "weak", "val-dcf-010": "mastered" },
  "notes": { "acc-statements-004": "Use EBITDA margin" },
  "drills": {
    "acc-statements-004": {
      "verdict": "almost",
      "at": 1760400000000,
      "asked": ["wording drilled earlier", "latest wording"],
      "attempts": [
        { "at": 1760400000000, "verdict": "almost",
          "points": ["hit", "partial", "missed"],
          "helped": true, "wording": "latest wording", "takeaway": "Missed the tax shield." }
      ]
    }
  },
  "mine": {
    "my-1": { "id": "my-1", "number": "MY-1", "q": "Walk me through a DCF for a bank",
              "a": "Use a DDM…", "keyPoints": ["Dividends", "Cost of equity"],
              "difficulty": "hard", "topic": "Valuation", "at": 1760400000000 }
  },
  "sets": {
    "mgq3x1k2-a8f3c": { "id": "mgq3x1k2-a8f3c", "name": "Before Friday’s superday",
                        "items": ["val-dcf-010", "my-1"], "at": 1760400000000, "by": "ai" }
  },
  "log": [
    { "at": 1760400000000, "type": "star", "id": "acc-statements-004" },
    { "at": 1760400000001, "type": "set-add", "id": "my-1", "set": "mgq3x1k2-a8f3c" }
  ],
  "v": 1,
  "_sync": { "revision": 42, "reset": 0, "deleted": { "sets:old-set-id": 40 } }
}
```

Field rules (progress.ts:34-59, 178-234, 378-396):

| Field | Type | Validation on read | Mutations |
|---|---|---|---|
| `starred` | `{[id]: true}` | value must be exactly `true` | `toggleStar(id)` (progress.ts:728-735): present → delete key, log `unstar`; absent → set `true`, log `star`. Off is represented by absence, never `false`. |
| `tags` | `{[id]: "mastered"\|"weak"}` | value must be one of the two | `toggleTag(id, tag)` (progress.ts:738-746): if current tag == tag → delete key, log `untag`; else set to tag (replacing the other), log `mastered` or `weak`. **Invariant: at most one tag per question, so Mastered and Weak are mutually exclusive on a question.** Tags never change scores. |
| `notes` | `{[id]: string}` | string truncated to 2000; entries whose trimmed text is empty are dropped | `setNote(id, note)` (progress.ts:829-837): slice to 2000; if trimmed empty → delete key, else store the (untrimmed, sliced) text. Always logs `note`. |
| `drills` | `{[id]: DrillRecord}` | verdict ∈ `ready`/`almost`/`needs-work`, `at` finite number, `asked?` string[], `attempts?` each `{at, verdict, points: ("hit"\|"partial"\|"missed")[], helped?: bool, wording?: string, takeaway?: string}` | Written by the drill (phase 2) via `recordDrill` (progress.ts:773-795): appends attempt, keeps last 6 (`KEEP_ATTEMPTS`, progress.ts:771); `asked` moves the drilled wording to the end, de-duplicated. Questions surface only reads it. |
| `mine` | `{["my-N"]: MyQuestion}` | key must match `/^my-\d+$/` and equal `id`; `q` sliced to 500 then trimmed, non-empty; `difficulty` valid; `a` sliced to 8000; `keyPoints` each sliced to 200 then trimmed, empties dropped, at most 5; `topic` kept only if a valid topic; `number` is **recomputed** as `MY-` + digits of id; `at` = `Number(at)` or 0 (progress.ts:182-204) | `saveMine`, `deleteMine` (section 7) |
| `sets` | `{[setId]: StudySet}` | `id` must equal key; `name` sliced to 60 then trimmed, non-empty; `items` must be an array, non-strings dropped, **duplicates removed keeping first**; `by` kept only if `"ai"`; `at` = `Number(at)` or 0 (progress.ts:211-221) | `saveSet`, `deleteSet`, `toggleInSet` (section 8) |
| `log` | `Activity[]` | `at > 0`, `type` in ACTIVITY, `id` non-empty (sliced to 80), `set?` (sliced to 80); keep last 500 (progress.ts:222-234) | appended by each mutation via `logged()` (progress.ts:724-726) |

`recordReveal(id)` (progress.ts:749-753): logs `reveal` unless the last log entry is a `reveal` of the same id less than 60,000 ms ago.

Derived drill values (progress.ts:1035-1052, drill.ts:14-18):
- `lastScore(record)`: last attempt; if its `points` is non-empty → `outOf10(points, helped)`, else undefined. Undefined also when no record.
- `outOf10(points, helped)`: credit = hit 1, partial 0.5, missed 0; `score = round(credit / count * 10)` (JS `Math.round`, i.e. halves round up), empty points → 10; if `helped` → `min(score, 4)`.
- `scoreBandOf(record)`: undefined score → `none`; else the band with `min ≤ score ≤ max`: `0-4`, `5-7`, `8-10` (questionMeta.ts:74-79).
- `scoreLabel(record)`: no record → undefined; no score → `Not scored`; else `"{n}/10"`.

`_sync` (progress.ts:398-427, 505-548, 550-702) is the web's multi-tab merge bookkeeping: `revision` increments on every committed change, `reset` = revision of the last full reset, `deleted["field:id"]` = revision at which an entity was deleted (blocks stale re-adds from other tabs). Writes are serialized with `navigator.locks` under the key name, reading disk, merging, and writing once. Merge rules that matter if the native app ever syncs or merges: set item lists are merged as (current minus items this change removed) + (items this change added), de-duplicated; drill attempts are appended and capped at 6; a deleted own question also removes its notes/starred/tags/drills/focus, its id from every set, and its log entries except `mine-delete`. A single-writer native store can keep the same JSON (including `v` and `_sync`) for backup compatibility without implementing tab merging.

Backup format (progress.ts:810-824): `{ "kind": "wsp-interview-prep-progress", "version": 1, "savedAt": ISO, "progress": {…} }`. A non-matching file throws `This file isn’t a backup from Wall Street Prep Interview Prep.`

Limits (progress.ts:94): `note 2000, prompt 500, answer 8000, keyPoints 5, point 200, name 60`.

Other per-device keys used by this surface:

| Key | Value | Source |
|---|---|---|
| `role`, `depth` | strings above | role.ts:16-17 |
| `question-page-size` | `50`/`100`/`150`/`250`/`500`; invalid → 50 | QuestionBank.tsx:897-916 |
| `coach-panel-width` | integer ≥ 340, docked Coach width (phase 2) | QuestionDetail.tsx:604-615 |
| `wsp-report-pseudonym` | random UUID per device | ReportProblem.tsx:21-35 |
| `drill-mode` | `voice`/`chat` (phase 2) | drillMode.ts:9-20 |
| `wspPaperLbo.v1` | Paper LBO draft | lib/paperLbo.ts:301 |

---

## 2. Navigation state (routes and query params)

The web keeps the entire list state in the URL so reload, Back and shared links restore it. Native should hold the same `QuestionView` struct as navigation state, and should accept the same deep links (`/questions/ACC-12?list=yours&tier=always`) for parity.

Paths (routes.ts:17-42, 57-58):
- `/questions` list; `/questions/{NUMBER}` one question (number decoded, matched case-insensitively against bank numbers/aliases, then own numbers) (QuestionBank.tsx:78-79).
- `/paper-lbo` the Paper LBO tab.

`QuestionView` (routes.ts:85-106) and parsing (routes.ts:116-141):

| Param | Field | Parse rule |
|---|---|---|
| `list=yours` | `yours: true` | |
| `list=mine` | `mine: true` | |
| `list=sets` | `set: ''` (list of sets) | |
| `list=set&set={id}` | `set: id` (missing `set` → `''`) | |
| `topic={slug}` | `topic` | slugs (routes.ts:61-72): accounting, ev, valuation, ma, lbo, modeling, markets, brainteasers, industry, behavioral; `all` → `'all'`; unknown → null |
| `tier=` | `tiers` | first allowed value only; legacy `must-know`→`always`, `essential`→`usually` |
| `q=` | `q` | raw string (default `''`) |
| `difficulty=` | `difficulties` | first allowed value only |
| `score=` | `scores` | first allowed of `none`,`0-4`,`5-7`,`8-10` |
| `tag=` | `tags` | comma list, **all** allowed values kept (both Mastered and Weak can be on), in TAGS order |
| `starred=1` | `starred` | |
| `concept=` | `concept` | raw concept id or null |
| `sort=` | `sort` | one of SORTS ids, else `number` |
| `page=` | `page` | `max(1, Number(page) or 1)` |
| `drill=1` | (question only) | opens with the Coach drill started (QuestionBank.tsx:477) |

The `pick` helper (routes.ts:110-114) iterates the **allowed list in its declared order** and keeps values present in the comma-split raw string, then takes the first `max`. So `difficulty=hard,easy` yields `['easy']`.

Writing (routes.ts:149-176): `set != null` → `setsUrl`; `mine` → `/questions[/N]?list=mine`; else only non-default params. `list=yours` is written only when `yours` and (a question number is present or something is filtered: topic, tiers, difficulties, scores, tags, starred, non-default sort). Note `q` and `concept` alone do not count as "filtered" for that rule. `page` is written only on the list (no number) and only when > 1. `setsUrl(set, number?)` (routes.ts:144-145) → `/questions[/N]?list=set&set={id}` or `?list=sets`.

Which view is shown (QuestionBank.tsx:81-111, 653-713):
1. path `/paper-lbo` → Paper LBO.
2. A question number in the path → Question page (section 6); the header and tabs are not shown.
3. `set != null` → Sets tab (section 8).
4. `mineView` → My questions. With a question open, `mineView = isOwn(open) && (list=mine || own question has no topic)`.
5. `yours` = not LBO, not mine, and (question open ? `list=yours` : `list=yours` **or no query params at all**). Bare `/questions` is Your list.
6. Otherwise All questions.

Filter changes replace the current history entry and reset to page 1 (QuestionBank.tsx:126-132). Opening a question pushes an entry marked `fromList` (QuestionBank.tsx:278-294). Back from the question pops it when marked, keeping list scroll and page; otherwise navigates to the list URL (QuestionBank.tsx:494-510). Previous/Next replace the entry and keep the `fromList` mark (QuestionBank.tsx:461-474). Native: push on open, replace in place on Previous/Next, pop on Back.

---

## 3. Tabs

Header (QuestionBank.tsx:586-651), shown over Your list, All questions, My questions, Sets and Paper LBO:
- h1 `Questions` with a library icon, and the role picker: label `Preparing for`, select (accessible name `Role`) listing the six roles. Changing it changes the role app-wide.
- Tab bar (accessible name `Questions`), in this order: `Your list`; `All questions` (shows `All` at ≤480px); `My questions` (shows `Mine` at ≤480px); `Sets`; `Paper LBO`. Sliding underline on the selected tab. Tapping the selected tab does nothing, except `Sets` while inside a set, which returns to the list of sets (QuestionBank.tsx:633).

Tab targets (QuestionBank.tsx:607-624):
- Your list → fresh Your list (`/questions`, no filters).
- All questions → **keeps the current view's search, filters and sort**, sets `yours=false, mine=false, topic=current chapter, page=1, set=null`.
- My questions → `/questions?list=mine`.
- Sets → `/questions?list=sets`.
- Paper LBO → `/paper-lbo`.

### 3.1 Your list (default)

Purpose: the questions that matter most for the role at the current depth.

- Source: `yourList(role, depth)` (focused: always + usually; comprehensive: + sometimes). **Own questions are never on Your list** (they are tier `other`).
- Topic chips (QuestionBank.tsx:719-729): topics of the list in role order, each with its list count (unfiltered), then a last chip `All topics` with the total list size. Default selected topic when the URL has none: **the first topic of the list** (QuestionBank.tsx:107-111). `topic=all` selects All topics. On phones (≤700px) the chips become a select labeled `Topic` with options `"{topic} ({count})"` and `"All topics ({total})"` (ChapterTabs.tsx:46-69).
- Content (QuestionBank.tsx:205-220): for the topic in scope (or all), each topic's always ++ usually ++ sometimes, filtered by the current filters and search, then flattened into **one list** and sorted by the chosen sort (default `number`: by role topic order, then number). No headings, no tier sections; each row shows its tier on its meta line.
- Search label/placeholder: `Search your list`.
- Paged (section 4.5). Empty → section 4.6.
- Accessible list name `Your list` (YourList.tsx:13, 30).

Search on Your list (QuestionBank.tsx:136-142): typing the first character remembers the current topic (`searchedFrom`) and switches scope to all topics (`topic=all`) so the search covers the whole list; clearing the search returns to the remembered topic. Picking a topic chip while searching forgets the remembered topic (QuestionBank.tsx:143-146).

### 3.2 All questions

- One topic at a time. Topic chips: every topic in `chaptersFor(role)` order with the topic's total count = bank questions + own questions assigned to that topic, **unfiltered** (QuestionBank.tsx:732-737). No "All topics" chip. Default topic when the URL has none: `Accounting` (or the open question's topic) (QuestionBank.tsx:94-95). An old `topic=all` falls back to the default.
- Topic content: `topicQuestionsFor(role, depth, topic)` + own questions with that topic (own after bank) (QuestionBank.tsx:158-169), filtered, then sorted by the chosen sort. With default sort this is plain number order with own questions after bank questions.
- Search label/placeholder: `Search all questions`.
- With a search (QuestionBank.tsx:187-203, 833-857): groups = current topic first, then every other topic in role order; each group filtered and sorted; empty groups removed. Rendering:
  - Each group gets a heading row: topic name (h2) and `"{n} question"`/`"{n} questions"` where n is the group's full match count (not the page slice).
  - Before the first group that is not the current topic (when it follows the current topic's group, or is the first group): label `Also in other topics`. If that is the first group on page 1 (the current topic had no matches): `No matches in {topic}.` above it.
  - Own questions without a topic are not reachable from All questions search (they belong only to My questions).
- Paging runs across the concatenated groups; a topic can split across pages (QuestionBank.tsx:240-255).
- Without a search: one unlabeled list (accessible name = topic).

### 3.3 My questions

QuestionBank.tsx:671-711
- Empty: title `No questions of your own yet`, body `Add ones from your interviews or notes. They work like the bank’s: reveal the answer, drill it with the Coach, mark it and leave notes.`, button `Add question` (plus icon).
- Non-empty: line `"{n} question, private to you"` / `"{n} questions, private to you"` with `Add question` button at the right; then all own questions **by MY number ascending** (no sort, no filters, no search, no paging, no topic chips). List accessible name `My questions`.
- Rows behave like bank rows (section 5); meta shows `Yours` and difficulty, no tier.
- Opening one navigates to `/questions/MY-n?list=mine`; Previous/Next walk all own questions in MY order; browsing scope `My questions`, no filters; breadcrumb topic crumb reads `My questions`.
- Add question opens MyQuestionDialog (section 7).

### 3.4 Sets

See section 8.

### 3.5 Paper LBO

QuestionBank.tsx:653-661 renders the header + tabs and then `<PaperLbo />`. It is a self-contained mental-math LBO practice tool (PaperLbo.tsx, 726 lines; lib/paperLbo.ts): case levels and New case (with confirm when estimates would be replaced), optional timer (`Start timer` / `Pause timer` / `Resume timer`, pauses on blur/hidden), `Estimated MOIC` and `Estimated IRR` fields with errors `Enter a MOIC of 0 or more, like 2.5.` / `Enter an IRR of −100 or more, like 15.`, a solution with grade (`Within range` = ±0.10× MOIC and ±1 point IRR), workings table, returns sensitivity grid, draft saved to `wspPaperLbo.v1` and synced across tabs. **It needs its own spec**; it shares nothing with the question list logic.

---

## 4. Search, filters, sorts, paging, empty states

### 4.1 Normalization

`normalize(text)` (utils.ts:11-13): `text.toLowerCase().replace(/\b([a-z0-9]{2,}?)s\b/g, '$1')`.
- Lowercases, then removes a trailing `s` from any word whose remaining stem is ≥2 ASCII letters/digits. `ETFs`→`etf`, `swaps`→`swap`, `class`→`clas`, `is`→`is`, `as`→`as`.
- `\b` is the JavaScript **ASCII** word boundary (`[A-Za-z0-9_]` are word chars; `é`, `$`, `-` etc. are not). Swift must reproduce this exactly (do not use Unicode word boundaries). Example: `équity` stays `équity` (the `é` is a boundary, stem `quity` has no trailing s).
- Lowercasing is full Unicode (`É`→`é`).

### 4.2 Search matching

- Query: `q = normalize(query.trim())` (QuestionBank.tsx:171). Inner whitespace is not collapsed. Empty q matches everything.
- Haystack (questions.ts:27-36): `normalize("{number} {q} {variant1} … {variantN} {a}")` (wordings joined by single spaces). A question matches when the haystack **contains q as a substring**. Number, every wording and the full answer are searched; key points are not.
- Own questions use the same haystack (number `MY-n`, wording, answer).
- Search ANDs with every filter (QuestionBank.tsx:174-181).
- Search box: Escape clears; a `Clear search` × button appears when non-empty (ListSearch.tsx:21, 26-35). Each keystroke updates the URL (replace) and resets to page 1.
- Contents drawer search is different (section 6.9): `normalize("{number} {q}")` only.

### 4.3 Filters

Predicate (QuestionBank.tsx:174-181): a question passes when **all** of these hold (AND across facets):

| Facet | URL | Values | Rule | Selection |
|---|---|---|---|---|
| Frequency | `tier` | `always`, `usually`, `sometimes` | `tierOf(role, depth, x)` equals the selected tier. Own questions (tier `other`) never pass. | single (choosing the selected one clears it; choosing another replaces) (QuestionBank.tsx:1015) |
| Difficulty | `difficulty` | `easy`, `medium`, `hard` | equals | single |
| Score | `score` | `none`, `0-4`, `5-7`, `8-10` | `scoreBandOf(drills[id])` equals | single |
| Tags | `tag` | `mastered`, `weak` | the question's tag is any selected tag (OR within the facet) | multi (toggle each) (QuestionBank.tsx:1036-1037) |
| Starred | `starred=1` | bool | starred | toggle |
| Concept | `concept` | concept id | `conceptsOf(x)` includes it (own questions have none) | set by inbound links from Progress only; removable |
| Search | `q` | string | section 4.2 | |

Option lists:
- Frequency options: Always asked, Usually asked, and Sometimes asked **only at Comprehensive depth** (QuestionBank.tsx:304-307). A `tier=sometimes` link at Focused depth still filters (and matches nothing on Your list).
- Difficulty: Easy, Medium, Hard (3-bar icon colored easy/medium/hard).
- Score: `Not drilled` (hollow dot), `<5` (hard color), `5–7` (medium color), `8–10` (easy color).
- Tags: `Mastered` (crown, fills when on), `Weak` (warning triangle, stays outline).

Where filters live on the list page (QuestionBank.tsx:741-814), left to right:
1. Search box.
2. Toolbar toggles group: `Mastered`, `Weak`, then `Starred`. Each is a pressed/unpressed button. Tooltips: `Questions you marked mastered`, `Questions you marked weak`, `Your saved questions` (MetaIcons.tsx:155-172; QuestionBank.tsx:774).
3. `Filters` menu button (FilterControls.tsx:95-424) with a count badge. The menu lists: `Frequency`, `Difficulty`, `Score` (each a row showing its current value under the name, opening a submenu headed `Filter by` with radio options and a check on the selected one), `Sort` (submenu headed `Sort by`), a divider, and `Clear all` (disabled when the count is 0). Starred is **not** in this menu on the Questions page (no `onStarred` passed), and tags are not either; both are the toolbar toggles.
4. Removable chips for what is on, after the menu: concept (`Testing: {concept title}`), tier label, difficulty label, score (`Not drilled` or `Score {band label}`, e.g. `Score 5–7`), and the sort when not default (sort label). Search, tags and Starred are **not** chips here (their own controls show state) (QuestionBank.tsx:795-810). Each chip has a remove × (accessible name `Remove {label}`).
5. A `Clear all` text link after the chips when there are 2 or more chips (FilterControls.tsx:413-421).

Counts and clearing:
- Filters badge and button accessible name: n = number of chips (concept + tier + difficulty + score + non-default sort). Name `Filters` or `Filters ({n} on)` (FilterControls.tsx:286, 295).
- Menu `Clear all` and the link: clear tiers, difficulties, scores, **tags, starred**, concept, and reset sort to `number`; **keep the search** (QuestionBank.tsx:812).
- Topic chip counts never change with filters (section 3.1/3.2).
- Every change resets page to 1 and replaces history.

Menu interaction (FilterControls.tsx:114-201): opens below the button, or above when there is more room above and it would not fit below (scrolls inside). Closes on outside press or Escape (focus back to the button). Keyboard: ↓/↑ on the button opens and focuses first/last row; ↓/↑ move with wrap; → on a facet opens its submenu and focuses the first option; ←/Escape in a submenu returns to its facet row; Escape at root closes. Disabled rows are skipped. Hover over a facet row opens its submenu. Picking an option keeps the menu open.

### 4.4 Sorts

SORTS (questionMeta.ts:54-63), default `number`:

| id | Label |
|---|---|
| `number` | `#: low to high` |
| `number-desc` | `#: high to low` |
| `asked` | `Frequency: most asked first` |
| `asked-asc` | `Frequency: least asked first` |
| `difficulty-desc` | `Difficulty: hardest first` |
| `difficulty-asc` | `Difficulty: easiest first` |
| `score-desc` | `Score: high to low` |
| `score-asc` | `Score: low to high` |

Comparator `orderQuestions(xs, sort, role, depth, drills, topicOf)` (questionOrder.ts:10-43):
- Split sort id at `-` into `by` and `dir`.
- Key: `asked` → TIER_RANK of `tierOf(role, depth, x)`; `difficulty` → easy 0, medium 1, hard 2; `score` → `lastScore(drills[id])` (may be undefined); `number` → 0 for all.
- Direction `up` (ascending key): `asked` → `dir != 'asc'` (so `asked` = rank ascending = always first; `asked-asc` = other first); `number` → `dir != 'desc'`; others → `dir == 'asc'`.
- Tie-break `byNumber(a, b)`: role topic rank (`chaptersFor(role).indexOf(topicOf(x))`; an own question with no topic gets -1, i.e. first) → bank before own → numeric-aware string compare of `number` (`Intl.Collator(undefined, {numeric: true})`; `ACC-2` < `ACC-12`, `MY-2` < `MY-10`). The whole tie-break is negated only for `number-desc`.
- Compare: equal keys → tie-break; undefined key sorts **last regardless of direction**; otherwise by key in direction.
- Applied to: Your list (flattened), each All questions group, the question page's step list (non-set, non-mine). Not applied to My questions, sets, or Contents' other-topic lists.

### 4.5 Paging

QuestionBank.tsx:222-255, 879-1012, 897-923
- Page size from `question-page-size` (default 50). Total = Your list: flattened list length; All questions: sum of group lengths.
- `pageCount = max(1, ceil(total / size))`; `page = min(urlPage, pageCount)`.
- Pager shown only when total > 0: `Show [select] per page` (50, 100, 150, 250, 500), range `"{from}–{to} of {total}"` with thousands separators, and when pageCount > 1: `Previous page` / `Next page` arrows (disabled at ends) and page buttons (accessible name `Page {n}`, current marked).
- Page buttons: `pageNumbers(page, count)` = sorted unique of {1, count, page-1, page, page+1} within 1…count, with a `…` gap between non-consecutive numbers.
- Changing page replaces history and scrolls to the top of the list. Changing size saves it and goes to page 1.

### 4.6 Empty states (Your list and All questions)

QuestionBank.tsx:520-575. Shown when Your list's filtered scope is empty, or All questions has no groups.

Message, first match wins:
1. Starred filter on and nothing starred anywhere: `No starred questions yet. Star a question to save it here.`
2. Tags filter on and no question anywhere has any selected tag: `No questions marked {Mastered | Weak | Mastered or Weak} yet. Mark one from its row in the list.` (labels in TAGS order joined with ` or `).
3. Otherwise: `No questions{where} match {matched}.`
   - where: Your list with a topic → ` on your list in {topic}`; Your list all topics → ` on your list`; All questions with search → empty; All questions without search → ` in {topic}`.
   - matched: join with ` with ` of: `“{trimmed query}”` if searching; `these filters: {labels joined by ", "}` if any filter labels. If neither, `these filters`.
   - Filter labels (in this order): `Testing: {concept}`, tier labels, difficulty labels, `Not drilled` / `Score {band}`, `Mastered` / `Weak`, `Starred`.

Then actions (inline text buttons):
- `Search all questions` when on Your list with a search: goes to All questions with the same query (no other filters), topic = current chapter variable (which is `Accounting` while Your list is searching all topics), replacing history.
- Separator ` · ` when both buttons show.
- `Clear filters` shown when there are filter labels, or when not (Your list and searching). If there are filter labels it clears every filter and keeps the search; otherwise it clears everything including the search.

Example: Your list, Valuation, search "zz", Hard on → `No questions on your list in Valuation match “zz” with these filters: Hard. Search all questions · Clear filters`.

---

## 5. QuestionRow (list row)

QuestionRow.tsx:21-210. Used by Your list, All questions, My questions and set lists (YourList.tsx:12-47).

Layout:
- Left, the row's main tap area (whole row; accessible as a button with `aria-expanded`): number in a fixed 62pt column (`ACC-12`, muted, tabular), then the wording (15pt, medium).
- Meta line under the wording (aligned to the wording, QuestionRow.tsx:92-119), in order:
  1. Tier icon + label (`Always asked` / `Usually asked` / `Sometimes asked`) when tier is not `other` (MetaIcons.tsx:228-233).
  2. `Yours` with a pen icon for own questions (MetaIcons.tsx:234-239).
  3. Difficulty bars + `Easy`/`Medium`/`Hard`.
  4. When a score exists: score-band dot + `Last score {n}/10`.
  5. When a note exists: notebook icon + `Your note`.
  6. When variants exist: toggle chip `{variants+1} wordings` (chevron rotates when open). Opens an `Also asked as` section with each variant as a bullet, under the meta line (MetaIcons.tsx:295-330). Independent of the answer reveal.
- Right, actions aligned with the first line (QuestionRow.tsx:130-183), order: Mastered (crown), Star, Weak (triangle), Open (chevron).
  - Mastered/Weak: accessible name `Mark as mastered` / `Mark as weak` (constant), pressed state = this tag on; tooltip `Mark as {name}` or `Unmark {name}`. Tap → `toggleTag(id, tag)` (selecting Weak while Mastered replaces it). On: mark color; crown fills, triangle stays outline.
  - Star: accessible name `Star question` / `Unstar question`, tooltip `Star` / `Unstar`. Tap → `toggleStar`.
  - Open: accessible name `Open question {number}`, tooltip `Open question`. Tap → opens the question page.
- Inline answer (QuestionRow.tsx:186-207): tapping the row toggles an answer panel under it (expand animation 220ms; none with reduced motion). Only **one row per list** is open at a time (`quickId`, QuestionBank.tsx:147). Open row is tinted. Panel: label `Ideal answer`, answer paragraphs; if a note exists, label `Your note` and the note (line breaks preserved). Escape inside the row closes it and returns focus to the row (QuestionRow.tsx:60-67). The panel's accessible name is `Answer for {number}`. Revealing inline does **not** call `recordReveal`.
- Changing a mark never collapses or reorders the list immediately unless the active filter excludes the question (the list re-filters live).

---

## 6. QuestionDetail (question page)

QuestionDetail.tsx:83-593, fed by QuestionBank.tsx:441-518.

### 6.1 Which list it walks (defines "N of M")

QuestionBank.tsx:442-460, in priority order:
1. **Set**: `list=set&set={id}` and the question is in that set → the set's items in set order (`questionsByIds`, unknown ids dropped). Scope label `Set: {set name}`, no filters, no Filters controls, no Show all.
2. **My questions**: `mineView` (and not from a set) → all own questions by MY number. Scope `My questions`, no filters.
3. **Your list**: `list=yours` and the question is in the in-scope Your list → Your list for the URL's topic scope (one topic or all), filtered by current filters **but always keeping the open question** even if it no longer matches (e.g. unstarred while browsing Starred), sorted by the current sort.
4. **Topic**: otherwise the current chapter (URL topic, else the question's own topic) as listed in All questions: topic questions + own questions of that topic, filtered (keeping the open question), sorted. Note: unlike the list, a search here does **not** span other topics; opening a result from another topic sets `topic` to that question's topic (QuestionBank.tsx:288), so its walk is that topic with the same search and filters.

`index` = position of the open question in that list. Position text: `"{index+1} of {count}"` with thousands separators (QuestionDetail.tsx:228).

Scope label for the topic/Your list cases (QuestionBank.tsx:386): Your list with topic → `Your list: {topic}`; Your list all topics → `Your list`; else the topic name.

### 6.2 Top bar

QuestionDetail.tsx:237-258
- Left: `Questions` with a back chevron (accessible name `Back to Questions`) → Back behavior (section 2).
- Right: `Filters` button (section 6.8) then `Contents` button (list icon; text hidden on phones <640px, icon only).

### 6.3 Card header

QuestionDetail.tsx:267-302
- Breadcrumb (accessible name `Breadcrumb`): topic crumb (tappable; label = `My questions` when walking own questions, else the question's topic, or `My questions` for an own question without topic) / section title (bank only; truncates) / number (current, bold).
  - Topic crumb tap → All questions for that topic with no filters (`questionsUrl({...EMPTY_VIEW, topic})`), or My questions for an own question without a topic (QuestionBank.tsx:511-514).
- Difficulty icon + label.
- `Shortcuts` button (keyboard icon; hidden below 640px) opening a popover `Keyboard shortcuts`: `← →` — `Previous or next question`; `Space` — `Reveal or hide the answer`; `Esc` — `Close the Coach`. Dismiss on outside press or Escape (QuestionDetail.tsx:863-914).
- No score is shown on the question page (QuestionDetail.test.tsx:115).

### 6.4 Question and answer

QuestionDetail.tsx:304-377
- Title: the wording, large, centered, max ~620pt wide; receives focus when the page opens (QuestionDetail.tsx:165). On moving to another question the answer closes instantly (no collapse animation) and only the title fades in (QuestionDetail.tsx:192-204).
- Answer is **hidden by default for every question**, and per question: reveal state, Full answer and wordings open state are keyed to the question id, so moving to another question resets all three (QuestionDetail.tsx:133-141).
- Revealed content, in order:
  1. If key points exist: section `Key points to remember` with bullets (brand dot). A point starting with `Watch out:` (case-insensitive, optional spaces) gets an amber warning-triangle icon instead of the dot and renders `Watch out: ` in strong weight followed by the rest of the text with the prefix removed (KeyPoints.tsx:1-35).
  2. If a note exists: section `Your note` with the note (line breaks preserved).
  3. Chips: `Full answer` (document icon) and, if variants exist, `{variants+1} wordings`.
  4. Full answer panel (when its chip is open): label `Ideal answer` + paragraphs.
  5. Wordings panel (when open): `Also asked as` + bullets.
- Revealing calls `recordReveal(id)` (QuestionDetail.tsx:148-156). Hiding moves focus to the toggle if focus was inside the answer.

### 6.5 Action row

QuestionDetail.tsx:382-460, in order:
- Left: `Reveal answer` (eye, primary filled; full width on phones) / `Hide answer` (eye-off, quiet).
- Right: Mastered, Star, Weak, Ask Coach, More (`…`). Same names, tooltips and toggle semantics as the row (section 5). Star on = star color. Ask Coach: tooltip `Ask Coach`, accessible name `Ask Coach about this question`, brand-colored Coach mark.
- Ask Coach (phase 2 entry point): if the Coach is already open, focus its message box; else hide the answer and open the drill panel in chat mode (QuestionDetail.tsx:173-177). Panel: docked beside the card at ≥1024pt width (non-modal, resizable 340pt to 60% of window, keyboard ←/→ ±16 or ±48 with Shift, Home/End min/max, Enter or double-click resets; width saved in `coach-panel-width`), full-screen modal below. Escape closes; focus returns to Ask Coach. `?drill=1` opens with the drill started. The drill stays open across Next; its own Next keeps the last drill mode. "Open in Coach" is offered only for bank questions. Details: DrillPanel spec (phase 2).

### 6.6 More actions menu ("…")

QuestionDetail.tsx:742-794, ActionMenu.tsx. Button accessible name `More actions`, tooltip `More`. Menu (keyboard: arrows wrap, Home/End, Escape closes back to button, Tab closes) items in order:
- `Leave a note` (or `Edit your note` when a note exists) → Note dialog.
- `Add to set…` → Add to set dialog (section 8.4).
- Bank question: `Report a problem` → Report dialog (section 9).
- Own question instead: `Edit question` → MyQuestionDialog in edit mode; `Delete question` → confirm dialog (section 7).

Note dialog (QuestionDetail.tsx:798-860): title `Your note on {number}`; textarea (accessible name `Note`), 5 rows, max 2000, autofocus, prefilled with the note, placeholder `What to remember, a mistake you made, how you'd say it…`; hint `Private to you and saved on this device. The Coach sees it when you practice this question.`; buttons: `Delete note` (only when a note exists; saves empty → removed), `Cancel`, `Save` (submit; saving whitespace-only removes the note). Closes after saving. After saving, the note shows in the revealed answer and the menu item reads `Edit your note`.

### 6.7 Previous / Next

QuestionDetail.tsx:465-515, index.css:2596-2620
- Row under the card (accessible name `Previous and next question`): `Back` (left arrow) — position text — `Next` (right arrow).
- Back accessible name `Back to the previous question: {wording}` (or `Back` when disabled); Next `Next question: {wording}` (or `Next`). Disabled at the ends.
- Next becomes the primary (filled brand) button once the answer is revealed and there is a next question.
- Phones (<640pt): this row is a bar fixed to the bottom, above the home indicator; buttons fill width, 48pt tall.
- Pointer: the card's left/right edges (32pt) act as Back/Next on hover-capable devices ≥700pt (hidden on phones).
- Keyboard (QuestionDetail.tsx:206-226): ← / → step; Space or Enter (when focus is not on a button/link) toggles the answer; Escape closes the docked Coach (unless a menu/popover is open). Ignored while typing, in dialogs, in menus; inactive while Contents is open.

### 6.8 Filters panel (question page)

QuestionDetail.tsx:1149-1228, BrowsingLine 1074-1134; QuestionBank.tsx:361-437
- Button `Filters` (sliders icon; text hidden on phones) with a count badge = number of browsing filters (concept, search, tier, difficulty, score, each tag, Starred; **sort is not counted**). Accessible name `Filters` / `Filters ({n} on)`.
- Panel (dismiss on outside press or Escape): the browsing line `Browsing: {scope}` + one chip per filter (search chip label `“{query}”`, score chip `Score {band}` or `Not drilled`, concept `Testing: {title}`), each with a remove × (`Remove {label}`), then `— {N of M}`, then `· Show all in {scope}` when anything is narrowed and not walking a set or My questions.
- Below (Your list / topic walks only): the filter buttons as segmented groups: Frequency, Difficulty, Score, Your tags (Mastered, Weak), then a `Starred` toggle (FilterControls.tsx:44-79); `Clear all` link when any of tiers/difficulty/score/tags/starred is on (clears those five, keeps search and concept).
- Every change here re-filters the walk **without leaving the open question** (it stays in the list even if it no longer matches) and replaces history without the `fromList` mark (so Back then goes to the list URL instead of popping) (QuestionBank.tsx:485, 461-474).
- `Show all in {scope}` clears search, all filters and concept (sort kept) and stays on the question (QuestionBank.tsx:491).

### 6.9 Contents drawer

QuestionDetail.tsx:917-1070. Opens as a right-side drawer (420pt, full width on phones), accessible name `Contents`.
- Header `Contents`, close × (`Close contents`).
- Topic select (accessible name `Topic`): if the walk's topic is not a real topic (e.g. `My questions`), that value is the first option; then all ten topics in canonical order. Initially the walk's topic.
- Browsing line (read-only chips, no remove): scope (or the other topic picked), filters, and `— {n} question(s)`.
- Find field placeholder `Find a question or number` (accessible name `Find a question`): matches `normalize("{number} {wording}")` contains `normalize(query.trim())` (answer and variants not searched).
- `Starred` toggle: narrows the drawer only.
- List: number column, wording, star icon when starred; the current question highlighted and scrolled to center on open. When the shown list spans more than one topic and no query is typed, a topic label precedes each run of questions of a new topic.
- Picking a question in the walk → go to it (index) and close. Picking from another topic (after changing the select) → switch to All questions for that topic with the current filters kept (`yours=false, mine=false, set=null`) and open that question (QuestionBank.tsx:490). Other-topic lists are `topicQuestions(t)` filtered by current filters, **in tier-then-number order, not the chosen sort** (QuestionBank.tsx:439).
- Empty: `No starred questions in this list yet.` (Starred on, no query) else `No question matches that.`

### 6.10 Hidden: covered-in sessions

`SHOW_SESSIONS = false` (QuestionDetail.tsx:81). When enabled it shows `Covered in study session:` / `Covered in study sessions:` and one link per session (main `lesson` first, then `lessons`), opening the study session (QuestionDetail.tsx:518-535). Keep as a tracked, disabled feature.

---

## 7. My questions (own questions)

### 7.1 Dialog (Add / Edit)

MyQuestionDialog.tsx:27-234. Title `Add a question` (new) or `Edit {MY-n}` (edit). Width 560.

| Field | Control | Rules / copy |
|---|---|---|
| `Question` | textarea, 2 rows, max 500 | placeholder `As an interviewer would ask it`; required: error `Write the question.` |
| `Answer` | textarea, 5 rows, max 8000 | placeholder `The answer you’d give in the interview`; required: error `Write the answer you’d want to give.` |
| `Key points (optional)` | bulleted textarea, 3 rows | placeholder `• What the interviewer listens for`; hint `Up to 5, one per bullet. Drills score your answer on them.`; errors `Up to 5 key points, one per bullet.` (more than 5) else `Keep each key point under 200 characters.` (any point longer than 200) |
| `Difficulty` | select Easy/Medium/Hard | default `Medium` |
| `Topic (optional)` | select `No topic` + ten topics | default no topic |

Footer note: `Private to you and saved on this device. With a topic, it’s also listed there.` Buttons: `Cancel`, submit `Add question` (new) or `Save` (edit).

Key point editing (MyQuestionDialog.tsx:9-23, 74-96, 156-169):
- Display form: one line per point, each prefixed `• `. Stored form: plain strings (`pointsOf`: split on `\n`, strip a leading `•`, `*` or `-` bullet and spaces, trim, drop empties).
- Focus on an empty field inserts `• `. Blur with no non-empty point clears to empty (placeholder returns).
- Enter (not Shift, not composing) inserts `\n• `. Backspace with a collapsed caret right after a line's `• ` removes that bullet with its line break (the preceding one; for the first line, the following one).
- Paste: trims, splits on line breaks, strips each line's bullet, inserts them joined by `\n• `, then re-bullets the whole value.
- Any typing re-bullets every line (`bulleted`).

Validation and save (MyQuestionDialog.tsx:44-66): all errors computed at once; each shows under its field (red border, announced); focus moves to the first invalid field in order q, a, points. Editing a field clears its error. Save is single-flight: a second submit while saving is ignored; the dialog stays open until the write commits, then closes (MyQuestions.test.tsx:96-123). Saved difficulty and topic as chosen (`topic` omitted when `No topic`).

### 7.2 Storage, numbering, deletion

- `saveMine(draft)` (progress.ts:840-861): validates through `readMine` (throws `A question needs its wording and a difficulty.` if invalid). New: id `my-{max existing number + 1}` computed against the latest stored data at commit time; `number = "MY-{n}"`. Numbers of deleted questions can be reused (deleting the highest number makes it the next number again). Edit: keeps id, number and original `at`; an edit of a question deleted elsewhere is dropped. Not optimistic: the UI updates once committed.
- `deleteMine(id)` (progress.ts:880-904): removes the question and its note, star, tag, drill record and (merge side) focus entry; removes its id from every set's items; removes its log entries; logs `mine-delete`.
- Delete flow (QuestionDetail.tsx:779-791): confirm dialog title `Delete {MY-n}?`, body `It goes from this browser with your note, marks, sets and drill history on it.`, buttons `Cancel` / `Delete`. After deleting, Back behavior runs (returns to the list it came from).

### 7.3 Where own questions appear

- My questions tab (all, by number).
- All questions in their chosen topic, after the bank questions of that topic (counted in that topic's chip count), searchable there, labeled `Yours` on the meta line.
- Sets (can be added from the question's More menu; `questionsByIds` resolves own ids).
- Not on Your list; never pass a Frequency filter; never pass a concept filter.
- Question page works the same except: no section crumb, More menu shows Edit/Delete instead of Report, and the drill offers no "open in Coach" hand-off.

---

## 8. Study sets

StudySets.tsx. Route: `/questions?list=sets` (list), `/questions?list=set&set={id}` (one set), `/questions/{N}?list=set&set={id}` (stepping).

### 8.1 List of sets

StudySets.tsx:150-202
- Order: `setsByDate`: by `at` (creation time) **newest first** (progress.ts:934). Renaming does not change `at`.
- Empty: title `No study sets yet`, body `A set is your own list of questions to practice in order. Make one with AI, or open any question and choose Add to set from its ⋯ menu.`, single button `Make a set with AI` (Coach mark icon). No "New set" button in the empty state (StudySets.test.tsx:78-82).
- Non-empty: buttons right-aligned `New set` (secondary) and `Make a set with AI` (primary); then list (accessible name `Your sets`), each row: name; meta `"{n} question(s)"` (n = resolvable items) + ` · Made by the Coach` if `by: "ai"` + ` · {relativeDay(at)}`; chevron. Tap → the set.
- `relativeDay(t)` (utils.ts:61-68): day difference by local midnights; ≤0 `Today`, 1 `Yesterday`, <7 `{n} days ago`, else `MMM d` in en-US (e.g. `Oct 3`).

### 8.2 One set

StudySets.tsx:77-148
- Back button `All sets` (chevron) → list of sets.
- Missing id: `This set no longer exists`.
- Header: name (h2), meta `"{n} question(s)"` + ` · Made by the Coach`; `Practice in order` (play icon, only when it has questions) → opens its first question in set mode; `Set actions` menu: `Rename…`, `Delete…`.
- Empty set: title `No questions in this set yet`, body `Open any question and choose Add to set from its ⋯ menu.`, button `Browse questions` → `/questions` (Your list).
- Otherwise the questions **in set order** as QuestionRows (no filters, sort, search or paging; accessible list name = set name). Opening one pushes `/questions/{N}?list=set&set={id}`.
- Studying: the question page walks the set in its order (section 6.1). Back returns to the set.

### 8.3 Create, rename, delete

- `New set` / `Rename…` → NameDialog (StudySets.tsx:211-259): title `New set` / `Rename set`; field `Name` (required, max 60, placeholder `e.g. Before Friday’s superday`); `Cancel`, `Save`. Empty after trim → nothing happens (dialog stays). Saves trimmed. New set → navigate to it.
- `saveSet({id?, name, items?, by?})` (progress.ts:908-917): new id = `{Date.now() base36}-{5 random base36 chars}`; keeps existing items/at on rename; `at` = creation time; validates via `readSets` (throws `A set needs a name.`).
- `Delete…` → confirm title `Delete “{name}”?`, body `The set goes; its questions, and your marks and notes on them, stay.`, `Cancel` / `Delete` → `deleteSet` (logs `set-delete` with the set id) and replace-navigate to the list of sets (`?list=sets`).

### 8.4 Add to set dialog (from a question's More menu)

StudySets.tsx:263-326. Title `Add {number} to a set`.
- One checkbox row per set (newest first): name and `"{n} question(s)"` (raw `items.length`). Checked when the set contains the question. Toggling applies **immediately** via `toggleInSet` (progress.ts:922-932): add appends to the **end**; remove deletes it; logs `set-add` / `set-remove` with `set`.
- `New set` field (placeholder `Name it`, max 60) + `Add` button (submit): creates a set named the trimmed text containing just this question, clears the field, dialog stays open (the new set appears checked). Empty → nothing.
- `Done` closes.
- Ordering: there is no reorder UI; order is insertion order. Removal from a set happens only by unchecking here (or deleting an own question).

### 8.5 Make a set with AI

StudySets.tsx:332-506
- Dialog title `Make a set with AI`. Fields: `What do you want to practice?` (required, 3 rows, max 1000, placeholder `e.g. LBO basics for a first-round interview`, hint `The Coach picks questions from the bank and orders them from foundations to advanced.`); `Questions` select 10/20/30 (default 10); `Mix` select `Technical` (`technical`, default), `Full interview` (`full-interview`), `Behavioral & fit` (`behavioral`). Buttons `Cancel`, `Make set` (busy: `Making your set…`, also announced).
- Request: `POST /coach-api/study-playlists/generate`, JSON headers, same-origin credentials, no cache, body `{ schemaVersion: 1, requestId: <UUID>, description: <trimmed>, count, shape: { kind }, catalogVersion }`. `catalogVersion` comes from `runtime/coach/src/data/questionBankCatalog.lock.json` on the web; the native app reads it at run time from `GET /coach-api/study-playlists/status` (`CatalogVersion`). Cancelled if the dialog closes.
- Success: response `title` (string) and `questionIds` (numbers like `ACC-12`), mapped to ids via `questionByNumber`, unknown dropped. Saved as a set `{name: title, items, by: 'ai'}`; dialog closes; navigate to the set.
- Failures (shown in an alert, nothing saved, button re-enabled):
  - network error or unreadable body: `Couldn’t reach the Coach, so no set was made. Check your connection and try again, or add questions to a set yourself.`
  - HTTP error with `code`: `unavailable` / `forbidden` / unknown: `The Coach’s AI isn’t available right now, so no set was made. Try again later, or add questions to a set yourself.`; `rate_limited`: `The Coach is busy. Wait a minute and try again.`; `insufficient_candidates`: `Not enough questions match that. Describe it more broadly, or ask for fewer questions.`; `stale_catalog`: `The Coach is using a different version of the questions. Reload the page and try again.`
  - OK but no title or no mappable ids: `The Coach’s answer couldn’t be read, so no set was made. Try again.`

---

## 9. Report a problem

ReportProblem.tsx. Bank questions only.
- Dialog title `Report a problem with {number}`, width 440.
- `What’s wrong?` radio group (required): `Incorrect answer` (`incorrect`), `Unclear explanation` (`unclear`), `Typo or formatting` (`typo`), `Something else` (`other`).
- `Note (optional)` textarea, 3 rows, max 500; hint `Up to 500 characters. Leave out names and anything confidential.`
- Buttons `Cancel`, `Send` (while sending: `Sending…`, not re-submittable). Submit without a reason does nothing.
- Request (ReportProblem.tsx:41-87): `POST /coach-api/question-reports`, headers `Accept: application/json`, `Content-Type: application/json`, `Idempotency-Key: {clientSubmissionId}`; same-origin credentials; 15 s timeout. Body:

```json
{
  "protocolVersion": 1,
  "report": {
    "clientSubmissionId": "<uuid>",
    "targetType": "question",
    "targetId": "ACC-3",
    "reportCatalogVersion": "sha256:…",
    "reason": "unclear",
    "details": "<note trimmed>",
    "clientCreatedAt": "<ISO 8601 now>",
    "deliveryPseudonym": "<per-device uuid>"
  },
  "client": { "application": "wsp-interview-prep", "version": "1.0.0" }
}
```

- `clientSubmissionId`: reused on retry while reason and (untrimmed) note are unchanged; a new UUID when either changes (ReportProblem.tsx:102, 130-132).
- `deliveryPseudonym`: UUID stored under `wsp-report-pseudonym`, created on first report; a fresh one each time if storage fails.
- Result mapping: 201 + `status: "accepted"` or 409 + `status: "duplicate"` → sent; 429 → rate-limited; 400/422 → rejected; network/timeout → network; anything else (503, 404, …) → unavailable.
- Sent: status text `Report sent. Thanks for flagging {number}.` and a `Done` button.
- Failure alert: `Couldn’t send the report. ` + one of: `Reporting isn’t available here right now. Try again later.` / `Too many reports from this browser for now. Try again later.` / `The report service didn’t accept it. Check the note and try again.` / `Check your connection and try again.` Form stays filled for retry.

---

## 10. Copy catalog (exact strings)

List page: `Questions` · `Preparing for` · `Role` (a11y) · `Your list` · `All questions` / `All` · `My questions` / `Mine` · `Sets` · `Paper LBO` · `Topic` · `All topics` · `Search your list` · `Search all questions` · `Clear search` · `Mastered` · `Weak` · `Starred` · `Questions you marked mastered` · `Questions you marked weak` · `Your saved questions` · `Filters` · `Filters ({n} on)` · `Frequency` · `Difficulty` · `Score` · `Sort` · `Filter by` · `Sort by` · `Clear all` · `Remove {label}` · `Testing: {concept}` · `Always asked` · `Usually asked` · `Sometimes asked` · `Easy` · `Medium` · `Hard` · `Not drilled` · `<5` · `5–7` · `8–10` · `Score {band}` · the 8 sort labels (4.4) · `No matches in {topic}.` · `Also in other topics` · `{n} question` / `{n} questions` · `Show` · `per page` · `{from}–{to} of {total}` · `Previous page` · `Next page` · `Page {n}` · `Pages` (a11y) · empty-state strings (4.6) · `Search all questions` · `Clear filters`.

Row: `Last score {n}/10` · `Your note` · `{n} wordings` · `Also asked as` · `Yours` · `Mark as mastered` / `Mark as weak` · `Unmark mastered` / `Unmark weak` · `Star` / `Unstar` · `Star question` / `Unstar question` · `Open question` · `Open question {number}` · `Ideal answer` · `Answer for {number}` (a11y).

Question page: `Questions` · `Back to Questions` (a11y) · `Contents` · `Breadcrumb` (a11y) · `Shortcuts` · `Keyboard shortcuts` · `Previous or next question` · `Reveal or hide the answer` · `Close the Coach` · `Reveal answer` · `Hide answer` · `Key points to remember` · `Watch out: ` · `Your note` · `Full answer` · `Ideal answer` · `Ask Coach` · `Ask Coach about this question` · `More` · `More actions` · `Leave a note` · `Edit your note` · `Add to set…` · `Report a problem` · `Edit question` · `Delete question` · `Back` · `Next` · `Back to the previous question: {q}` · `Next question: {q}` · `Previous and next question` (a11y) · `{i} of {n}` · `Browsing:` · `Show all in {scope}` · `Your list: {topic}` · `Set: {name}` · `Close contents` · `Find a question or number` · `Find a question` · `No starred questions in this list yet.` · `No question matches that.` · `Covered in study session:` / `Covered in study sessions:` (hidden).

Note dialog: `Your note on {number}` · `Note` · `What to remember, a mistake you made, how you'd say it…` (straight apostrophe in source) · `Private to you and saved on this device. The Coach sees it when you practice this question.` · `Delete note` · `Cancel` · `Save` · `Close` (dialog close, a11y).

My questions: `No questions of your own yet` · `Add ones from your interviews or notes. They work like the bank’s: reveal the answer, drill it with the Coach, mark it and leave notes.` · `Add question` · `{n} question, private to you` / `{n} questions, private to you` · `Add a question` · `Edit {MY-n}` · `Question` · `As an interviewer would ask it` · `Answer` · `The answer you’d give in the interview` · `Key points` + `(optional)` · `• What the interviewer listens for` · `Up to 5, one per bullet. Drills score your answer on them.` · `Difficulty` · `Topic` + `(optional)` · `No topic` · `Private to you and saved on this device. With a topic, it’s also listed there.` · `Write the question.` · `Write the answer you’d want to give.` · `Up to 5 key points, one per bullet.` · `Keep each key point under 200 characters.` · `Delete {MY-n}?` · `It goes from this browser with your note, marks, sets and drill history on it.` · `Delete`.

Sets: all strings in section 8, plus `Your sets` (a11y), `Set actions`, `Rename…`, `Delete…`, `All sets`, `Practice in order`, `Made by the Coach`, `Today`, `Yesterday`, `{n} days ago`, `New set`, `Rename set`, `Name`, `e.g. Before Friday’s superday`, `Add {number} to a set`, `Name it`, `Add`, `Done`, `Browse questions`, `This set no longer exists`, `No questions in this set yet`, `Make a set with AI`, `What do you want to practice?`, `Questions`, `Mix`, `Technical`, `Full interview`, `Behavioral & fit`, `Make set`, `Making your set…`.

Report: all strings in section 9.

Depth (profile menu): `Depth` · `Focused` · `Comprehensive` + details (1.3) · `Questions, your plan and Progress follow this role.`

---

## 11. Parity test cases worth porting to Swift Testing

Pure-logic cases (inputs → expected outputs). UI-only tests are listed last with the behavior they lock.

### relevance.test.ts
1. Data coverage (lines 14-22): 6 roles; 2,104 bank questions; every question has a tier in {always, usually, sometimes, never} for every role; `askTierOf("Investment Banking", ACC-1) == always`.
2. Depth mapping (24-31): for every question and IB: `tierOf(focused) == t if t ∈ {always, usually} else other`; `tierOf(comprehensive) == other if t == never else t`.
3. IB list sizes (33-41): `yourList(IB, focused)`: 28 always, 287 usually, 0 sometimes; flat 315; `yourListFlat(IB, comprehensive)` = 315 + 1,319 = 1,634.
4. Legacy URL tiers (43-49): `list=yours&tier=must-know` → tiers `[always]`; `tier=essential` → `[usually]`; `questionsUrl(read("list=yours&tier=must-know&score=none")) == "/questions?list=yours&tier=always&score=none"`.

### questionOrder.test.ts (lines 44-126)
Oracle test: for every role × query × filter × sort, `orderQuestions(filter(matchesSearch))` must equal a frozen reference comparator applied to a reference search.
- Corpus: all bank questions + two synthetic own questions: `{id: my-one, number: MY-2, q: "Équity ETFs and swaps", a: "synthetic answeronlyneedle", difficulty: easy}` with topic Accounting, and `{id: my-two, number: MY-10, q: "Cash flow", a: "CAPEX and DCF", difficulty: hard}` with no topic.
- Drills: for every corpus item at index i with `i % 3 != 0`, enumerate those items as k = 0,1,2…: record `{at: k, verdict: almost, attempts: [{at: k, verdict: almost, points: 10 points where the first (k % 11) are hit and the rest missed}]}`.
- Starred = index % 7 == 0; weak = index % 11 == 0.
- Queries: `""`, `net income`, `ETF`, `SWAPS`, `ACC-12`, `ACC-2`, `"  cash  "`, `$100`, `answeronlyneedle`, `Équity`, `CAPEX`, `zzzznotfound`, the first variant of the first 3 questions that have variants, and `a[20..<40]` of every 401st corpus item.
- Reference search: `normalize("{number} {q} {variants…} {a}").contains(normalize(query.trim()))`.
- Filters: none; focused tier == always; difficulty == hard; score band == none; starred or weak.
- Reference comparator: identical to section 4.4 using `localeCompare(…, {numeric: true})` and depth focused.
- Swift note: needs `normalize` with ASCII `\b` semantics and numeric string compare (`String.compare(_:options: [.numeric])` matches for these ASCII numbers).

### FilterControls.test.tsx (UI, lines 5-44)
Keyboard menu: ↓ on `Filters` opens and focuses the first facet; ↑ wraps to the last; → opens its options; Enter on `Easy` calls toggle(`difficulty`, `easy`); Escape returns focus to the `Difficulty` row; Escape again closes and focuses `Filters`. Port as a UI test if the native menu supports hardware keyboard navigation.

### StudySets.test.tsx
1. Add to set (15-31): with set "Tonight" = [ACC-2], adding new set "Superday" from ACC-5's dialog creates items `[ACC-5]` and shows it checked; checking Tonight → `[ACC-2, ACC-5]` (appended); unchecking → `[ACC-2]`. Pure-logic port: `toggleInSet` append/remove and `saveSet(name, items:[id])`.
2. Order (33-53): set "Mixed" = [VAL-3, ACC-1, ACC-6] lists in that order; `readQuestionView("list=set&set=ID").set == ID`; Practice in order → `/questions/VAL-3`, `1 of 3`; Next → `/questions/ACC-1?list=set&set=ID`, `2 of 3`.
3. Rename and delete (55-76): rename to "New name" updates heading; Delete… then Cancel keeps 1 set; Delete… then Delete → 0 sets and URL `?list=sets`.
4. Empty (78-82): only one button, `Make a set with AI`.
5. AI success (92-123): response `{title: "LBO basics", questionIds: ["LBO-2","ACC-1"]}` → one set `{name: "LBO basics", items: [id(LBO-2), id(ACC-1)], by: ai}`; URL `?list=set&set={id}`; request URL `/coach-api/study-playlists/generate`; body `{schemaVersion: 1, description: "LBO basics" (trimmed from "  LBO basics "), count: 10, shape: {kind: "full-interview"}, catalogVersion: /^sha256:[0-9a-f]{64}$/, requestId: /^[0-9a-f-]{36}$/}`.
6. AI failures (125-150): network error → alert containing `Couldn’t reach the Coach`, `Make set` still present, 0 sets; 503 `{code: "unavailable"}` → alert containing `AI isn’t available right now`, 0 sets.

### MyQuestions.test.tsx
1. (9-17) `questionsByIds([ACC-1 id, my-1, "my-99"])` → numbers `[ACC-1, MY-1]` (unknown dropped, own resolved). First saved own question gets `my-1` / `MY-1`.
2. (19-94) Flow: empty state text; submitting empty shows `Write the question.` as the Question field's description and focuses it; key points typing `Dividends⏎⌫⏎Cost of equity` yields `• Dividends\n• Cost of equity` and stores `["Dividends","Cost of equity"]` under `mine["my-1"].keyPoints`; list shows `MY-1` and `1 question, private to you`; it is listed in Valuation with `Yours`; opening gives `/questions/MY-1`; More menu has no `Report a problem`; edit shows bullets restored; Enter then paste `- Payout ratio\n* ROE` yields `• Dividends\n• Cost of equity\n• Payout ratio\n• ROE`; renaming to "Value a bank" updates the title; delete confirm `Delete MY-1?` → back to `/questions` (My questions) and the empty state.
   Pure-logic ports: `bulleted`, `unbullet`, `pointsOf`, paste transform, Enter/Backspace transforms, `readMine` validation.
3. (96-123) Save is single-flight and the dialog closes only after the write commits.

### QuestionDetail.test.tsx
1. (43-62) Reveal toggle: answer starts hidden/inert; tap → `Hide answer`, focus stays on the toggle; Space hides; Enter shows again.
2. (83-143) Card: focus starts on the h1; control order Reveal, Mastered, Star, Weak, Ask Coach; breadcrumb shows `ACC-5`, tapping `Accounting` calls onTopic once; no score text; **Mastered then Weak → Weak pressed, Mastered unpressed** (mutual exclusivity); `1 of 2`, Back disabled, Next calls go(1); Ask Coach opens the Coach dialog with message placeholder `Type your answer…`; closing returns focus to Ask Coach.
3. (145-170) Wide (≥1024): Coach non-modal; Escape closes from inside or from the card; focus back to Ask Coach.
4. (172-195) Resize: from 340, ← → 356 stored in `coach-panel-width`; End → round(window width × 0.6); Enter → default, key removed. Pure logic: `fit(width) = min(max(340, round(0.6·W)), max(340, round(width)))`.
5. (197-214) More menu order: `Leave a note`, `Add to set…`, `Report a problem`; it opens `Report a problem with ACC-5`.
6. (216-229) Note saved via dialog appears in region `Your note` after reveal; menu then reads `Edit your note`.

### ReportProblem.test.tsx (also worth porting)
1. (19-41) 201 `{status: accepted}` → `Report sent.`; body matches section 9 with `targetId: "ACC-3"`, `reason: "unclear"`, details as typed; `Idempotency-Key` header equals `report.clientSubmissionId`.
2. (43-50) 503 → alert `Couldn’t send the report. Reporting isn’t available here right now.`; never shows sent.

### Additional pure functions to unit-test natively (no web test exists)
- `normalize` (4.1) examples: `ETFs`→`etf`, `Swaps`→`swap`, `is`→`is`, `class`→`clas`, `Équity`→`équity`, `$100`→`$100`.
- `pageNumbers(page, count)`: (1,1)→[1]; (1,10)→[1,2,gap,10]; (5,10)→[1,gap,4,5,6,gap,10]; (2,3)→[1,2,3]; (10,10)→[1,gap,9,10].
- `relativeDay`: same day → Today; previous local day → Yesterday; 3 days → `3 days ago`; 7+ → `Oct 3` style.
- `outOf10` / `scoreBandOf`: [hit,partial,missed] → round(5) = 5 → `5-7`; helped with all hit → 4 → `0-4`; empty points → no score → `none`.
- `toggleTag`: none→mastered; mastered+mastered→none (log untag); mastered+weak→weak.
- `readQuestionView` / `questionsUrl` round trips, including `difficulty=hard,easy` → `[easy]`, `tag=weak,mastered` → `[mastered, weak]`, `page=0` → 1, `list=set` without `set` → `''`.
- `recordReveal` dedupe within 60 s.
