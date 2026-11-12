# WSP Interview Prep (Wall Street Prep Select)

Investment banking interview prep: a role-based question bank with AI-scored drills, AI study
sessions, mock interviews, a Home dashboard (path to ready, streak, level, achievements), and
embedded Resume Builder, Networking and Coach. Desktop and mobile.

Built with ChatGPT/Codex earlier; names like Keychain account `codex-wsp-html` are leftovers, not
instructions. The parent folder's `PRODUCT.md`/`DESIGN.md` describe another product: ignore them.

## Read first

- `docs/CURRENT_STATE.md`: how the app works, ports, hosting, operations.
- `README.md`: setup and scripts. `resume-builder/README.md`, `coach/README.md`: module contracts.
- `PRODUCT.md`, `DESIGN.md`: product and visual system. Color truth is `src/index.css`.
- `docs/SYSTEM_DESIGN_PRINCIPLES.md`: apply the relevant parts to AI calls, stored data, releases.

## Layout

- `src/`: the app (Vite, React 19, TypeScript, Tailwind v4; `@/` = `src/`). Questions in
  `src/data/questions/` (1,852, locked); progress in `localStorage` (`src/data/progress.ts`).
- `server/`: AI prompts and calls; `api/` wraps them as HTTP. Keys stay server-side. Every AI turn
  carries the student model (`src/data/learner.ts`, added by `src/lib/withLearner.ts`): bands and
  counts, never scores; it tailors replies and never changes scoring.
- `resume-builder/` (frontend + gateway `server.py`), `coach/` (frozen bundle `index.html`, adapted
  only via `embedded.js`/`embedded.css`), `runtime/` (Resume and Coach engines).
- `runtime/` is built by `scripts/package-runtime.mjs` from pinned upstream + `scripts/*.patch`;
  change it through a patch and update `runtime/manifest.json`.
- Generated, never hand-edit: `WSP Interview Prep.html` (`npm run build:single`), `dist/`,
  `dist-api/`, `runtime/coach/dist/`, `resume-builder/app/`, `.workspace-runtime/`, `output/`.

## Commands

- `npm ci`, `npm run dev`, `npm run build`, `npm test`, `npm run typecheck`, `npm run lint`,
  `npm run format:check`. Full CI gate: `npm run check`.
- Workspace: `Start WSP Workspace.command` (needs `uv`, node 22, npm).
- Gateway tests: `python3 -m unittest discover -s resume-builder -p 'test_*.py'`.
- Browser checks (`*/check-*.mjs`): set `WSP_WORKSPACE_ORIGIN` to a running workspace.
- Keys in `.env`: `DEEPSEEK_API_KEY` (all app AI), `OPENAI_API_KEY` (voice: GPT-Live, spoken
  lines, dictation; gateway only). Never Anthropic keys.
- Re-run `npm run build:coach` when questions change.

## How to work

- Simplest solution that fully works; Ponytail full mode (`.claude/skills/ponytail`). YAGNI, no
  redundancy, deletion over addition, no fake data or stubs.
- Push back when something looks wrong. If an ask, a design choice or a decision seems likely to
  hurt the product (it fights the platform, breaks accessibility, contradicts an earlier
  decision), say so plainly with the reason and a better option, then do what the owner decides.
- Open–Closed: prefer components open for extension and closed for modification, particularly
  in stable or frequently extended code. Extend working code without modifying it when practical,
  but add no abstraction or complexity just to enforce this; modify or refactor when that gives a
  simpler, cleaner or more maintainable design. Simplicity, modularity, backward compatibility and
  long-term maintainability come before rigid adherence to any principle.
- Never simplify away validation, data-loss handling, security or accessibility. Leave one small
  check for non-trivial logic.
- UI: follow `DESIGN.md` and reuse existing components and `--color-*` tokens. Use Impeccable
  commands (`/critique`, `/polish`, `/audit`, ...). Must work light and dark, 320px to desktop,
  200% zoom, keyboard, visible focus, 44px targets, reduced motion.
- Menus and dropdowns: always open downward from their control, never flipped up over it (scroll
  to make room, `src/lib/dropDown.ts`); only a composer pinned to the window's bottom opens up. The
  chosen option is bold Prep Cyan on the Brand Soft tint, with no check icon. A star or mark sits
  right before its name; in the Applications tracker the star leads the row, before the status, and
  names start flush left.
- Always: a dashboard's first screen fits the viewport as a complete composition, ending at the end
  of a section, never cut off mid-tile at the bottom; scrolling after that is fine. Never clip
  text. Details in `Apple/DESIGN.md` (The First Screen Rule, The Whole Words Rule).
- Few words on screen. Say a thing once: no line that describes what an icon, a title or an earlier
  line already says, no helper sentence under a label that is clear alone, no paragraphs of
  warnings under a field (show a short count that opens to the detail). Where a known glyph says
  it (a plus for Add), use the glyph with an accessibility label, not the word.
- AI model changes: compare with `npm run qa` first. App AI is DeepSeek only (`server/deepseek.ts`).
- Subagents: cheapest model that does the job; avoid low effort on Opus/Sonnet.

## Rules

- Never change question content, IDs or classifications. Never invent metrics, questions or progress.
- Keep study states stable: Mastered, Starred, Weak; Flag reports a problem.
- Results are bands (Shaky, Almost There, Nailed It), never numbers; a mock's average is the one
  exception. Always write "Wall Street Prep" in full in visible text, never "WSP".
- No keys or credentials in browser code, tracked files or logs. `.env`, `.private/` stay local.
- Never commit Red Book / Blue Book PDFs or send their text to an outside service.
- Verify in the running app before calling something done; say what was and wasn't checked. Run
  the smallest check that covers the change.
- Don't stop processes you didn't start. Ports 18895, 18896, 4195 and `.workspace-port` may be the
  user's live session; test on spare ports and pass all four gateway port flags.
- Cleanup: inventory first, move to Trash, ask before deleting.
- Git: `clementeschuster74-ops/wsp-career-prep`, branch `career-workspace-release`. Every push
  deploys to Render (https://resume-builder-mbce.onrender.com). Don't commit, push or deploy unless
  asked.

## Reports

Outcome first in one or two lines, then a few bullets: what changed, what was checked, what needs a
decision. Prefer a screenshot or table to prose. Link files as `path:line`.

Emails and messages drafted for the owner: open with "Hello <name>," and close with "Sincerely,";
plain human wording, no bold.
