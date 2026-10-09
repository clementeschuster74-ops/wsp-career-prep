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

The original `GeminiLiveMicrophone`, PCM, transport, playback, transcript and Plasma visual are
reused. A one-use short-lived Gemini token comes from the configured issuer; no private resume is
read or sent to issue it, and tokens are never stored in HTML, browser storage or logs.

Leaving Coach removes its iframe; a `pagehide` adapter calls the original voice-exit and
response-stop controls, because document teardown doesn't run React unmount effects. Leaving
Resume Builder, or entering Networking, cancels Resume voice while keeping the editor.

As of 2026-10-06, Gemini rejected live voice connections (code 1011) because of account billing
or quota; the UI explains this and offers Keep typing. Successful live spoken conversation is
unverified until that is resolved.
