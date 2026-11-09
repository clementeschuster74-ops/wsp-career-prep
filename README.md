# Wall Street Prep Interview Prep

A working prototype of Wall Street Prep's interview prep app: a role-based question bank with
AI-scored drills, an AI Coach (chat, study sessions, mock interviews), and Home, a one-screen
dashboard with the path to ready, the practice streak, the student's level, achievements, a
placement test and an AI week plan. How it all works today, including hosting, ports, voice and
operations, is in [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md).

This directory packages the combined workspace: the standalone interview-prep shell, the Resume
Builder and Coach frontend bundles, and a localhost gateway that connects them. The HTML alone does
not contain the Resume Builder backend; use the workspace launcher for those integrated modules.

Vite + React 19 + TypeScript + Tailwind CSS v4, with packaged Python and Node services for same-origin hosting.

## Combined workspace

Double-click `Start WSP Workspace.command` or run `npm run start:workspace` (needs `uv`, `node` 22
and `npm`), then use the HTTP tab it opens for Resume Builder, Networking and the Coach. It keeps
its port in `.workspace-port` so saved browser data stays on the same origin. Ports, keys and the
Render service are in [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md); saved-data migration is in
[resume-builder/README.md](resume-builder/README.md).

Rebuild the interview application with `npm run build && npm run build:single && npm run build:api`.
Refresh the copied resume frontend from its source with `npm run build:resume`; its theme adapter
is maintained in `resume-builder/embedded.css` and `embedded.mjs`. Repackage the verified Coach
release with `npm run build:coach -- "<WSP - HTML checkout>"` (or set `WSP_COACH_SOURCE`); its
public adapters live in `coach/`.

Editable laptop designs: [WSP combined workspace in Figma](https://www.figma.com/design/fN4MJtZkng1SjjqL1kOhQf).

## Setup

```bash
npm install
cp .env.example .env   # then fill in the keys
npm run dev
```

`.env` (read by the server only, never sent to the browser):

| Variable           | What it's for                                                                                                                        |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------ |
| `DEEPSEEK_API_KEY` | DeepSeek, for all the app's AI: drills, study sessions, mocks, plan and next step                                                    |
| `DRILL_MODEL`      | Optional. The DeepSeek model drills use (default `deepseek-v4-flash`)                                                                |
| `OPENAI_API_KEY`   | Voice, read by the workspace gateway only: GPT-Live, spoken lines, dictation. Without it the browser's voice and recognizer are used |
| `PORT`             | Optional. The dev server's port                                                                                                      |
| `VITE_HIDE_DEMO`   | Set to `true` to hide the reviewers' demo progress menu (flask icon in the sidebar)                                                  |

Without a DeepSeek key the app still runs: drills and mock interviews fall back to rule-based
scoring (mocks with scripted interviewer lines), the week plan is built by rules, and the study
tutor says it can't be reached instead of replying.

## Scripts

| Command             | What it does                                                                                                                     |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `npm run dev`       | Start the dev server (it also serves the API routes)                                                                             |
| `npm run build`     | Type-check and build to `dist/`                                                                                                  |
| `npm run preview`   | Serve the production build                                                                                                       |
| `npm test`          | Run Vitest (watch mode)                                                                                                          |
| `npm run qa`        | AI QA agents: a simulated student drills and studies, a judge reviews it. Makes live DeepSeek calls; reports go to `qa/reports/` |
| `npm run lint`      | Lint with oxlint                                                                                                                 |
| `npm run format`    | Format with Prettier (`format:check` to check only)                                                                              |
| `npm run typecheck` | Type-check only                                                                                                                  |
| `npm run check`     | The whole CI gate (`scripts/check.sh`); CI runs it                                                                               |

## Layout

- `src/App.tsx`: the page shell (240px sidebar, content up to 1024px) and the Study Sessions page.
- `src/components/`
  - `home/`: Home (the dashboard, Your path), Achievements and the badge toast, and Study Sessions'
    cards and topic tabs (the topics as one scrolling segmented row)
  - `report/`: Home's cards (Weekly goal and the goals form, Score trend, By topic), the study plan
    and the placement test
  - `questions/`: Question Bank, the question page, and drills
  - `session/`: a study session with the AI tutor
  - `mock/`: Mock Interviews (the setup coordinator, the interview with its answer clock, results)
  - `games/`: Brain Teasers (Group It, Order Up)
  - `sidebar/`: main nav, New conversation, the history (drill sets, study sessions, mock
    interviews, Coach chats), the theme switch and the demo progress menu
  - `search/`: search across that history (⌘K)
  - `shared/`: pieces several pages use (role picker, list search box)
- `src/data/`
  - `questions/`, `variants/`: the 1,852 questions and their alternate wordings; `merged.json` maps
    the 252 merged questions' old IDs and numbers to the ones kept
  - `askTiers/`: how often each question is asked for each role (always / usually / sometimes /
    never), the source of the prep
  - `placement/`: which questions the placement test may use
  - `concepts/`: the concept map per topic, and each study session's syllabus
  - `chapters/`: the study sessions, one file per topic
  - `relevance.ts` (the prep), `readiness.ts` (level), `path.ts` (the five stages and checklists),
    `behavioral.ts` (Your Story, the four stories, the three mocks to pass), `drillOrder.ts` (Core,
    Depth sets), `activity.ts` (practice by day, streak), `badges.ts`, `games.ts`,
    `mock.ts` and `mockCatalog.ts` (mock interviews), `plan.ts` (the week plan), `nextStep.ts` (Up
    next), `learner.ts` (the student model sent with every AI turn), `progress.ts` (everything the
    student has done, kept in `localStorage`), `demo.ts` (the reviewers' demo progress)
  - `curriculum.ts`: topics, roles, and each topic's priority by role (from the Red Book)
- `src/lib/`: routing and URLs, the role setting, and the browser side of the AI calls
- `server/`: the AI: prompts and DeepSeek calls. `api/` wraps them as HTTP handlers,
  bundled by `npm run build:api` into `dist-api/` for the workspace and Docker; in dev,
  `vite.config.ts` serves them.
- `qa/`: the AI QA agents (`npm run qa`)
- `src/index.css`: color tokens (Prep Cyan for the brand, Progress Green for progress marks only)
- `@/` is an alias for `src/`

Content comes from the Wall Street Prep Red Book (`docs/`; the PDF itself isn't committed, it's licensed).
Build-your-own study sessions are switched off; see the note at the top of `src/App.tsx`.

## Standalone HTML

`WSP Interview Prep.html` is build output, not in git: run `npm run build:single` to build it before opening it, and before the local workspace's `/WSP%20Interview%20Prep.html` and the "Open the full local workspace" link work. It embeds the interview app, question data, styles, and images and uses hash navigation so routes stay inside the file. Use the combined local workspace URL above for Resume Builder, Networking, Coach, and Books; their engines and services are packaged alongside the HTML. The Google font uses a system fallback when offline. Server-backed AI and ElevenLabs require the server setup above; the standalone file uses rule-based scoring, scripted interviewer lines and the browser's voice, and the study tutor says it can't be reached.
