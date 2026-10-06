# Original 4194 Coach integration

Source is the original `WSP - HTML` release, revision `e99e7d79a6f07fd5727017e08e7309968c20a5ad`. Its release handoff identifies port4194 and the standalone artifact. The artifact SHA256 exactly matched `76f5084d189d3abb039245abb13a6d089ac3776a0389d351a49273ae8c1fbf6b`. The builder checks this provenance and refuses credential-bearing runtime configuration. The original checkout, private credential variant and saved data were not modified or copied.

`node scripts/build-coach.mjs` packages the verified keyless release with external integration adapters. The 29.9MiB artifact includes its existing corpus, PDF engine, approved embedded Books and knowledge packs. Existing source documentation describes older counts; the verified rendered release contains 3,721 questions. This supplementary corpus does not replace or mutate the primary interview app's question bank.

## Feature and interface inventory

- Coach preserves text conversations, draft/history/memory, attached question context, imports/exports, stop/retry, rich responses, provider boundaries and data controls.
- Voice preserves the existing `GeminiLiveMicrophone`, PCM worklet/resampling, Gemini transport/setup, Book tools, player, transcript and Plasma visual. There is one microphone pipeline.
- Books preserves its original reader, local book data, selections/citations and Book Assistant. Do not upload licensed book content or actual reader pages into Figma.
- The original six-destination source remains packaged unchanged, but its Practice tools destination is removed from the outer navigation. Paper LBO is reached through the primary Question Bank and uses the original problem data, calculations, fields, timer and solution flow.

Mount `/coach/?view=coach`, `books`, or `paper-lbo` through the combined workspace at port18897. Same-origin parent messages `{type:'wsp-coach-navigate',view}` and `{type:'wsp-theme',theme}` use allowlisted values and check both source window and origin. The child replies `{type:'wsp-coach-ready'}`. The outer Coach, Books and Paper LBO destinations hide the duplicate original masthead. Paper LBO selects the original Practice launcher and replies `{type:"wsp-paper-lbo-back"}` when the user chooses Back to questions. The Coach empty-state mock starter replies `{type:"wsp-coach-start-mock"}` before the original chat drill handler runs, so the parent opens the primary Mock Interview setup. Other starters and freeform Coach messages are unchanged.

**Unmount the Coach iframe when leaving it.** Do not retain it hidden with a live microphone, audio player or streamed request. The adapter handles `pagehide` by invoking the original voice-exit and response-stop controls before document teardown. That reuses `endVoice → releaseResources` to close the transport/player and stop the one microphone; React unmount effects alone are insufficient when a whole iframe is removed. This is deliberately distinct from retaining an inactive Resume Builder draft editor.

## Runtime and data boundaries

Use the launcher-selected stable origin (currently18898 on this machine), rather than treating historical18897 examples below as a fixed address. For Render the same adapters use the configured HTTPS origin. The packaged server in `runtime/coach` validates the existing publication payload and serves both real Books without committing raw licensed source inputs. Provider credentials stay in Render environment settings behind the workspace access gate.

The launcher restores the original supported Coach server at4194 through its existing `serve-with-deepseek.mjs` Keychain wrapper. Durable keys stay with the server. If Keychain is unavailable, it starts the original unconfigured server so offline features and honest recovery remain available. `WSP_COACH_SOURCE` can point to another complete installation, but rebuild provenance must be reconciled before copying another artifact.

Only approved `/coach-api/*` paths are forwarded to fixed loopback4194. Original `/api/*` remains assigned to Resume Builder18895; the adapter namespaces original Coach fetches to avoid collisions. Host, Origin and decoded traversal checks precede forwarding. Original CSP script hashes remain valid; framing is limited to the same origin. Use the main compiled HTML through `http://127.0.0.1:18897/`, not direct `file://`, for the complete merged service.

Voice authentication reuses the configured Resume Builder issuer. The gateway accepts only an empty token request, supplies the issuer's blank template, drops its resume-specific setup, and returns a one-use short-lived token. No private resume is read or transmitted for this operation. The narrow WebSocket adapter then passes the original Interview Coach setup/audio/tools unchanged to Google's constrained Live endpoint. Tokens stay in memory and are never written to HTML, browser storage or logs. This follows Google's [WebSocket authentication reference](https://ai.google.dev/api/live.md) and [ephemeral-token guidance](https://ai.google.dev/gemini-api/docs/live-api/ephemeral-tokens).

The original4194 saved conversations, Books and settings remain on their original browser origin. The merged18897 workspace has separate storage. Its `wspCoach.v1`, `wspApplicationSettings.v1`, `questionBankReviewState.*`, playlists, Books and Paper LBO records do not collide with the primary interview `question-progress`/`theme`/`role` or Resume Builder storage. Use original export/import controls for intentional migration; no automatic overwrite or private-data copy occurs.

## Verification and current limitation

- `node coach/check.mjs`: token failure, delayed cancellation, single mint/socket, original payload forwarding, idempotent close and DOMContentLoaded runtime configuration without an API key.
- `python3 coach/check-api.py`: same-origin framing, Host/Origin/private-input rejection, unknown paths, encoded traversal and malformed issuer response cleanup. No paid calls.
- `node coach/check-browser.mjs`: original runtime, simulated billing recovery, Keep typing, exactly one fake microphone released, no token storage, retained Practice tools navigation and laptop containment. It also starts a simulated active voice session in the actual combined parent, navigates to Question Bank, and verifies the iframe is removed, its track is ended, and its socket is closed. No physical microphone or provider request. The billing screenshot is explicitly synthetic.
- Live Text Coach returned HTTP200 and rendered a correct depreciation explanation for one synthetic financial question, using isolated browser storage. See `evidence/text-coach-live.png`.
- Actual voice authentication issued a token (HTTP200), but Gemini closed the WebSocket with code1011 before setup completed, categorized as billing/quota. No audio was received and no physical microphone was activated. The visible recovery explains that account limit and offers Keep typing. Provider billing must be resolved before live spoken conversation can be verified; this integration does not change billing or purchase credits.

Laptop-only refinement preserved document/Book cover colors and the supplied Plasma asset. Physical devices, mobile layouts, live microphone input and successful Gemini speech output were not verified in this integration.

`node coach/check-navigation.mjs` checks Paper LBO entry, hidden duplicate navigation, original back behavior and the Coach mock starter routing signal without creating a second chat drill.
