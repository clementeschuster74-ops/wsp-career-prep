# Original 4194 Coach integration

Source is the original `WSP - HTML` release, revision `e99e7d79a6f07fd5727017e08e7309968c20a5ad`. Its release handoff identifies port4194 and the standalone artifact. The artifact SHA256 exactly matched `76f5084d189d3abb039245abb13a6d089ac3776a0389d351a49273ae8c1fbf6b`. The builder checks this provenance and refuses credential-bearing runtime configuration. The original checkout, private credential variant and saved data were not modified or copied.

`node scripts/build-coach.mjs` packages the verified keyless release with external integration adapters and hash-guarded source adaptations. The current approximately 11.8 MiB artifact retains its supplementary corpus and PDF engine; embedded Books and retrieval data were removed for the existing 512 MB deployment. The supplementary corpus does not replace or mutate the primary interview app's question bank.

## Feature and interface inventory

- Coach preserves text conversations, draft/history/memory, attached question context, imports/exports, stop/retry, rich responses, provider boundaries and data controls.
- Voice preserves the existing `GeminiLiveMicrophone`, PCM worklet/resampling, Gemini transport/setup, Book tools, player, transcript and Plasma visual. There is one microphone pipeline.
- Books remains an empty-state sidebar destination. Previously saved browser records are not cleared. Do not upload licensed book content or actual reader pages into Figma.
- Paper LBO is reached through the primary Question Bank and uses the original problem data, calculations, fields, timer and solution flow. Source adaptations initialize Coach directly, preserve typed voice drafts on End, and keep the native End control visible beside Send.

Mount `/coach/?view=coach`, `books`, or `paper-lbo` through the combined workspace at port18897. Same-origin parent messages `{type:'wsp-coach-navigate',view}` and `{type:'wsp-theme',theme}` use allowlisted values and check both source window and origin. The child replies `{type:'wsp-coach-ready'}`. The outer Coach, Books and Paper LBO destinations hide the duplicate original masthead. Paper LBO selects the original Practice launcher and replies `{type:"wsp-paper-lbo-back"}` when the user chooses Back to questions. The Coach empty-state mock starter replies `{type:"wsp-coach-start-mock"}` before the original chat drill handler runs, so the parent opens the primary Mock Interview setup. Other starters and freeform Coach messages are unchanged.

**Retain the visited Coach view, but stop its activity when leaving it.** The parent marks it hidden/inert and sends the origin/source-validated `{type:'wsp-coach-visibility',active:false}` message. The adapter invokes the native voice End, dictation Stop and generation Stop controls, reusing their cleanup rather than maintaining another audio pipeline. `pagehide` does the same before document teardown. Returning reuses the browsing context and draft; it never restarts voice automatically. Initial loading stays behind a stable skeleton until the actual composer and initial history layout are ready.

## Runtime and data boundaries

Use the launcher-selected stable origin (currently18898 on this machine), rather than treating historical18897 examples below as a fixed address. For Render the same adapters use the configured HTTPS origin. Books payloads are no longer shipped. Provider credentials remain server-side; public application access and the existing hosted Gmail privacy guard are unchanged.

The local launcher starts this checkout's `runtime/coach` on4195 with the same Books-free validation contract as Render. It preserves existing environment credentials, otherwise reads the existing DeepSeek/Brave Keychain entries into the child environment only. If credentials are unavailable, the packaged server retains its honest unconfigured/offline state. The original Books-enabled4194 application is not stopped or reused: its grounding contract is incompatible with the combined app's excluded Books payloads. `WSP_COACH_SOURCE` remains a frontend packaging input, not a local backend override.

Only approved `/coach-api/*` paths are forwarded to the fixed loopback Coach backend (4195 locally;4194 inside the hosted container). Original `/api/*` remains assigned to Resume Builder18895; the adapter namespaces original Coach fetches to avoid collisions. Host, Origin and decoded traversal checks precede forwarding. Original CSP script hashes remain valid; framing is limited to the same origin. Use the launcher-selected HTTP origin, not direct `file://`, for the complete merged service. Local `/healthz` reports `coachPort` so the launcher cannot silently reuse the old gateway routing; hosted health does not expose private ports.

Voice authentication reuses the configured Resume Builder issuer. The gateway accepts only an empty token request, supplies the issuer's blank template, drops its resume-specific setup, and returns a one-use short-lived token. No private resume is read or transmitted for this operation. The narrow WebSocket adapter then passes the original Interview Coach setup/audio/tools unchanged to Google's constrained Live endpoint. Tokens stay in memory and are never written to HTML, browser storage or logs. This follows Google's [WebSocket authentication reference](https://ai.google.dev/api/live.md) and [ephemeral-token guidance](https://ai.google.dev/gemini-api/docs/live-api/ephemeral-tokens).

The original4194 saved conversations, Books and settings remain on their original browser origin. The merged18897 workspace has separate storage. Its `wspCoach.v1`, `wspApplicationSettings.v1`, `questionBankReviewState.*`, playlists, Books and Paper LBO records do not collide with the primary interview `question-progress`/`theme`/`role` or Resume Builder storage. Use original export/import controls for intentional migration; no automatic overwrite or private-data copy occurs.

## Verification and current limitation

- `node coach/check.mjs`: token failure, delayed cancellation, single mint/socket, original payload forwarding, idempotent close and DOMContentLoaded runtime configuration without an API key.
- `python3 coach/check-api.py`: same-origin framing, Host/Origin/private-input rejection, unknown paths, encoded traversal and malformed issuer response cleanup. No paid calls.
- `node coach/check-browser.mjs`: original runtime, simulated billing recovery, Keep typing, exactly one fake microphone released, no token storage, retained Practice tools navigation and laptop containment. It also verifies typed voice draft handoff, simultaneous Send/End at 320/390 px, and navigation cleanup: the iframe becomes hidden, its track ends, its socket closes, and returning reuses the iframe without restarting voice. No physical microphone or provider request. The billing screenshot is explicitly synthetic.
- `node scripts/check-coach-loading.mjs`: delayed/failed loading, readiness, hidden/inert behavior, three warm returns at 1440/390 px, draft/context retention, one Coach document request, sliding mode alignment/interruption and reduced motion.
- Live Text Coach returned HTTP200 and rendered a correct depreciation explanation for one synthetic financial question, using isolated browser storage. See `evidence/text-coach-live.png`.
- Actual voice authentication issued a token (HTTP200), but Gemini closed the WebSocket with code1011 before setup completed, categorized as billing/quota. No audio was received and no physical microphone was activated. The visible recovery explains that account limit and offers Keep typing. Provider billing must be resolved before live spoken conversation can be verified; this integration does not change billing or purchase credits.

The original integration evidence above is historical. Current local UI verification, including emulated phone layouts, uses the `scripts/check-mobile*.mjs` browser checks. Physical devices, live microphone input and successful Gemini speech output remain unverified.

`node coach/check-navigation.mjs` checks Paper LBO entry, hidden duplicate navigation, original back behavior and the Coach mock starter routing signal without creating a second chat drill.
