# Resume Builder integration

The WSP sidebar embeds the complete existing Resume Builder frontend, including structured resumes, complete DOCX documents, Coach, Design, Review, Networking, job tools, import and export. It preserves the original application logic and public assets. `embedded.css` only adapts chrome to the shared shell; document paper geometry remains owned by the original renderer. Its colors come from a mirror of `src/index.css` tokens (same names and values); `node resume-builder/check-design-tokens.mjs` fails when they drift or a rule hard-codes a color.

## Open the combined workspace

Double-click `Start WSP Workspace.command` in the parent folder and use the HTTP browser tab it opens. On first use the gateway scans18897–18906 without stopping unrelated listeners. Its chosen port is persisted in `.workspace-port` and reused across restarts, preserving the browser storage origin. If that saved port is occupied by another service, startup reports the conflict rather than silently moving saved work to a different origin. Keep the local services running.

The launcher reuses a healthy service at port 18895. If absent, it starts the bundled `runtime/resume` engine, assembled with this folder's frontend into the ignored `.workspace-runtime/` exactly as the Dockerfile does. The first run installs its Python 3.12 venv (via `uv`), npm packages and Playwright Chromium there; later runs reinstall only when `requirements.txt` or `package-lock.json` change. Requirements: `uv`, `node` 22 and `npm` on PATH. Delete `.workspace-runtime/` to force a clean reinstall. It never restarts an existing process or logs credentials. Coach and the Resume engine read the same DeepSeek key: `DEEPSEEK_API_KEY` from the environment, else the macOS Keychain (account `codex-wsp-html`). A Resume engine that was already running keeps the key it started with.

AI requests never carry the candidate's contact details: `runtime/resume/ai_privacy.py` masks the name, email, phone, street address and links in every request and renders the page image the AI sees from a masked copy; AI edits never change the personal fields (edit them in Personal information). `check-ai-privacy.py` (run in the packaged runtime) proves this for every Resume AI request. An occupied, unhealthy port is an explicit error, not grounds to stop that process.

Manual gateway command from the WSP project: `python3 resume-builder/server.py --port 18897 --backend-port 18895`.

## Saved resumes and original data

Browser storage belongs to an origin. The existing library at **127.0.0.1:18895** stays there unchanged; the merged workspace has its own library at the gateway origin selected by the launcher. A healthy gateway for this checkout is reused to keep that origin stable. A fresh origin displays 20 fictional demo resumes (see Demo library below), none marked as Default. No user resumes, conversations, browser storage, credentials, outputs or private files were copied into this build.

To bring an existing library across, open the original Resume Builder, open any resume, and choose **More resume actions → Library & workspace → Back up library**. In the combined workspace use **Restore backup** from the same menu and follow the existing validation/recovery flow. The original remains untouched. That backup includes structured resumes, versions, review notes, complete Docs documents and their Coach conversations. Legacy Coach chats, saved jobs and Networking records are separate; use Networking's own backup for contacts/follow-ups. Do not clear the old origin before checking all desired records in the combined workspace.

## Runtime and portability boundary

This is a full frontend integration, not an offline rewrite of the Python application. The HTML loads the packaged Resume Builder assets from the gateway. Imports, analysis, actual PDF/DOCX exports, job services and AI use the bundled backend at 18895. AI/voice also need the original provider connection and account availability. No capabilities are simulated. If the backend is unavailable, the app shows its recovery state rather than an empty replacement library.

The copied frontend is approximately 35 MiB, mostly the 32 MiB SuperDoc engine/workers; the demo resume corpus is under 1 MiB. Its exact files and hashes are in `manifest.json`. Distributing only the main HTML is insufficient for Resume Builder; share the whole project folder (the launcher installs the backend's dependencies on first run).

The resume page allows framing only by the same origin. Open the compiled HTML through the launcher-selected HTTP origin, not directly as `file://` or from another preview port. Local Host and Origin checks are retained, and the gateway forwards `/api/` and `/fonts/` to the fixed Resume backend, and the separate `/coach-api/` namespace to the fixed Coach backend; it is not a general proxy. Content-hashed bundles are cached as immutable, images and fonts for a day, and code and HTML revalidate on every load (API responses are never cached).

The gateway routes interview `/api/drill`, `/api/session`, `/api/interview` and interview voice endpoints to the packaged API at18896. Build it with `npm run build:api`; provider keys remain server-side and the existing offline fallback remains available. GPT-Live voice is served by the gateway itself at `/coach-api/live/session` and `/coach-api/live/delegate` (`live_voice.py`). Resume Coach's voice is the AI Coach's: `voice.mjs` puts its engine (`src/lib/liveVoice.ts`) and orb behind upstream's voice interface, and `npm run build:resume` bundles it into `app/wsp-voice.mjs` (in place of upstream's WebGL orb). Each spoken turn runs as a Coach message; dictation stays Gemini's. Check job match keeps its one evidence-backed score and, after [Resume-Matcher](https://github.com/srbhr/Resume-Matcher)'s keyword gap analysis (Apache-2.0), lists the job's missing keywords and, for a tailored copy, those its base resume has (`runtime/resume/keyword_gaps.py`, the same on every run, no AI call; check it with `python check-keyword-gaps.py` in the assembled engine). For a self-contained Render runtime, see the parent README and Dockerfile.

## Demo library

`demo-resumes/candidates.json` holds 20 fictional finance candidates graded 1 to 10 (two per grade), each with intentional issues, a source-file layout (WSP banking template, two-column, contact in a table, header or footer, body in a table, dates on the left, dingbat bullets, keyword table, plain text, one image-only scan), the fields a correct parser should read back and the risks it should flag. `.workspace-runtime/python/bin/python -I resume-builder/demo-resumes/generate.py` rebuilds `app/assets/test-resumes/` from it byte for byte: the source PDFs/DOCX, `demo-library.json` (what a fresh origin starts with; the first resume is also the canonical seed whose section skeleton blank and imported resumes copy) and `manifest.json`, and refreshes their hashes in `manifest.json` here. Contact details use 555-01xx numbers and `example.com`.

`python3 resume-builder/demo-resumes/calibrate.py <backend-port>` scores each library resume and each uploaded source file and compares the import read-back with the expected fields, then prints Spearman correlations against the grades. Use it before and after changing the score or the importer.

## Rebuild and verify

`node scripts/build-resume.mjs [path-to-original-resume-checkout]` copies only the original public allowlist and approved asset folders. It does not modify the original checkout. Application builds stay owned by the parent WSP build scripts.

The packaging adapter keeps the editor tabs, live paper and selection overlays in the same collapse/expand animation, and observes preview-stage resizing from the outer sidebar. `node resume-builder/check-panel-motion.mjs` checks their frame-by-frame alignment, interrupted toggles, reduced motion, both themes, document proportions and unchanged saved data. Set `WSP_WORKSPACE_ORIGIN` if the gateway is not on port 18898.

`python3 resume-builder/check.py` checks the running gateway, asset integrity, upstream bootstrap, rejected foreign origins/hosts, traversal rejection and frame restriction. Browser verification uses isolated synthetic storage so original and user libraries remain unchanged.

`node resume-builder/check-browser.mjs` exercises editing, save/reload, real PDF/DOCX export, DOCX import and the native SuperDoc runtime. The verified synthetic export artifacts and sizes are in `evidence/exports.json`: one-page PDF (117,144 bytes) and DOCX (462,582 bytes), with the exported DOCX re-imported successfully into six sections. Provider AI, microphone/audio, Gmail and live jobs were preserved but not exercised with live accounts during this integration.

Leaving this section sends a validated inactive-state message that invokes the original voice cancellation function. The document editor remains mounted so switching sections preserves editing context.

Networking is a separate outer sidebar destination and shares the one retained Resume iframe. The duplicate Resumes/Networking switch is hidden; Contacts, Firms and Follow-ups remain inside Networking. Host navigation sends `{type:'wsp-resume-navigate',view:'resume'|'networking',requestId:number}`. The child replies `{type:'wsp-resume-view',view:actualView,requestId}` only after the existing save/navigation flow commits or declines the request. Startup waits for the original app, and newer requests supersede older ones. The host opens the iframe with `?theme=light|dark` (a direct open follows the shell's saved theme, then the system), and a failed startup posts `{type:'wsp-resume-failed'}` so the host shows its recovery at once. Open forms block switching without discarding their draft. Native Docs is flushed and retained, so returning resumes the same editor rather than opening the library. Voice is canceled on a Networking navigation intent.

`node resume-builder/check-navigation.mjs` checks direct Networking startup, correlated replies/latest intent, native document identity and immediate edit preservation, and an unfinished CRM form blocking navigation. All test data is isolated.

`node resume-builder/check-opening.mjs` checks that example resumes are never the default or silently tailored, that pasted text keeps its draft and opens in the editor, and that a Text to review section blocks download. Run it on a fresh profile against a workspace without AI keys.
