# WSP Career Prep

A working prototype of WSP's interview prep app: a role-based question bank with AI-scored drills,
AI-tutored study sessions, AI mock interviews, and a Progress dashboard. What it does and why is in
[docs/PRODUCT_OVERVIEW.md](docs/PRODUCT_OVERVIEW.md); how questions, concepts and roles fit together
is in [docs/DATA_ARCHITECTURE.md](docs/DATA_ARCHITECTURE.md).

This directory packages the combined WSP workspace: the standalone interview-prep shell, the
Resume Builder and Coach frontend bundles, and a localhost gateway that connects them. The HTML
alone does not contain the Resume Builder backend; use the workspace launcher for those integrated
modules.

Vite + React 19 + TypeScript + Tailwind CSS v4, with packaged Python and Node services for same-origin hosting.

## Combined laptop workspace

The six-item sidebar contains Progress (the landing page), Question Bank, AI Coach, Resume Builder, Networking, and Books. AI Coach contains three equal modes: Study, Ask Coach, and Mock Interview. Existing study and mock URLs, history, and unfinished work remain available when switching modes. The Books tab is retained as an empty library; its PDFs, packs and knowledge payload are excluded from this release to fit 512 MB hosting. Paper LBO lives in Question Bank. Double-click `Start WSP Workspace.command` or run `npm run start:workspace`; the launcher remembers this checkout's selected port in the ignored `.workspace-port` file so saved browser data stays on the same origin. On first use it picks a free port from 18897–18906 without stopping another process.

Use the HTTP workspace tab opened by the launcher for Resume Builder, Networking, Coach, Books, and Paper LBO. Resume Builder runs the bundled `runtime/resume` engine on local port 18895; the first launch installs its dependencies into the ignored `.workspace-runtime/` (needs `uv`, `node` 22 and `npm`). The combined app uses its packaged Coach backend on local port 4195; the original Books-enabled app on 4194 remains independent. See [integration and saved-data instructions](resume-builder/README.md). Opening the HTML directly still supports interview content, but protected embedded modules require the same-origin HTTP gateway and show recovery instructions otherwise.

Rebuild the interview application with `npm run build && npm run build:single && npm run build:api`. Refresh the copied resume frontend from its source with `npm run build:resume`; its theme adapter is maintained in `resume-builder/embedded.css` and `embedded.mjs`. Repackage the verified Coach release with `npm run build:coach`; its public adapters live in `coach/`.

## Render hosting

The Dockerfile builds one self-contained web service: a public gateway and three private engines
(Resume Builder, Coach, and interview AI). It uses the compatible runtime snapshot in
`runtime/`, not a developer's Desktop paths. The Resume renderer reuses the one packaged frontend;
raw licensed Book inputs, credentials, browser storage and review captures are excluded from Git.
Coach uses the pinned keyless release, repackaged without Books data in `coach/index.html`.

The existing `resume-builder` service in Muffin's workspace now uses
`clementeschuster74-ops/wsp-career-prep`, branch `career-workspace-release`. Its URL, compute plan
and provider settings were retained; no disk was attached. Dockerfile `./Dockerfile`, context `.`,
and health path `/healthz` are unchanged. The HTTPS origin comes from Render's `RENDER_EXTERNAL_URL`.
The service uses `WORKSPACE_PUBLIC_ACCESS=true`, so visitors open it without a browser sign-in prompt.
This explicitly makes the application and configured AI features public; AI usage is billed to the
service's provider accounts. Resumes, contacts and conversations remain in each visitor's browser.
Provider secrets remain server-side and hosted Gmail remains disabled. The Linux image build and
initial live deployment passed.

512 MB release: Books data is no longer loaded, and native document exports and visual Coach
share one browser slot. Busy requests return a retry message without altering the draft.
No compute-plan change is made. Native export must still pass on the live Linux instance;
an isolated image-build check alone does not establish runtime memory headroom.

Render investigations use `python scripts/profile-render.py pdf|image|visual --render-log`
inside the Linux container. This logs cgroup memory and process RSS/PSS/private memory at
200 ms intervals using shipped synthetic fixtures, without document text or credentials.
The live workload, not deployment success, determines whether the 512 MB budget is safe.
Large engine/worker assets stream in 64 KiB chunks; successful dependency readiness is
reused instead of launching another Playwright process during preview bootstrap. Render
workers have a shared whole-tree owner, including detached Chromium children, cancellation,
timeout cleanup and Linux orphan reaping. `scripts/resume-memory.patch` reapplies these
source adaptations during runtime packaging; it does not patch generated frontend bundles.
The Chromium pipe driver, snapshot scripts and process owner are release-owned source files
retained by packaging. Jobs use the same pinned Chromium, SuperDoc editor, fonts and complete
DOCX, without importing the heavyweight Playwright server or simplifying document output.
Job-feed refreshes reuse one default verified TLS context and bounded two-worker batches,
including large Workday page batches, instead of retaining dozens of parallel TLS/read buffers.
Every source/page still completes before its existing cached snapshot is replaced.
The public gateway also streams editor assets in 64 KiB chunks and uses the private
listener's 128-connection backlog, avoiding retained large buffers and asset-burst 502s.
The supervisor serves the same public gateway directly, avoiding a duplicate Python
runtime; private service ports, request/security checks and shutdown ownership are unchanged.

The backend optimization pass and reproducible local measurements
are documented in [backend optimization](docs/backend-optimization.md). It releases
unused decoded DOCX buffers before rendering and keeps build-only dependencies out
of the final runtime. The image build runs the native-renderer regression checks
before a new release can start.

`render.yaml` is the optional configuration for a separate new free service, not a command to
replace the existing service. Do not apply that Blueprint for the requested replacement.

Provider keys are server-only Render settings: `DEEPSEEK_API_KEY` for the whole AI Coach (Chat,
study sessions, mock interviews, typed and spoken), Resume AI and the study plan, `OPENAI_API_KEY` for
GPT-Live voice (read by the gateway only), `GEMINI_API_KEY` for Resume document vision, job search and
dictation, `ANTHROPIC_API_KEY` for Question Bank drill scoring, and optional
`ELEVENLABS_API_KEY` plus `ELEVENLABS_VOICE_ID` for spoken interview audio. Without keys, exports,
editing, practice and browser persistence still work, but provider-backed features remain unavailable
or use the existing explicit offline fallbacks. The hosted supervisor requires either an optional
workspace login or explicit `WORKSPACE_PUBLIC_ACCESS=true` before allowing configured provider keys.
To restore private access, set `WORKSPACE_PUBLIC_ACCESS=false` and configure both `WORKSPACE_USERNAME`
and `WORKSPACE_PASSWORD`. Do not copy a local `.env` or Keychain credentials into the repository.

Free services can cold-start and have constrained memory; verify Linux Chromium exports and memory
on the actual deployment before promising capacity. No plan change is automatic. Local and hosted browser
storage belong to different origins: export/import resumes to transfer work. Hosted Gmail is disabled
by the existing privacy guard.

Focused checks: `python3 -m unittest discover -s resume-builder -p 'test_*.py'`,
`node scripts/check-api.mjs`, `node runtime/coach/scripts/check-small-instance.mjs`, and the
`resume-builder/check-*.mjs` / `coach/check-*.mjs` browser scripts. Set `WSP_WORKSPACE_ORIGIN` to
the running origin; the checks use isolated synthetic browser storage.

Local mobile checks: `node scripts/check-mobile.mjs` covers both themes and seven viewport
sizes; `node scripts/check-mobile-workflows.mjs` exercises touch, persistence and short-screen
forms; `node scripts/check-mobile-navigation.mjs` checks menu motion and reduced motion.
`node scripts/check-draft-retention.mjs` checks unsent Study, practice and mock setup drafts.
These checks reject non-local origins and save screenshots under `output/mobile/`.

DeepSeek is the AI Coach's brain; GPT-Live voice (Chat, study sessions, mock interviews) only
listens and speaks. See the "Voice lifecycle" section of `docs/combined-workspace.md`. Resume Coach's old Gemini live voice is hidden; dictation stays.

Editable laptop designs: [WSP combined workspace in Figma](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf).

## Setup

```bash
npm install
cp .env.example .env   # then fill in the keys
npm run dev
```

`.env` (read by the server only, never sent to the browser):

| Variable                 | What it's for                                                                        |
| ------------------------ | ------------------------------------------------------------------------------------ |
| `DEEPSEEK_API_KEY`       | DeepSeek, for study sessions, mock interviews and the study plan                     |
| `ANTHROPIC_API_KEY`      | Claude, for Question Bank drill scoring                                              |
| `ANTHROPIC_WORKSPACE_ID` | Only if the key isn't scoped to a workspace                                          |
| `DRILL_MODEL`            | Optional. The Claude model (default `claude-opus-5-5`)                               |
| `DRILL_EFFORT`           | Optional. Its effort: `low` (default), `medium`, `high`, `xhigh` or `max`            |
| `ELEVENLABS_API_KEY`     | The spoken voice. Without it (and the voice ID) the browser's built-in voice is used |
| `ELEVENLABS_VOICE_ID`    | The ElevenLabs voice                                                                 |
| `ELEVENLABS_MODEL`       | Optional (default `eleven_v4_turbo`)                                                 |
| `PORT`                   | Optional. The dev server's port                                                      |
| `VITE_HIDE_DEMO`         | Set to `true` to hide the reviewers' demo progress menu (flask icon in the sidebar)  |

Without keys the app still runs: drills fall back to rule-based scoring (no Anthropic key), and
study sessions and mock interviews to scripted replies and rule-based scoring (no DeepSeek key).

## Scripts

| Command             | What it does                                                                                                                   |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `npm run dev`       | Start the dev server (it also serves the API routes)                                                                           |
| `npm run build`     | Type-check and build to `dist/`                                                                                                |
| `npm run preview`   | Serve the production build                                                                                                     |
| `npm test`          | Run Vitest (watch mode)                                                                                                        |
| `npm run qa`        | AI QA agents: a simulated student drills and studies, a judge reviews it. Makes live Claude calls; reports go to `qa/reports/` |
| `npm run lint`      | Lint with oxlint                                                                                                               |
| `npm run format`    | Format with Prettier (`format:check` to check only)                                                                            |
| `npm run typecheck` | Type-check only                                                                                                                |

## Layout

- `src/App.tsx`: the page shell (240px sidebar, content up to 1024px) and the Study Sessions page.
- `src/components/`
  - `questions/`: Question Bank (Your list, All questions, the Filters menu), the question page,
    and drills
  - `session/`: a study session with the AI tutor
  - `mock/`: Mock Interviews (the setup coordinator, the interview, results)
  - `report/`: Progress, the landing page (next step, practice grid, level, topics)
  - `home/`: Study Sessions' cards, topic tabs and For you
  - `sidebar/`: main nav, New conversation, the history (study sessions, mock interviews, Coach
    chats), the theme switch and the demo progress menu
  - `search/`: search across that history (⌘K)
  - `shared/`: pieces several pages use (role picker, list search box)
- `src/data/`
  - `questions/`, `variants/`: the 2,020 questions and their alternate wordings
  - `tiers/`: each question's tier (must-know / essential) for each role, the source of "your list"
  - `concepts/`: the concept map per topic, and each study session's syllabus
  - `chapters/`: the study sessions, one file per topic
  - `relevance.ts` (your list), `readiness.ts` (level), `activity.ts` (practice by day), `mock.ts` and `mockCatalog.ts` (mock
    interviews), `progress.ts` (everything the student has done, kept in `localStorage`), `demo.ts`
    (the reviewers' demo progress)
  - `curriculum.ts`: topics, roles, and each topic's priority by role (from the Red Book)
- `src/lib/`: routing and URLs, the role setting, and the browser side of the AI calls
- `server/`: the AI: prompts and Claude / ElevenLabs calls. `api/` wraps them as HTTP handlers,
  bundled by `npm run build:api` into `dist-api/` for the workspace and Docker; in dev,
  `vite.config.ts` serves them.
- `qa/`: the AI QA agents (`npm run qa`)
- `src/index.css`: color tokens
- `@/` is an alias for `src/`

Content comes from the WSP Red Book (`docs/`; the PDF itself isn't committed, it's licensed).
Build-your-own study sessions are switched off; see the note at the top of `src/App.tsx`.

## Standalone HTML

Run `npm run build:single` to regenerate `WSP Interview Prep.html`. It embeds the interview app, question data, styles, and images and uses hash navigation so routes stay inside the file. Use the combined local workspace URL above for Resume Builder, Networking, Coach, Books, and Paper LBO; their engines and services are packaged alongside the HTML. The Google font uses a system fallback when offline. Server-backed AI and ElevenLabs require the server setup above; the standalone file uses the existing offline scoring, scripted replies, and browser voice fallbacks.
