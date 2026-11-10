# ADR-0001: Keep or remove Gemini and ElevenLabs

**Status:** Superseded in part (2026-11-08): ElevenLabs removed and voice moved to OpenAI; Gemini kept for job search only. See Outcome.
**Date:** 2026-10-12
**Deciders:** the project owner

## Context

The product's AI policy is DeepSeek for all text AI and OpenAI GPT-Live for live voice. Two other
providers still ship:

**ElevenLabs** (first-party code, freely editable) has one feature: the interviewer's spoken voice
in Question Bank drills and the AI composer's read-aloud.

- Code: `server/voice.ts`, `api/voice/index.ts`, `api/voice/status.ts`, `src/lib/speech.ts`
  (`useVoice`), gateway label `resume-builder/server.py:98`.
- Keys: `ELEVENLABS_API_KEY` + `ELEVENLABS_VOICE_ID` (both needed), optional `ELEVENLABS_MODEL`.
- Fallback already coded and tested: when `/api/voice/status` says `{voice:false}`, a request fails
  or playback is blocked, the browser's `speechSynthesis` speaks instead (`src/lib/speech.test.ts`,
  `scripts/check-api.mjs`).
- `/api/voice/status` reports ElevenLabs only (`api/voice/status.ts`), so the live site's
  `voice:false` (observed 2026-10-12) means ElevenLabs is already not configured in production and
  drills already use the browser voice.

**Gemini** (`GEMINI_API_KEY`, model `gemini-3.6-flash`) lives in the packaged Resume runtime, which
is copied from a pinned upstream by `scripts/package-runtime.mjs` and hash-checked by
`runtime/manifest.json`, so edits go through `scripts/*.patch` files and a repackage:

- G1 Resume dictation (both mic buttons): `runtime/resume/voice_service.py`. No key: the UI says
  "Voice is off on this workspace". No browser speech fallback in the Resume Builder.
- G2 Resume Coach web research ("search the web…" in chat): `ai_service.coach_web_research` via
  `job_web_search.py`. No key: the reply is a job-search "off" message (a small existing wording
  defect).
- G3 Daily job-openings watch: `watch_jobs.py` searches about 30 firms a day in the background,
  through gateway admission. No key: each firm records "Web job search is off"; the official job
  feeds keep working.
- G4 Leftover Gemini Live code, already non-functional: `resume-builder/app/voice.mjs` (overridden
  by GPT-Live) and the frozen Coach bundle `coach/index.html` (settings strings, CSP hosts, hidden
  by `coach/embedded.css`). Removing it needs a rebuilt upstream bundle.

When this was written, `render.yaml` declared `GEMINI_API_KEY`, `ELEVENLABS_API_KEY` and
`ELEVENLABS_VOICE_ID`, and `scripts/start-workspace.py` passed both providers' keys to all three
private engines. Now `render.yaml` declares `DEEPSEEK_API_KEY`, `GEMINI_API_KEY` and
`OPENAI_API_KEY`, and `scripts/start-workspace.py` strips `OPENAI_API_KEY` (and the owner, database
and internal-token variables) from the private engines' environment, so only the Gemini key still
reaches them. Whether `GEMINI_API_KEY` is set on the live Render service is unverified.

## Decision

Not made as a single choice; see Outcome for what shipped. The options below are kept as written.

## Outcome (2026-11-08)

What the code at `03e13f09` does:

- **Voice and dictation are OpenAI's.** The gateway serves `/api/voice/status`, `POST /api/voice`
  (spoken lines, `gpt-4o-mini-tts`) and `POST /api/voice/transcribe` (dictation) with the OpenAI
  key ([`resume-builder/server.py`](../../resume-builder/server.py) `audio()`,
  [`resume-builder/live_voice.py`](../../resume-builder/live_voice.py)); the browser side is
  [`src/lib/openaiVoice.ts`](../../src/lib/openaiVoice.ts). Resume dictation uses the same route
  through the rebuilt `resume-builder/app/voice.mjs` adapter. The browser voice
  ([`src/lib/speech.ts`](../../src/lib/speech.ts)) remains the fallback when OpenAI is off.
- **ElevenLabs is removed.** `server/voice.ts`, `api/voice/index.ts` and `api/voice/status.ts` no
  longer exist, and no code, `render.yaml` or `.env.example` entry mentions it. This is Option C.
- **Gemini is kept for job search only** (G2 and G3: `runtime/resume/job_web_search.py`,
  `watch_jobs.py`, `GEMINI_API_KEY` in `render.yaml`). It is not removed, so Option D was not taken
  and the owner question about the daily job watch is still open (see
  [whole-app-code-review.md](../whole-app-code-review.md)).
- **`runtime/resume/voice_service.py` is still present but unused** for dictation (it is still
  imported by `runtime/resume/server.py` and by `job_web_search.py` for the key check), as is the
  leftover Gemini Live code in G4.
- `PRODUCT.md` states this policy; `Apple/FEATURES.md` row OD-06 still lists the Gemini decision
  as open.

## Options Considered

### Option A: Keep both (status quo)

| Dimension  | Assessment                                                         |
| ---------- | ------------------------------------------------------------------ |
| Complexity | None now; two extra providers to keep patched and documented       |
| Cost       | Gemini spend if its key is set (G3 runs daily without user action) |
| Risk       | Two more key/billing/privacy surfaces than the stated policy       |
| Effort     | 0                                                                  |

**Pros:** no feature loss. **Cons:** contradicts the DeepSeek + GPT-Live policy; background Gemini
spend; dead Gemini Live code keeps shipping.

### Option B: Turn both off by configuration only

Unset `GEMINI_API_KEY` and the ElevenLabs keys on Render and drop them from `render.yaml`.

| Dimension  | Assessment                                                       |
| ---------- | ---------------------------------------------------------------- |
| Complexity | Low: no code change; every path takes its existing no-key branch |
| Cost       | No Gemini or ElevenLabs spend                                    |
| Risk       | Low and reversible by setting the keys again                     |
| Effort     | Minutes (a Render settings change needs the owner)               |

**Pros:** immediate, reversible, no repackaging. **Cons:** code and docs still describe the
providers; the job watch still records a daily "off" error per firm; Resume dictation and web
research become unavailable.

### Option C: Remove ElevenLabs code

| Dimension  | Assessment                                                                                                               |
| ---------- | ------------------------------------------------------------------------------------------------------------------------ |
| Complexity | Low to medium: about 150-250 lines across about 15 first-party files                                                     |
| Cost       | None                                                                                                                     |
| Risk       | Low: the browser voice is already the coded fallback (and likely the live state)                                         |
| Effort     | Small; `/api/voice/status` is a client contract, so remove it with the client probe or keep it returning `{voice:false}` |

**Pros:** one less provider; simpler voice path. **Cons:** loses the more natural drill voice for
any deployment that would configure it.

### Option D: Remove Gemini code

| Dimension  | Assessment                                                                                                                   |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Complexity | High: about 500 lines of runtime Python plus tests, all via patches and a repackage that needs the pinned upstream checkouts |
| Cost       | None once done                                                                                                               |
| Risk       | Medium: touches the hash-pinned runtime and the patched Resume frontend                                                      |
| Effort     | Large; G4 in the Coach bundle is blocked on a new upstream release                                                           |

**Pros:** matches the policy fully. **Cons:** loses Resume dictation (unless replaced by browser
speech recognition or GPT-Live, which the same composer already has), Resume web research and
grounded job discovery.

## Trade-off Analysis

ElevenLabs removal is cheap and nearly free of user-visible loss, because the browser voice is
already the fallback and probably what production uses today. Gemini removal is expensive for
structural reasons (pinned, patched runtime and a frozen Coach bundle), not because of its size,
and it removes three Resume features that have no replacement yet. Option B gets the policy and
spend outcome of C and D at once, reversibly, and leaves the code removals to be scheduled on
their own merits.

## Consequences

- Choosing B makes C and D independent, low-urgency cleanups; it makes Resume dictation, Resume web
  research and grounded job discovery unavailable until a replacement exists.
- Choosing C or D requires updating `CLAUDE.md`, `README.md`, `PRODUCT.md`, `docs/CURRENT_STATE.md`,
  `.env.example` and `render.yaml` in the same change.
- To revisit: replacing Gemini dictation with browser speech recognition or GPT-Live, and whether
  the daily job watch should stop when its search provider is off.

## Action Items (after a decision)

1. [ ] Check which of these keys are actually set on the live Render service (not checked from code).
2. [ ] Apply the chosen option on a branch; every push to `career-workspace-release` deploys.
3. [ ] Partly done: `PRODUCT.md` is updated; the other docs listed above were not re-checked.
