# Combined workspace: hosting, packaging and voice

How the interview app, Resume Builder, Networking and Coach are packaged into one workspace, run
locally and hosted. Navigation and features are described in `README.md` and
`docs/PRODUCT_OVERVIEW.md`; the sidebar is defined in `src/data/nav.ts`.

## Repository and hosting

- Source of truth: the private `clementeschuster74-ops/wsp-career-prep` repository, branch
  `career-workspace-release`.
- Render service `resume-builder` (in "Muffin's workspace", 512 MiB instance, Docker) builds from
  that branch and **auto-deploys every push**. It replaced the earlier Resume Builder service and
  kept its URL and provider settings.
- `render.yaml` is an optional Blueprint for a separate new free service. Do not apply it to the
  existing service.
- `WORKSPACE_PUBLIC_ACCESS=true` disables the browser login prompt while keeping Host, Origin and
  path checks and server-only provider keys. The app and AI endpoints are public, so provider usage
  is billed to the service's accounts. Saved resumes, contacts and conversations stay in each
  visitor's browser. Setting it to `false` restores the optional login. Hosted Gmail is disabled.
- Memory: native document PDF rendering once exceeded 512 MiB on the live instance (2026-10-06).
  The mitigations are in the README's Render section and `docs/backend-optimization.md`; only the
  live workload proves the budget is safe.

## Packaging

- The app's source is `src/**`. Rebuild generated output with
  `npm run build && npm run build:single && npm run build:api`.
- Resume Builder comes from the upstream checkout `~/Desktop/render-deploy-wsp`.
  `scripts/build-resume.mjs` copies its public allowlist, approved assets and notices, then
  applies asserted integration transforms. The packaged public files are hashed in
  `resume-builder/manifest.json`; 4 entries (`app.js`, `index.html`, `state.mjs`,
  `wsp-ats-score.mjs`) do not match their files, as at 57b62a8, and regenerating them needs
  `npm run build:resume`, an owner decision.
- Coach comes from the "WSP - HTML" release (revision
  `e99e7d79a6f07fd5727017e08e7309968c20a5ad`). `scripts/build-coach.mjs` verifies the keyless
  standalone artifact's hash before packaging it; `coach/provenance.json` records the hashes.
  The Coach uses only the main Question Bank: the build generates its question data from
  `src/data/questions` (`scripts/coach-questions.mjs`), so rebuild it after the questions change.
- `scripts/package-runtime.mjs` copies the backend engines into `runtime/` and records their
  hashes in `runtime/manifest.json`; it verifies the source and generated frontend first.

## Local workspace

`Start WSP Workspace.command` (or `npm run start:workspace`) starts whatever is missing without
replacing running processes:

| Service           | Port                                                         |
| ----------------- | ------------------------------------------------------------ |
| Workspace gateway | first free of 18897–18906, saved in `.workspace-port`        |
| Resume engine     | 18895                                                        |
| Interview API     | 18896                                                        |
| Coach             | 4195 (the original Books-enabled app on 4194 stays separate) |

Browser storage is per origin, so data saved on one port is not visible on another; use the
export/import tools to move it deliberately. Opening `WSP Interview Prep.html` directly
(`file://`) works for the interview content; the embedded modules need the HTTP workspace.

## Voice lifecycle

DeepSeek is the AI Coach's brain: Chat (the Coach runtime's `/api/coach`), study sessions
(`/api/session`) and mock interviews (`/api/interview`, scoring still rule-anchored), all through
`server/deepseek.ts` except Chat. Voice is OpenAI GPT-Live (`gpt-live-1`) over WebRTC with **client
delegation**: it only listens and speaks, and hands each turn back to us for DeepSeek to answer.
Voice is in the AI Coach's Chat, study sessions and mock interviews, and in the Resume Builder's
Coach (the same engine and orb, bundled by `npm run build:resume`); Question Bank drills and mock
setup use the browser's speech recognition, and ElevenLabs reads their replies when configured,
otherwise the browser's voice (`src/lib/speech.ts:145-259`). Gemini live voice was removed; Resume Builder's Gemini dictation and
other Gemini features are unchanged.

- **Session start**: the browser engine (`src/lib/liveVoice.ts`) sends its SDP offer to the gateway,
  `POST /coach-api/live/session` (`resume-builder/live_voice.py`). The gateway calls
  `POST https://api.openai.com/v1/live/sessions` with `OPENAI_API_KEY` and the prompt for the
  request's `mode` (`chat`, `study`, `mock` or `resume`; the last three relay every turn and say the
  reply as written), and
  returns only the session ID and SDP answer. The key never reaches the browser. Locally the
  launcher passes `OPENAI_API_KEY` from the project's `.env` to the gateway process only; on Render
  it is a service environment variable.
- **Delegation in a study session, mock interview or the Resume Coach**: the engine takes what the
  candidate said since the last turn and runs the screen's own typed turn with it (`/api/session`,
  `/api/interview` or the Resume Coach's message, which can propose resume edits), so spoken and
  typed turns are one saved conversation and scoring, progress and the score trend see them; the
  reply goes back with `session.commentary.append`. The question on the table is said when voice
  starts.
- **Delegation in Chat**: on `session.delegation.created` the engine posts the recent transcript to
  `POST /coach-api/live/delegate`. The gateway sends the latest question to the Coach runtime's
  `/api/coach` (DeepSeek, flash tier) with a short-spoken-answer note, strips markdown, and the
  engine returns the text with `session.commentary.append` for GPT-Live to say. Typed text while
  voice is on goes the same way (with `delegation_id: null`). If DeepSeek isn't configured, voice
  says so.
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
  `resume-builder/live_voice.py:278`); no other production caller uses that limiter.

The embedded Coach hides its old Gemini voice button.

## Operations records

File and line citations below were checked against the code on 2026-10-12. Tags: **V** =
verified in code, **R** = researched but not verified (platform, provider or legal facts the code
cannot prove), **C** = needs counsel.

### Deployment

- **Image** (`Dockerfile`): a `node:22-bookworm-slim` stage runs `npm ci --include=dev` and
  `npm run build && npm run build:single && npm run build:api` (`Dockerfile:1-10`). The runtime is
  `python:3.12-slim-bookworm` with that Node copied in, root `npm ci --omit=dev`, the Resume
  Python requirements and Playwright Chromium (`Dockerfile:12-23`). It copies `dist/`,
  `dist-api/` and the single HTML file, assembles `runtime/resume` from `resume-builder/app`, and
  runs as uid 10001 (`Dockerfile:24-34`). The build fails unless `verify-renderer.mjs`,
  `check-bind.py`, `check-packaged.mjs` and `check-small-instance.mjs` pass (`Dockerfile:35-38`).
  `scripts/package-runtime.mjs` is not run in the image; `runtime/` is its committed output. V
- **Start**: `CMD python scripts/start-workspace.py` on port 10000 (`Dockerfile:39-40`). The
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
  The live service's health-check path is set in the Render dashboard; `render.yaml:9` only
  describes the Blueprint. R
- **`GET /version`** is proxied to the Interview API (`resume-builder/server.py:660-661`,
  `server/http.ts:74`) and returns `{sha, builtAt}`. Both are baked in when the API is built
  (`scripts/build-api.mjs:3-20`): the SHA from `RENDER_GIT_COMMIT` or `git rev-parse HEAD`, else the
  runtime `RENDER_GIT_COMMIT`, else `development` (`server/http.ts:26-30`). V The image excludes
  `.git` (`.dockerignore:1`) and declares no build `ARG`, so on Render the SHA probably comes from
  the runtime `RENDER_GIT_COMMIT`. R
- **Shutdown**: on SIGTERM the gateway stops admitting and drains for `WSP_DRAIN_TIMEOUT`
  (`resume-builder/server.py:293-303`); hosted, new connections get 503 while it drains
  (`resume-builder/server.py:245-275`), and `server.py`'s own entry point (the local launcher)
  refuses them and resets any already queued (`resume-builder/server.py:738-741`). Then children get SIGTERM and, after 10 s, SIGKILL
  (`scripts/start-workspace.py:72-89`, `scripts/start-workspace.py:135-144`). V

### Rollback

1. **Previous deploy**: Render dashboard, the service's Events or Deploys list, "Rollback" on the
   last good deploy. Confirm with `GET /version`. R
2. **Code**: `git revert` and push to `career-workspace-release`. The service auto-deploys every
   push, so this is a production deploy and the user's decision.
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

Read once at process start unless noted. Secret = never log, never commit, never put in a URL.

| Name | Read at | Default | Effect | Secret |
| --- | --- | --- | --- | --- |
| `AI_DISABLED` | `resume-builder/server.py:182`; `resume-builder/live_voice.py:273`; `server/request.ts:12`; `runtime/resume/provider_guard.py:36`; `runtime/coach/scripts/deepseek-coach.mjs:2228`; `runtime/coach/scripts/coach-web-search.mjs:23`; `runtime/coach/scripts/study-playlist-generation.mjs:380` | unset | Stops AI. Every service accepts `1`, `true` or `yes`, any case, surrounding whitespace ignored, as `runtime/resume/provider_guard.py:36` (Python and Node differ only on exotic characters such as a leading byte-order mark) | no |
| `AI_DAILY_BUDGET` | `resume-builder/server.py:181` | 1000 (0 to 1,000,000) | Gateway-wide weight units per UTC day; weights in `resume-builder/server.py:95-112` | no |
| `AI_IP_CALLS_PER_10MIN` | `resume-builder/server.py:180` | 60 | Per-IP token bucket of paid calls, refilled continuously (`resume-builder/server.py:209-214`) | no |
| `WSP_OWNER_KEY` | `resume-builder/server.py:183` | empty (off) | Owner bypass, see below; removed from children (`scripts/start-workspace.py:100`) | yes |
| `WSP_MAX_REQUESTS` | `resume-builder/server.py:232` | 16 (1 to 64) | Concurrent proxied requests (`/version`, `/api/*`, `/coach-api/*`, `/fonts/*`) and POST body reads (all but the loopback-only, 1 KiB `/_internal/ai-admission`), taken before the body is read (`resume-builder/server.py:637-643`); static GETs are not counted | no |
| `WSP_MAX_AI_REQUESTS` | `resume-builder/server.py:193` | 4 (1 to 32) | Concurrent paid calls through the gateway; owner included | no |
| `WSP_READY_TIMEOUT` | `resume-builder/server.py:233` | 15 s (0 to 90) | How long an API call waits for its child | no |
| `WSP_DRAIN_TIMEOUT` | `resume-builder/server.py:234` | 10 s (0 to 20) | Shutdown drain | no |
| `WSP_TRUSTED_PROXY_CIDRS` | `resume-builder/server.py:186-187` | empty | Proxies allowed to vouch for `X-Forwarded-For` (`resume-builder/server.py:148-162`) | no |
| `AI_MAX_INFLIGHT` | `server/request.ts:82-83` | 8 | Node API AI calls at once; read per request | no |
| `WSP_INTERNAL_AI_TOKEN` | `resume-builder/server.py:184`; `runtime/resume/job_web_search.py:138` | random per start (`scripts/start-workspace.py:99`) | Authenticates the Resume engine's background admission (`resume-builder/server.py:367-388`) | yes |
| `WSP_INTERNAL_GATEWAY_ORIGIN` | `runtime/resume/job_web_search.py:139` | set by the supervisor (`scripts/start-workspace.py:118`) | Where background admission is requested | no |
| `WSP_PUBLIC_ORIGIN`, `RENDER_EXTERNAL_URL` | `scripts/start-workspace.py:19`; `resume-builder/server.py:721` | none; required hosted | Canonical HTTPS origin; when set, hosted limits apply (`resume-builder/server.py:655`) | no |
| `WORKSPACE_PUBLIC_ACCESS` | `resume-builder/server.py:91`; `scripts/start-workspace.py:23` | unset | `true` turns off the login | no |
| `WORKSPACE_USERNAME`, `WORKSPACE_PASSWORD` | `resume-builder/server.py:88` | empty | Optional Basic login, constant-time compare (`resume-builder/server.py:451`); removed from children | password: yes |
| `PORT` | `scripts/start-workspace.py:25`; `resume-builder/server.py:715`; `scripts/serve-api.mjs:6`; `runtime/resume/deployment.py:7` | 10000 hosted, 18897 local gateway, 18896 API | Listener port | no |
| `DEEPSEEK_API_KEY` | `server/deepseek.ts:16`; `runtime/coach/scripts/serve-dist.mjs:90`; `runtime/resume/ai_service.py:1118-1119` | none | All text AI | yes |
| `DRILL_MODEL` | `server/drill.ts:79` | DeepSeek flash | Drill model | no |
| `OPENAI_API_KEY` | `resume-builder/live_voice.py:275`; `runtime/resume/ai_service.py:1124` | none | GPT-Live voice. Removed from children hosted (`scripts/start-workspace.py:100`), so the Resume OpenAI fallback runs only locally | yes |
| `AI_PROVIDER`, `DEEPSEEK_BASE_URL`, `DEEPSEEK_MODEL`, `OPENAI_MODEL` | `runtime/resume/ai_service.py:1115-1127` | auto, `https://api.deepseek.com`, `deepseek-flash`, `gpt-5.5` | Resume AI provider and model | no |
| `GEMINI_API_KEY` | `runtime/resume/voice_service.py:19`; job search reuses it (`runtime/resume/job_web_search.py:170-171`) | none | Resume dictation and job search | yes |
| `ELEVENLABS_API_KEY`, `ELEVENLABS_VOICE_ID`, `ELEVENLABS_MODEL` | `server/voice.ts:15`; `server/voice.ts:27`; `server/voice.ts:9` | none, none, `eleven_v4_turbo` | Interviewer speech; without it the browser voice is used | key: yes |
| `BRAVE_SEARCH_API_KEY` | `runtime/coach/scripts/serve-dist.mjs:91` | none (search off) | Coach Web Search | yes |
| `WSP_QUESTION_REPORTS_UPSTREAM` | `runtime/coach/scripts/serve-dist.mjs:118` | unset: reports get 503 (`runtime/coach/scripts/serve-dist.mjs:271-275`) | HTTPS `.../functions/v1/question-reports` URL | treat as private |
| `RENDER_GIT_COMMIT` | `scripts/build-api.mjs:3`; `server/http.ts:26` | none | `/version` SHA | no |
| `RENDER` | `runtime/resume/deployment.py:17`; `runtime/resume/job_web_search.py:140` | unset | Resume engine treats the process as hosted | no |
| `RESUME_APP_PORT`, `RESUME_BIND_HOST`, `RESUME_PUBLIC_ORIGIN` | `runtime/resume/deployment.py:7`; `runtime/resume/deployment.py:29`; `runtime/resume/deployment.py:14` | set by the supervisor (`scripts/start-workspace.py:117`) | Resume engine listener | no |
| `VITE_HIDE_DEMO` (build time) | `src/components/sidebar/DemoMenu.tsx:10` | unset: the demo menu shows | Not set by the `Dockerfile` (see U8) | no |

`render.yaml` describes a different free service and lists only `NODE_ENV`,
`WORKSPACE_PUBLIC_ACCESS` and five provider settings (`render.yaml:1-24`); no shipped first-party
code reads `NODE_ENV`.

### Owner key (`WSP_OWNER_KEY`)

1. Generate a long random value (for example `openssl rand -base64 32`) and set it as
   `WSP_OWNER_KEY` in the Render service's environment, then let the service restart.
2. In each browser, on each origin, open devtools once and run
   `localStorage.setItem('wsp-owner-key', '<value>')`. Nothing in the app writes this key; it
   is only read (`src/lib/ownerFetch.ts:15`, `resume-builder/embedded.mjs:8`,
   `coach/embedded.js:39`, and `resume-builder/app/wsp-voice.mjs` for Resume voice requests).
3. The app then sends it as `X-WSP-Owner` only on same-origin POSTs to paid paths, with
   `redirect: 'error'` (`src/lib/ownerFetch.ts:3-21`). Blocked storage or no key sends the request
   without it (`src/lib/ownerFetch.ts:23-25`).
4. The gateway accepts exactly one such header (`resume-builder/server.py:654`) and compares
   SHA-256 digests with `hmac.compare_digest`, which is constant-time and hides the length; an
   empty server value never matches (`resume-builder/server.py:200`).
5. **Bypasses** the per-IP bucket and the daily budget for hosted, non-background paid calls
   (`resume-builder/server.py:201-202`).
6. **Does not bypass** `AI_DISABLED` (`resume-builder/server.py:198`), `WSP_MAX_AI_REQUESTS`
   (`resume-builder/server.py:649-650`), `WSP_MAX_REQUESTS` (`resume-builder/server.py:639-642`), body
   caps (`resume-builder/server.py:339`), the Node `AI_MAX_INFLIGHT` cap, or background job
   search admission (`resume-builder/server.py:385`). A wrong key raises no error; normal limits
   apply.
7. **Not forwarded or logged**: the proxy's header allowlist leaves it out
   (`resume-builder/server.py:575`), and the request log has no headers or bodies
   (`resume-builder/server.py:417-422`).
8. **Rotate** by changing `WSP_OWNER_KEY` and redeploying, then setting the new value in each
   browser. The old value stops working when the new process starts.

Locally (no public origin) every call is admitted and the key does nothing
(`resume-builder/server.py:201`).

### Provider spend caps (user action)

The gateway's limits reset on every restart (below), so each provider console's own cap is the
real backstop. For each, set a hard monthly limit and a usage alert. Whether each console offers a
hard cap, and where, is R:

- [ ] DeepSeek (all text AI): prepaid balance; keep it low and turn off auto top-up. R
- [ ] OpenAI (GPT-Live voice): project budget and usage limits. R
- [ ] ElevenLabs (interviewer voice): plan character quota; turn off usage-based overage. R
- [ ] Google Gemini (Resume dictation and job search): Cloud billing budget and API quota. R
- [ ] Brave Search (Coach Web Search): plan request limit. R

### Host limits

| Limit | Value | Evidence |
| --- | --- | --- |
| Instance memory | 512 MiB (live service, per this document); `render.yaml` says `plan: free` | "Repository and hosting" above; `render.yaml:5`; R for the live plan |
| Node heaps | Coach and Interview API: `--max-old-space-size=64 --max-semi-space-size=4` | `scripts/start-workspace.py:119`, `scripts/start-workspace.py:121` |
| Proxied requests | `WSP_MAX_REQUESTS` 16 (POST bodies included, so at most 16 sit in memory, apart from the loopback-only 1 KiB internal admission); each further one waits 1 s on its own, then gets JSON 503 `ai_unavailable` with `Retry-After: 1`. Under saturation Resume fonts and API calls fail fast rather than queue | `resume-builder/server.py:637-643`, `resume-builder/server.py:326-330` |
| Accepted sockets | 128 per gateway (class constant, no env var). At the cap a new connection closes the oldest of those whose request line and headers have not all arrived yet (normally one that has sent nothing), and that request never runs; more than 128 new connections arriving between a client's connect and its headers can still close that client; only when all 128 have a request being handled does the next get a raw HTTP/1.0 503 for any path. A request being handled, including a slow download, is never closed for room; a socket that sends nothing for 20 s is closed | `resume-builder/server.py:226`, `resume-builder/server.py:242-276`, `resume-builder/server.py:307-313` |
| Listen backlog | 128 (gateway and Resume engine) | `resume-builder/server.py:225`; `runtime/resume/server.py:271` |
| Paid AI at once | gateway 4; Node API 8; Resume provider slots 8; voice transport 4 | `resume-builder/server.py:193`; `server/request.ts:82-85`; `runtime/resume/provider_guard.py:18`; `resume-builder/live_voice.py:107` |
| Large uploads | over 1 MiB: one at a time (others get 503); spooled to a temp file except `/api/import`, which is read into memory | `resume-builder/server.py:342-358` |
| Gateway body caps | 32 MiB default; `/api/voice/transcribe` 6 MiB; `/coach-api/*` 128 KiB (`.../generate` 8 KiB); Node API routes 1 MiB; `/api/job-watch` 4 KiB; internal 1 KiB | `resume-builder/server.py:31`, `resume-builder/server.py:132-145` |
| Child body caps | Node API 1 MiB; Coach 128 KiB; reports 8 KiB; DOCX 15 MiB; voice SDP 64 KiB | `server/request.ts:87-88`; `runtime/coach/scripts/deepseek-coach.mjs:251`; `runtime/coach/scripts/serve-dist.mjs:39`; `runtime/resume/docs_service.py:24`; `resume-builder/live_voice.py:27` |
| Gateway timeouts | client socket 20 s; upstream proxy 600 s; child readiness 15 s; startup 90 s | `resume-builder/server.py:270`; `resume-builder/server.py:574`; `resume-builder/server.py:233`; `scripts/start-workspace.py:54` |
| Child server timeouts | Interview API: request 30 s, headers 15 s. Coach: keep-alive 5 s, headers 10 s, request 15 s | `scripts/serve-api.mjs:10-11`; `runtime/coach/scripts/serve-dist.mjs:737-739` |
| Provider timeouts | DeepSeek 75 s (drill 28 s); ElevenLabs 28 s; Coach provider 120 s; Brave 15 s; reports upstream 12 s; voice start 20 s, delegate 60 s; Gemini 45 s | `server/deepseek.ts:95`, `server/deepseek.ts:170`; `server/voice.ts:23`; `runtime/coach/scripts/deepseek-coach.mjs:2124`; `runtime/coach/scripts/coach-web-search.mjs:30`; `runtime/coach/scripts/serve-dist.mjs:41`; `resume-builder/live_voice.py:106`; `runtime/resume/voice_service.py:42`, `runtime/resume/job_web_search.py:180` |
| Document rendering | one shared render slot; 5 s wait for it; 80 s per DOCX render (PDF or page image), 30 s per Resume Builder snapshot for the Coach | `runtime/resume/resume_vision.py:13`, `runtime/resume/resume_vision.py:59`; `runtime/resume/docs_service.py:153`, `runtime/resume/docs_service.py:161` |

### Limiter caveats

- **Memory only.** The per-IP buckets, the day and the amount spent live on one in-process
  object (`resume-builder/server.py:190-192`); nothing is stored or shared. At most 4,096 IPs
  are tracked; idle entries are pruned when full (`resume-builder/server.py:176`,
  `resume-builder/server.py:205-208`). V
- **Every restart or deploy resets them**: the object is rebuilt when the gateway starts
  (`resume-builder/server.py:231`), so the budget returns to zero spent and every bucket refills.
  The Node `AI_MAX_INFLIGHT` count and the Resume provider slots are per process too. V
- **The day is UTC**, starting at midnight, not a rolling 24 hours
  (`resume-builder/server.py:192`, `resume-builder/server.py:215-217`). V
- **Per instance.** Each instance keeps its own counters, so more instances multiply the limits.
  One instance is assumed. R
- **Probably one shared bucket.** With `WSP_TRUSTED_PROXY_CIDRS` unset, the client IP is the TCP
  peer and `X-Forwarded-For` is ignored (`resume-builder/server.py:148-154`,
  `resume-builder/server.py:652-653`). V On Render the peer is the platform's proxy, so all
  visitors likely share one 60-call bucket; Render's proxy address ranges would be needed to fix
  that. R
- **Classified by exact path.** Paid routes are matched on the decoded path, so `/api/` and
  `/coach-api/` paths with `;` parameters get 404 (`resume-builder/server.py:635-636`): the Resume
  engine ignores such parameters (`runtime/resume/server.py:469`) and they would otherwise skip
  admission. V

### Data and providers

| Provider and host | Receives | Trigger | Where the data lives locally | Retention |
| --- | --- | --- | --- | --- |
| DeepSeek `api.deepseek.com/chat/completions` (Interview API) | Question, model answer, the candidate's answer or transcript and conversation history (drills, study sessions, mock interviews, plan, next step); a fixed `user_id` of `wsp_local`, no per-person ID | `server/deepseek.ts:10`, `server/deepseek.ts:49` | `localStorage['question-progress']` (`src/data/progress.ts:176`) | Gateway and Node logs hold route, status, time and token counts only (`resume-builder/server.py:417-419`, `server/request.ts:65-72`). DeepSeek's own retention: not in code, C |
| DeepSeek (Coach) | Typed message (up to 4,000 characters), up to 40 history messages, question contexts, memory summaries, student context of up to 3,000 characters with name, target bank, goals, progress and weak questions; notes for note clean-up | `runtime/coach/scripts/deepseek-coach.mjs:50`, `runtime/coach/scripts/deepseek-coach.mjs:257-264`; `src/lib/coachContext.ts:18`, `src/lib/coachContext.ts:44-45` | IndexedDB `wspCoach.v1` (`src/data/coachChats.ts:8`) | C |
| DeepSeek (Resume) `{DEEPSEEK_BASE_URL}/responses` | Resume text and page images with contact details masked | `runtime/resume/ai_service.py:1114-1123`; `runtime/resume/ai_privacy.py:1-9` | Browser keys such as `ai-resume-builder:team-demo:v1` (`resume-builder/app/state.mjs:5`) and `wsp-recruiting-crm:v1` (`resume-builder/app/crm-state.mjs:1`) | Render temp directories are deleted after each job (`runtime/resume/render_process.py:48`); DeepSeek's retention C |
| OpenAI GPT-Live `api.openai.com/v1/live/sessions`, then WebRTC | The gateway sends the SDP offer and instructions. **Microphone audio goes from the browser straight to OpenAI**; OpenAI returns transcripts and speaks the app's replies | `resume-builder/live_voice.py:26`; `src/lib/liveVoice.ts:203`, `src/lib/liveVoice.ts:217`; CSP `connect-src` (`resume-builder/server.py:35`) | Transcripts become the screen's saved conversation | API abuse logs up to 30 days; Realtime-specific retention unconfirmed, R |
| ElevenLabs `api.elevenlabs.io` | Interviewer lines to speak, up to 2,000 characters | `server/voice.ts:29`, `server/voice.ts:40` | none | C |
| Google Gemini `generativelanguage.googleapis.com` (dictation) | Up to 120 s of WAV audio | `runtime/resume/voice_service.py:15`, `runtime/resume/voice_service.py:37` | none; "audio is not saved" (`runtime/resume/voice_service.py:1`) | C |
| Google Gemini with Google Search (job search) | Firm names, careers URLs and the date; no user text found | `runtime/resume/job_web_search.py:177`, `runtime/resume/job_web_search.py:207-208` | Server file `runtime/resume/tmp/eb-bb-watch.json` (`runtime/resume/watch_jobs.py:17`) | C |
| Brave `api.search.brave.com` | The typed Coach message only, as the query (up to 2,000 characters), only when Web Search is on | `runtime/coach/scripts/coach-web-search.mjs:3-18`, `runtime/coach/scripts/coach-web-search.mjs:25-29` | none | C |
| Browser speech recognition (Chrome, Edge, Safari) | Microphone audio, sent to the browser vendor's recognizer (Chrome: likely Google) | `src/lib/speech.ts:4-5` | none | Vendor-side, R |
| Google Fonts | Visitor IP and user agent on page load | `index.html:10-13` | none | C |
| Report a problem: `/coach-api/question-reports` to `WSP_QUESTION_REPORTS_UPSTREAM` | Question number, reason, note (up to 500 characters), a random pseudonym | `resume-builder/server.py:663-665`; `src/components/questions/ReportProblem.tsx:19-21`, `src/components/questions/ReportProblem.tsx:66` | `localStorage['wsp-report-pseudonym']` | The gateway forwards only allowlisted headers (`resume-builder/server.py:575`); the Coach sets `x-forwarded-for` to its socket peer, the gateway's loopback address (`runtime/coach/scripts/serve-dist.mjs:288`). Upstream retention C |

Server logs: one JSON line per API request (id, route, status, ms, provider), never bodies,
queries or documents (`resume-builder/server.py:414-422`). Render's log retention: R. The only
user data control in the main app is Progress export, import and reset
(`src/components/report/ProgressMenu.tsx:3`).

### Compliance register (Not legal advice)

For counsel. Facts are tagged V; rules and provider practices R; the decision C.

- **EU AI Act Art. 50(1)** (tell people at first interaction that they are dealing with AI;
  applies from 2 August 2026, R). Existing labels: the "AI Coach" nav item
  (`src/data/nav.ts:44`) and "AI Coach can make mistakes" on the Coach start screen
  (`src/components/coach/CoachStart.tsx:295`), plus an "AI transparency" section on the Coach
  bundle's unlinked "Policy & accessibility" screen (`coach/index.html`). No notice found in drills, mock interviews or study
  sessions, and the synthetic voices are not labelled. V / C
- **ePrivacy and localStorage**: browser storage is treated like cookies, R. The stored keys are
  the user's own progress and preferences; no analytics or tracking code was found. Google Fonts
  loads from Google (`index.html:10-13`). The main app has no privacy notice; the Coach bundle
  has a "Policy & accessibility" screen, marked "counsel review required before publication", with a "Privacy and local data" section
  (`coach/index.html`). V / C
- **Chrome speech recognition may send audio to Google**: the app uses the browser recognizer and
  its code says audio goes to the vendor (`src/lib/speech.ts:4-5`). V for the use, R for Google's
  processing.
- **OpenAI log retention up to 30 days** for API abuse monitoring; Realtime retention
  unconfirmed. Microphone audio reaches OpenAI directly (see the table). R
- **DeepSeek receives answers, conversations, names and notes**: a cross-border transfer
  question. V / C
- **superdoc is AGPL-3.0** (`runtime/resume/package-lock.json:2849-2853`) and is shipped: its
  files under `resume-builder/app/assets/superdoc/` are served at
  `/resume-builder/assets/superdoc/` (`resume-builder/server.py:688-689`). `@superdoc/docx-engine`
  0.15.0 is under a proprietary license (`runtime/resume/package-lock.json:673-677`,
  `resume-builder/app/assets/superdoc/engine/DOCX-ENGINE-LICENSE.md:1`). `public/NOTICE.txt:20`
  says the source-disclosure obligations need owner review. No source offer or license link in the
  UI. V / C
- **WCAG 2.2 AA** is the usual yardstick, R. The main app has no skip link and no
  accessibility statement; the Coach bundle's unlinked "Policy & accessibility" screen has an
  accessibility section marked "counsel review required before publication" (`coach/index.html`);
  the Resume Builder has skip links. V / C
- **Microphone permission**: `Permissions-Policy: microphone=(self)`
  (`resume-builder/server.py:509`); no explanation before the browser prompt. V
- **Possibly misleading copy**: the note editor says "Private to you and saved on this device. The
  Coach sees it when you practice this question." The Coach sends it to DeepSeek, a third party the
  copy does not name (`src/components/questions/QuestionDetail.tsx:831`). V / C
- **No affiliation or content-ownership statement** found. V / C

### Pending approvals

Each gap changes what a learner sees, so none is built; each needs an explicit yes (plan
section 11).

| Item | Missing disclosure or state |
| --- | --- |
| U1 | Privacy, Terms, AI use, Affiliation, Licenses and Contact links; link to the Coach's existing policy screen |
| U2 | First-interaction AI notice in drills, mock interviews and study sessions |
| U3 | Microphone explanation before the prompt, naming Google, OpenAI and Gemini |
| U4 | Notice in Report a problem; correct the "Private to you" note copy |
| U5 | Erase all local data, storage-full notice and history caps (only Progress reset exists) |
| U6 | Crash, offline, not-found and `<noscript>` states |
| U7 | Skip link and accessibility statement |
| U8 | `VITE_HIDE_DEMO=true` in the image build, so the demo menu is hidden |
| U9 | Correct the hosted Coach's message that points to the local launcher |
| U10 | Version in the UI (`/version` exists) and an HTML 404 page |
| U11 | Link-preview tags, theme color and a favicon set |
