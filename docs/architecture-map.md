# App map and performance review

2026-11-01, on `claude/home-bento` (d58ee21c). Read-only review: code, git, and live GETs against
https://resume-builder-mbce.onrender.com (sizes are on the wire, Brotli). Nothing was profiled
fresh; launch samples are from 2026-10-31. **V** = verified in code or measured, **S** = suspected.

_Checked against `03e13f09` (the release branch) on 2026-11-08: code references, the ranked gains and the done marks below were re-read; measured sizes and timings were not re-measured._

## System map

```
                         ┌──────────────────────── Browser (web) ────────────────────────┐
                         │ React 19 SPA (Vite)   progress: localStorage "question-progress"│
                         │ Coach iframe (frozen 8.9 MB bundle, IndexedDB)                  │
                         │ Resume Builder iframe (resume-builder/app, SuperDoc)            │
                         └───────────────┬────────────────────────────────────────────────┘
 iPhone / iPad / Mac app ───────────────►│ HTTPS — Render's edge: Brotli, HTTP/2–3, cache
 (Apple/, SwiftUI, Swift 6)              ▼
                         ┌──────────── Gateway  resume-builder/server.py (Python) ─────────┐
                         │ serves dist/ (hashed assets, immutable 1 yr), /resume-builder,  │
                         │ /coach/, fonts · owns /api/voice*, /api/reports, /api/events,   │
                         │ /api/tracker, /coach-api/live · per-visitor (IPv6 by /64) + daily admission limits  │
                         └──┬──────────────────────┬──────────────────────┬────────────────┘
          /api/drill|session|interview|plan       /coach-api/*            /api/* (Resume)
                            ▼                      ▼                      ▼
              Interview API (Node,      Coach engine (Node,        Resume engine (Python,
              dist-api/server.mjs)      runtime/coach)             runtime/resume, Playwright)
                            └──────────────┬───────┴──────────────────────┘
                                           ▼
                     DeepSeek (all app AI: v4-pro "expert", v4-flash) · OpenAI (voice only,
                     gateway key) · Brave (Coach search) · Gemini (job search) · Postgres (owner
                     reports/usage, off until DATABASE_URL is set)
```

| Piece                      | What it is                                                                                                                                                                                                                                   | State                                                              |
| -------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| `src/`                     | The web app. Routes are lazy; React is its own chunk; questions are build-time virtual modules (`scripts/question-data.mjs`): an eager **index** (no answers) and lazy **answers**                                                           | Progress in the browser only, no accounts                          |
| `server/` + `api/`         | Prompts, schemas, the DeepSeek call (`server/deepseek.ts`); `server/http.ts` routes                                                                                                                                                          | Stateless; every AI turn carries the student model                 |
| `resume-builder/server.py` | The one public process: static files, proxies (a loopback connection per call, streamed in 64 KiB), limits, voice                                                                                                                            | Starts the three children (`scripts/start-workspace.py`)           |
| `coach/`, `runtime/`       | Frozen Coach bundle; packaged Resume and Coach engines (pinned upstream + patches)                                                                                                                                                           | Changed only through patches                                       |
| `Apple/`                   | Native app: `RootView` → `AppShell` (TabView on iPhone, split view on iPad/Mac) → features. `@MainActor @Observable` stores (`Shared/Persistence`), pure rules (`Shared/Logic`), an immutable `Catalog` decoded from a 3.3 MB `content.json` | Progress in an app file, written in the background (`StoreWriter`) |
| Widget                     | Question of the day from a 180 KB list built at build time, same pick as Home                                                                                                                                                                | No progress                                                        |
| Deploy                     | Push `career-workspace-release` → Render Docker build → gateway + 3 children (ready within 90 s)                                                                                                                                             | Live at review: 10aac24f; release branch is now 03e13f09 (live not re-checked)                                                     |

### Key flows

| Flow                  | Path                                                                                                                                                      | Where time goes                                                                                     |
| --------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| Web first load (Home) | HTML → `index.js` 226 KB + `react-vendor` 69 KB + CSS 28 KB → Home chunk 27 KB → question index 275 KB                                                    | ~625 KB before Home has data; Home's chunk starts only after `index.js` runs (one extra round trip) |
| Web drill / reveal    | lazy `questions` (all 1,852 answers) 502 KB → `POST /api/drill` → DeepSeek (non-streamed JSON, 25 s budget)                                               | The answer download on first use, then the model                                                    |
| Web Coach             | `/coach/` 3.29 MB on first visit (ETag after) → `/coach-api` → DeepSeek, streamed                                                                         | The first-visit download                                                                            |
| Native launch         | fonts → all stores built (Progress file read **on the main thread**) → blank page → `Catalog` decoded off the main thread (33 ms Release sim) → Home body | Home's body (18 ms Release / 55 ms Debug, light data) and the progress read                         |
| Native answer saved   | one `Progress.State` write → every view reading it re-renders → Home recomputes readiness, badges, focus, counts, mocks                                   | Grows with the student's history                                                                    |

## Already right (don't chase)

Brotli and HTTP/2–3 at the edge; immutable hashed assets, `no-cache` + ETag HTML; lazy routes with
idle prefetch; answers split from the eager index; Question Bank paged at 50 (web) and a lazy
`List` (native); catalog decoded off the main thread; background coalesced saves; Spotlight
indexes once per content stamp; badge checks detached and cancellable; DeepSeek prompts shaped for
its prefix cache; retries capped; analytics batched.

## Ranked gains

| #   | Side   | Gain                                                                                                                                                                                                        | Fix                                                                                                                                                                       | Effort / risk                                | Evidence                                                |
| --- | ------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------- | ------------------------------------------------------- |
| 1   | iPhone | ~~Every saved answer recomputes Home's whole rule stack in `body`~~ **Done:** Home's data is worked out off the main thread after the first view; badges reuse Home's readiness and build their scores once | Measured (Debug, every question drilled): Home 200 ms per save on the main thread → ~0; badges 54 → 16 ms. The per-role list cache wasn't worth it (`yourList` is 1.3 ms) | Done                                         | V `HomeView.swift`, `Badges.swift`                      |
| 2   | iPhone | ~~Question Bank search re-filters all 1,852 per keystroke~~ **Done:** the byte search is `memmem` (`Utils.includes`) in all six searches                                                                    | Search 163 → 15 ms per keystroke (Debug); no debounce needed                                                                                                              | Done                                         | V `Utils.swift`, `QuestionBankView.swift:193`           |
| 3   | iPhone | Coach streaming re-renders the whole conversation and re-parses Markdown per token (O(n²))                                                                                                                  | Put the streaming reply in its own view; coalesce chunks to ~20 per second                                                                                                | S–M / low                                    | V `ChatView.swift:519`                                  |
| 4   | iPhone | ~~The daily reminder runs a full Home compute on every write~~ **Done:** `HomeData.nextTitle` skips the mock links                                                                                          | 37 → ~7 ms per save (Debug; estimated from readiness at 6 ms, not timed alone)                                                                                            | Done                                         | V `StreakMoments.swift:179`                             |
| 5   | Web    | First drill or answer reveal downloads all answers (502 KB)                                                                                                                                                 | One answers module per section (~20 KB), loaded by the question's section                                                                                                 | M / medium                                   | V live chunk; `aiTransport.ts:72`                       |
| 6   | Web    | Home waits an extra round trip for its own chunk                                                                                                                                                            | Add the Home chunk to the gateway's `Link` preload (the manifest lookup exists)                                                                                           | S / low                                      | V `server.py:57-70`, `App.tsx:47`                       |
| 7   | Web    | Path pictures: 8 PNGs, 137–209 KB each (1.47 MB), drawn ≤ 200 px wide                                                                                                                                       | Resize to 2× and ship WebP (~20 KB each); add width/height/`decoding="async"`                                                                                             | S / low                                      | V `src/assets/path/`                                    |
| 8   | Web    | Next-step picks (up to 3 a day on Home) run on the slow `pro` model                                                                                                                                         | Pass `DEEPSEEK_MODELS.flash` after an `npm run qa` comparison (CLAUDE.md)                                                                                                 | S / low–medium                               | V `nextStep.ts:39` uses the `expert` default; latency S |
| 9   | Web    | Home recomputes readiness, the learner model (3×) and per-role lists per render. Partly done: `learnerModel` is in a `useMemo` at `Home.tsx:327, 381, 930`, though each of the three components still builds its own copy                                                                                                                             | `useMemo`/module caches as in #1                                                                                                                                          | S / low                                      | V `Home.tsx`, `relevance.ts:53`                         |
| 10  | Web    | The bundle gate can't catch regressions: baseline 912 KB vs a real 250 KB                                                                                                                                   | Set the baseline near 250 KB                                                                                                                                              | S / none                                     | V `check-bundle.mjs:36`                                 |
| 11  | Both   | Progress writes re-read and re-validate the whole blob (web) / the store reads it on the main thread before the first frame (native)                                                                        | Skip the in-lock reload unless another tab wrote (web); validate only when the file's version changed, then load async (native)                                           | M / medium–high (keep every data-loss guard) | V structure; cost S                                     |
| 12  | Web    | Inter from Google Fonts blocks first paint on a cold connection                                                                                                                                             | Self-host a Latin-subset woff2 with preload                                                                                                                               | S–M / low                                    | V `index.html:25-28`; cost S                            |
| 13  | Ops    | If Render's plan sleeps, the first AI call waits for a Docker boot                                                                                                                                          | Paid plan or a `/healthz` keep-alive                                                                                                                                      | S / cost                                     | `render.yaml` says `free`; live plan not verified       |
| 14  | Small  | Web `QuestionRow` not memoized (matters at 500 per page; still true, `QuestionRow.tsx:22`); ActionMenu measures its rows twice (not re-checked). ~~native `AnyView` on the shell~~ gone from `AppShell.swift`; ~~voice Orb at full frame rate~~ now `TimelineView(minimumInterval: 1/30)` in `DrillPanel.swift:1100`                                                   | `memo`, generic closure, `TimelineView(minimumInterval: 1/30)`, one measure                                                                                               | S / low                                      | V / S                                                   |

## ADR-001: Make Home's derived data cheap

**Status:** Accepted (2026-11-01, measured) · **Deciders:** owner

**Context.** On both platforms Home rebuilds readiness, badges, focus areas, counts and mock
suggestions from the whole progress state on every change, several times over. The inputs that
never change for a role (the role's question lists, tiers, topic order) are recomputed too. Cost
grows with the student's history; it's the main source of hitches after an answer is saved.

|            | A: Cache static per-role data                                | B: Memoize per state change                                      | C: Split observed state                                          |
| ---------- | ------------------------------------------------------------ | ---------------------------------------------------------------- | ---------------------------------------------------------------- |
| What       | Role lists, tiers and topic orders cached per catalog + role | Build `HomeData` once per progress revision, reuse across bodies | Separate drills, log, notes… so a write only touches its readers |
| Complexity | Low (pattern exists: `Syllabus`)                             | Medium (a small model keyed on a revision)                       | High (store and every reader)                                    |
| Gain       | Removes most per-call scans                                  | Removes duplicate full computes                                  | Fewer re-renders everywhere                                      |
| Risk       | Low: pure functions, data never changes per catalog          | Low–medium: stale data if the key misses an input                | Medium: wide refactor                                            |

**Decision.** Measured first: A barely matters (the role's list costs 1.3 ms); the cost is the
dynamic rules (badges, mock suggestions, weak spots). So: work Home's data out off the main thread
(B, keyed on progress, role and content, the page showing the last data until the new one lands),
plus two cheap dedupes (badges reuse the report and build their scores once). C stays parked.

**Consequences.** Easier: Home, the Question Bank and the Coach stay smooth as history grows.
Harder: a cache key that forgets an input shows stale data, so each key names every input. Revisit
C if a heavy-user profile still shows broad re-renders.

## Suggested order

1. ~~Native #1, #2, #4~~ done 2026-11-01. Web #9 next on the web side.
2. Native #3 (Coach streaming).
3. Web #6, #7, #10 (small, safe), then #5.
4. Web #8 after the QA comparison; #11 and #12 when there's time; #13 is a hosting decision.

## Sources

[`resume-builder/server.py`](../resume-builder/server.py) (gateway) ·
[`scripts/start-workspace.py`](../scripts/start-workspace.py) ·
[`server/deepseek.ts`](../server/deepseek.ts) ·
[`scripts/check-bundle.mjs`](../scripts/check-bundle.mjs) ·
[`render.yaml`](../render.yaml) and [`Dockerfile`](../Dockerfile) ·
[`Apple/Features/Home/HomeView.swift`](../Apple/Features/Home/HomeView.swift) ·
[`Apple/Shared/Persistence/`](../Apple/Shared/Persistence/)
