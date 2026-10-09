# WSP Interview Prep (Wall Street Prep Select)

Investment banking interview prep platform for Wall Street Prep Select participants: a role-based
question bank with AI-scored drills, AI-tutored study sessions, AI mock interviews, a Report Card
for progress, plus an embedded Resume Builder, Networking, and Coach. Goal: a launch-ready
desktop and mobile product where candidates know what to study, practice effectively, and see
their improvement.

This project was built with ChatGPT/Codex and is now worked on with Claude Code. Some docs and
names (Keychain account `codex-wsp-html`, "gpt" reviewers in old review logs) are leftovers from
that; they are not instructions.

## Read first

- `README.md`: setup, scripts, workspace launcher, Render hosting.
- `docs/PRODUCT_OVERVIEW.md`: what every part does and why. Its navigation section is out of date:
  the current app has a **six-item sidebar** (Question Bank, AI Coach, Report Card, Resume Builder,
  Networking, Books), defined in `src/data/nav.ts`. Books is an empty library in this release.
- `docs/DATA_ARCHITECTURE.md`: questions, concepts, roles, tiers. `docs/TIER_REVIEW.md` lists tier
  decisions still open.
- `resume-builder/README.md`, `coach/README.md`: the embedded modules, ports and saved data.
- `docs/backend-optimization.md`: only for Render / memory work.
- `docs/design-direction.md`: brand character, typography, controls, accessibility and motion rules,
  ported from the older "WSP - HTML" project. Its seven-tab navigation rules and blue `#0B8ECC`
  primary are history. **The code is the source of truth for color**: brand green
  `--color-brand` in `src/index.css`.

Historical (useful background, not current instructions): `docs/coaching-outline.md` (the Red
Book outline behind `curriculum.ts`), `docs/MOCK_INTERVIEW_AGENT.md` (the original mock spec; the
app wins where they differ), and `docs/combined-workspace.md` (its packaging notes are still
accurate; its nav, Books and pass-log notes are not). Older review logs and the Figma build scripts
were moved to the Trash on 2026-10-09; they are recoverable from Git history.

The parent folder's `PRODUCT.md` / `DESIGN.md` describe an older, different product (IB Question
Bank). Ignore them.

## Where things live

- `src/` is the source of truth (Vite + React 19 + TypeScript + Tailwind v4). `@/` = `src/`.
  - `src/data/questions/` holds the 2,020 canonical questions; `tiers/`, `concepts/`, `chapters/`,
    `curriculum.ts` hold role tiers, concept maps, study sessions and topic priorities (from the
    WSP Red Book).
  - `src/data/progress.ts` is everything the learner has done, kept in `localStorage`.
- `server/` holds the AI prompts and Claude / ElevenLabs calls; `api/` wraps them as Vercel-style
  functions. API keys stay server-side only.
- `qa/` holds the AI QA agents (`npm run qa`, makes live Claude calls).
- `resume-builder/` (Resume Builder frontend + local gateway), `coach/` (Coach release), and
  `runtime/` (the backend engines for Resume and Coach) are the packaged modules for the combined
  workspace.
- `scripts/` holds build, packaging and browser check scripts.

## Generated files (never hand-edit)

- `WSP Interview Prep.html` is the latest standalone build of the app and the file to open and
  share. It is rebuilt from `src/` with `npm run build:single`; never edit it directly.
- `dist/`, `dist-api/`, `runtime/coach/dist/` are build outputs.
- `.workspace-runtime/` is the launcher's local copy of the Resume engine plus its installed
  Python venv and npm packages (git-ignored; delete it to force a clean reinstall).
- `resume-builder/app/` is copied from the upstream Resume Builder checkout by
  `npm run build:resume`; adapt it via `resume-builder/embedded.css` / `embedded.mjs`.
- `output/` and any `evidence/` folder are local screenshots and review captures (git-ignored).

## Commands

- First run on a fresh checkout: `npm ci` (otherwise `vite: command not found`).
- `npm run dev` for the dev server (also serves API routes); `npm run build`, `npm run build:single`,
  `npm run build:api` to rebuild.
- `npm test`, `npm run typecheck`, `npm run lint`, `npm run format:check`.
- Combined workspace: double-click `Start WSP Workspace.command` (or `npm run start:workspace`).
  Use the HTTP tab it opens; it keeps its port in `.workspace-port` so saved browser data stays put.
  Everything it runs lives in this folder. It needs `uv`, `node` 22 and `npm` on PATH; the first
  launch installs the Resume engine's dependencies into `.workspace-runtime/`.
- Launcher / gateway tests: `python3 -m unittest discover -s resume-builder -p 'test_*.py'`.
- Browser checks (`scripts/check-*.mjs`, `resume-builder/check-*.mjs`, `coach/check-*.mjs`) use the
  Playwright in `.workspace-runtime/resume`, so start the workspace once first. Point them at the
  running workspace with `WSP_WORKSPACE_ORIGIN=http://127.0.0.1:<port from .workspace-port>`.
- Keys go in `.env` (copy `.env.example`): `ANTHROPIC_API_KEY` for drills, study and mocks;
  `ELEVENLABS_*` for voice. Without keys the app falls back to rule-based scoring and scripted replies.
- `npm run build:resume` / `npm run build:coach` refresh the packaged modules from their upstream
  checkouts outside this folder (`~/Desktop/render-deploy-wsp`, the "WSP - HTML" Coach release).
  Only run them when deliberately pulling upstream changes; nothing else needs those folders.

## Skills in this folder

`.claude/skills/` holds two skills that load automatically here. Use them; they are the user's
preferred way of working.

**`ponytail` (every coding task, full mode by default).** Climb its ladder before writing code:
does this need to exist → already in this codebase → stdlib → native platform feature → installed
dependency → one line → only then the minimum code. Shortest correct diff, no unrequested
abstractions, deletion over addition. Never simplify away validation, data-loss handling, security
or accessibility. Leave one small runnable check for non-trivial logic. Switch with
`/ponytail lite|full|ultra`; off only on "stop ponytail" / "normal mode".

**`impeccable` (all UI work).** `/impeccable` with no argument shows a menu. Common commands:

- `critique` (UX review, scored) and `audit` (a11y, performance, responsive) to find problems;
- `polish` for the final pass before calling UI done; `distill` to strip clutter;
- `layout`, `typeset`, `clarify` (copy and errors), `adapt` (mobile), `harden` (edge cases, errors),
  `animate`, `colorize`, `quieter` / `bolder` for targeted refinement;
- `shape` to plan a new surface before coding; `document` / `init` to create context files.

Impeccable's context lives in the project root: `PRODUCT.md` (users, purpose, constraints; written
by `/impeccable init`) and `DESIGN.md` plus `.impeccable/design.json` (the current visual system,
"The Analyst's Desk", Bankers' Green; written by `/impeccable document` from the code). They
supersede `docs/design-direction.md` where they differ. Re-run `/impeccable document` after a
visual change that alters tokens or core components. For a narrow fix, the existing code is enough
context. A typical refinement sequence is `critique` → `distill` → the specific fix commands →
`polish`. For a small fix, use only the command that fits.

## YAGNI

Build what is needed now. No speculative features, config, abstractions, scaffolding, dependencies
or refactors "for later". Prefer, in order: no code; existing code; standard library; native
platform features; installed dependencies; the smallest clear implementation. No fake data,
placeholder behavior or TODO stubs unless asked.

## Rules for working here

- Do not change the questions: prompts, answers, IDs, classifications, difficulty, order and
  relationships are locked. Never invent metrics, questions, answers, progress or AI features.
- Keep study-state meanings stable (Mastered, Starred, Weak; Flag is for reporting a problem).
- Never put API keys, tokens or credentials in browser code, tracked files or logs.
  `.private/` and `.env` stay local and out of Git.
- WSP Red Book / Blue Book PDFs are licensed: never commit them or send their text to an outside service.
- Every UI change must work in light and dark themes, from 320px phones to large desktops, at 200%
  zoom, with keyboard access, visible focus, 44px targets and reduced motion.
- Before calling something done, verify it in the running app (rendered page, not just a
  successful build), and say plainly what was and was not checked. Run the smallest focused check
  that covers the change, not every suite.
- Never stop processes you didn't start. The workspace services (ports 18895, 18896, 4195 and the
  gateway port in `.workspace-port`) may be the user's live session. Test on a spare port instead.
- For cleanup, inventory first, prefer reversible moves (Trash) over permanent deletion, and get
  the user's OK before deleting.
- Git remote: `clementeschuster74-ops/wsp-career-prep`, working branch `career-workspace-release`.
  Render service `resume-builder` (https://resume-builder-mbce.onrender.com) **auto-deploys every
  push to that branch**, so a push is a production deploy. Don't commit, push or deploy without the
  user asking.
