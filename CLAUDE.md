# WSP Interview Prep (Wall Street Prep Select)

Investment banking interview prep platform for Wall Street Prep Select participants: a role-based
question bank with AI-scored drills, AI-tutored study sessions, AI mock interviews, a Progress
dashboard, plus an embedded Resume Builder, Networking, and Coach. Goal: a launch-ready
desktop and mobile product where candidates know what to study, practice effectively, and see
their improvement.

This project was built with ChatGPT/Codex and is now worked on with Claude Code. Some docs and
names (Keychain account `codex-wsp-html`, "gpt" reviewers in old review logs) are leftovers from
that; they are not instructions.

## Read first

- `README.md`: setup, scripts, layout, workspace launcher.
- `docs/CURRENT_STATE.md`: how the app works today (navigation, content and data model, placement
  test and plan, AI and voice), plus packaging, local ports, Render hosting and operations.
- `resume-builder/README.md`, `coach/README.md`: the embedded modules' contracts and saved data.
- `docs/SYSTEM_DESIGN_PRINCIPLES.md`: scalability and reliability principles. Apply the ones relevant to a
  change (AI calls, stored data, hosting limits, releases); it never overrides the YAGNI rules below.
- `PRODUCT.md` and `DESIGN.md`: product truth and the visual system (see Skills below). **The code
  is the source of truth for color**: brand green `--color-brand` in `src/index.css`.

Historical (useful background, not current instructions): `docs/coaching-outline.md` (the Red
Book outline behind `curriculum.ts`), `docs/MOCK_INTERVIEW_AGENT.md` (the original mock spec; the
app wins where they differ), `docs/TIER_REVIEW.md` (review notes for the retired tiers). Older
review logs, the Figma build scripts, `vercel.json` and the old design-direction doc were moved to
the Trash on 2026-10-09. The product overview, data architecture, placement-and-plan,
backend-optimization and combined-workspace docs were merged into `docs/CURRENT_STATE.md` and
moved to the Trash on 2026-10-12. All are recoverable from Git history.

Current reference: `docs/CURRENT_STATE.md`.

The parent folder's `PRODUCT.md` / `DESIGN.md` describe an older, different product (IB Question
Bank). Ignore them.

## Where things live

- `src/` is the source of truth (Vite + React 19 + TypeScript + Tailwind v4). `@/` = `src/`.
  - `src/data/questions/` holds the 2,104 canonical questions; `askTiers/`, `concepts/`,
    `chapters/`, `curriculum.ts` hold how often each question is asked per role, concept maps,
    study sessions and topic priorities (from the Wall Street Prep Red Book).
  - `src/data/progress.ts` is everything the learner has done, kept in `localStorage`.
- `server/` holds the AI prompts and DeepSeek / ElevenLabs calls; `api/` wraps them as HTTP handlers
  (bundled into `dist-api/` by `npm run build:api`). API keys stay server-side only.
- `qa/` holds the AI QA agents (`npm run qa`, makes live DeepSeek calls).
- `resume-builder/` (Resume Builder frontend + local gateway), `coach/` (Coach release), and
  `runtime/` (the backend engines for Resume and Coach) are the packaged modules for the combined
  workspace.
- `scripts/` holds build, packaging and browser check scripts.

## Generated files (never hand-edit)

- `WSP Interview Prep.html` is the standalone build of the app: build output, not in git. Build it
  from `src/` with `npm run build:single` before opening it, and before the local gateway's
  `/WSP%20Interview%20Prep.html` and the "Open the full local workspace" link work.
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
  Playwright in `.workspace-runtime/resume`, and most open `WSP Interview Prep.html`, so run
  `npm run build:single` and start the workspace once first. Point them at the
  running workspace with `WSP_WORKSPACE_ORIGIN=http://127.0.0.1:<port from .workspace-port>`.
- Keys go in `.env` (copy `.env.example`): `DEEPSEEK_API_KEY` for all the app's AI (drills, study,
  mocks, plan); `OPENAI_API_KEY` for GPT-Live voice only; `ELEVENLABS_*` for spoken audio. The
  app never uses Anthropic API keys. Without keys it falls back to rule-based scoring and scripted
  replies.
- `npm run build:resume` / `npm run build:coach` refresh the packaged modules from their upstream
  checkouts outside this folder (`~/Desktop/render-deploy-wsp`, the "WSP - HTML" Coach release).
  Only run them when deliberately pulling upstream changes; nothing else needs those folders.
  The Coach's question bank is generated from `src/data/questions/` (`scripts/coach-questions.mjs`),
  so also re-run `npm run build:coach` whenever the questions change; the bundle and the Coach
  server data must come from the same build.

## Engineering standard (always on)

Work like a high-end engineering team: the simplest, most structured solution that fully solves
the problem, with no redundancy and the smallest footprint in code and file size.

- **Ponytail is always active in full mode** for every coding task (`.claude/skills/ponytail`;
  switch with `/ponytail lite|full|ultra`, off only on "stop ponytail"). Climb its ladder before
  writing code: does this need to exist → already in this codebase → standard library → native
  platform feature → installed dependency → one line → only then the minimum code.
- **YAGNI.** Build what is needed now. No speculative features, config, abstractions, scaffolding,
  dependencies or refactors "for later". No fake data, placeholder behavior or TODO stubs.
- **No redundancy.** Reuse before adding; one source of truth per fact, token or behavior. Delete
  dead code, duplicate files and stale docs instead of keeping them "just in case" (move to Trash;
  Git history keeps them).
- **Small and clear.** Shortest correct diff, deletion over addition, readable over clever. Keep
  bundles, assets and docs lean; don't add files whose content belongs in an existing one.
- **Design for scale only where evidence or a stated requirement calls for it**, using
  `docs/SYSTEM_DESIGN_PRINCIPLES.md`: bound inputs, time and spend on every AI call, version stored
  data, and keep a fallback and a way back for each release.
- **Never simplify away** validation, data-loss handling, security or accessibility. Leave one
  small runnable check for non-trivial logic.

## Reports (always on)

Report changes briefly and show them. No walls of text.

- Lead with the outcome in one or two lines, then at most a few short bullets (what changed, what
  was and was not checked, what needs the user's decision).
- Illustrate whenever a picture beats words: a screenshot of the rendered change, a before/after
  pair, a small table or diagram. Prefer these over describing the change in prose.
- Link files as `path:line`; don't paste diffs or restate code.
- Skip process narration, background and caveats that don't change what the user does next.

## Model and effort choice (cost guide)

Pick the model and effort together, by cost per task, not by model name. A smaller model at high
effort often beats a bigger model at low effort for less money. This comes from the Artificial
Analysis cost-vs-intelligence chart (2026). It shows the general direction, not a fixed rule:

| Instead of                  | Use                                     | Why                            |
| --------------------------- | --------------------------------------- | ------------------------------ |
| Opus low (~42, ~$0.55/task) | Haiku max (~44, ~$0.22)                 | smarter and about 2.5x cheaper |
| Sonnet low (~35, ~$0.35)    | Haiku medium/high (~35-38, ~$0.05-0.08) | same score, ~5x cheaper        |
| Sonnet xhigh (~52, ~$2)     | Opus high (~54, ~$1.8)                  | smarter and cheaper            |
| Opus xhigh (~56, ~$5.5)     | Sonnet max (~56, ~$3.5)                 | same score, cheaper            |

- Start from the cheapest point on the Pareto line that does the job: Haiku (high/xhigh/max) for
  short, well-specified, high-volume work. That covers scoring, classification, extraction,
  subagent searches and rote edits.
- Step up to Sonnet medium or Opus medium/high only when the task needs it: open-ended reasoning,
  long context, tricky code, or a quality check against the cheaper model that it failed.
- Avoid low effort on Opus or Sonnet: those settings fall below the Pareto line. Reserve
  xhigh/max on Opus/Sonnet for the hardest, rarest tasks.
- This applies to Claude Code subagents. The app's own AI runs on DeepSeek only
  (`DEEPSEEK_MODELS` in `server/deepseek.ts`: flash for drill scoring, expert for tutoring, mocks,
  plan and the `qa/` agents). Before changing a model in the app, compare `npm run qa` with
  `DRILL_MODEL=<candidate>` against the current model (the QA student and judge stay on expert).
  QA covers drills and study sessions only; check mock interviews by hand. Measured quality wins
  over this chart.

## Skills

- **Ponytail** lives in this project (`.claude/skills/ponytail`); see above.
- **Impeccable** (all UI work) is installed once, user-wide, in `~/.claude/skills/impeccable`.
  Each of its 22 commands is also its own skill, so call it directly (`/critique`, `/polish`, ...)
  or via `/impeccable <command>`:
  - find problems: `critique` (UX review, scored), `audit` (a11y, performance, responsive);
  - plan and context: `shape` (plan a surface before coding), `init` (PRODUCT.md), `document`
    (DESIGN.md), `extract` (consolidate tokens and components);
  - refine: `distill`, `layout`, `typeset`, `clarify` (copy, errors), `adapt` (mobile), `harden`
    (edge cases), `onboard` (first run, empty states), `optimize` (performance);
  - intensity: `quieter`, `bolder`, `colorize`, `animate`, `delight`, `overdrive`;
  - finish: `polish`; iterate visually: `live`.

  Typical refinement: `critique` → `distill` → the specific fix commands → `polish`. For a small
  fix, use only the command that fits.

### When to call which Impeccable command (examples from this app)

| Situation                                                             | Call                                           |
| --------------------------------------------------------------------- | ---------------------------------------------- |
| Building a new surface (filling the empty Books library, a new mode)  | `/shape` first, then build, then `/polish`     |
| "Progress feels busy" / a screen with too many competing elements     | `/critique`, then `/distill`                   |
| Before a release, or after a large UI change                          | `/audit` (a11y, 320px, 200% zoom, dark)        |
| Question Bank filters or rows break on phones                         | `/adapt`                                       |
| Spacing or alignment off on a page (Progress cards, mock setup)       | `/layout`                                      |
| Headings and labels lack hierarchy (Report Card, study session intro) | `/typeset`                                     |
| Confusing labels, buttons or error text (AI unavailable, voice off)   | `/clarify`                                     |
| A new learner sees blank screens (no drills yet, empty lists)         | `/onboard`                                     |
| Long answers, failed AI calls, no network, huge lists                 | `/harden`                                      |
| Slow load or janky scrolling (the 2,104-question list)                | `/optimize`                                    |
| A state change needs feedback (scored answer, mastered toggle)        | `/animate`, within the DESIGN.md motion tokens |
| The same button/chip styled three ways, or hard-coded colors          | `/extract`                                     |
| Trying visual variants of one element live in the browser             | `/live` (needs `npm run dev`)                  |
| Final pass on any finished UI change                                  | `/polish`                                      |

The design is deliberately quiet, so `/quieter` fits more often than the intensity commands.
`/bolder`, `/colorize`, `/delight` and `/overdrive` are rare here: DESIGN.md forbids glows,
gradients, large green fills and decorative motion, so use them only when asked and keep the result
inside those rules.

### Referencing the design

Impeccable reads its context from the project root: `PRODUCT.md` (users, purpose, constraints),
`DESIGN.md` and `.impeccable/design.json` (the current visual system, "The Analyst's Desk",
Bankers' Green, taken from the code). Before any UI work, read the parts of `DESIGN.md` that apply
and name them in the plan, for example:

- a color decision → The Highlighter Rule (green only for selected, current, improving) and The
  Twin Token Rule (only `--color-*` tokens from `src/index.css`);
- a question list → the Question Row signature; any AI mode → the AI Composer and Coach
  Conversation signatures;
- every change → the Do's and Don'ts (44px targets, focus ring, motion tokens, locked study-state
  order and colors).

### Continuing the design

New work extends the existing system; it doesn't start a new one.

- Reuse before adding: existing components (`src/components/shared/` and the matching feature
  folder) and existing tokens. A new token or component variant needs a reason no existing one
  covers.
- A new surface matches its nearest sibling: a new list looks like the Question Bank rows, a new
  AI mode uses the shared composer and conversation, a new dashboard block follows the Progress
  cards.
- When a change alters tokens or a core component, run `/document` afterwards so `DESIGN.md` and
  `design.json` stay true to the code. When the audience or purpose changes, update `PRODUCT.md`
  (`/init`).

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
