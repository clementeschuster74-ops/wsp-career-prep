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
  applies asserted integration transforms. The 158 packaged public files are hashed in
  `resume-builder/manifest.json`.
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
setup keep the browser's voice. Gemini live voice was removed; Resume Builder's Gemini dictation and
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
  typed turns are one saved conversation and scoring, progress and Recent activity see them; the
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
  so thinking pauses and muting don't end it, one session per browser tab, at most six session
  starts per 10 minutes per gateway, and a graceful close
  (`session.close`, then `session.closed` with `usage.seconds`) on End and on hiding the tab;
  `pagehide` sends `session.close` and releases at once. Muting turns the microphone track off but
  doesn't stop billing, so the idle timeout still applies.

The embedded Coach hides its old Gemini voice button.
