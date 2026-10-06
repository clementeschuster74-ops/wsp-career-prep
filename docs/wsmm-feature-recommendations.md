# WSMM ideas worth folding into WSP

Read-only product review, 2026-10-06. These are ranked proposals, not implemented features. The current WSP question engine, IDs, scoring and green visual identity remain authoritative; every proposal fits an existing destination.

## Evidence and limits

Inspected the actual user-supplied `/Users/xebecd.joyboyshanks/Downloads/WSMM - All Sections.html` by parsing `script#pages` JSON and its DOM without running scripts or loading remote resources. It is 11,503,073 bytes; SHA256 `a8f6fcc7a2ac1fbab244a7f547d1fd4c5b35e7adeae87b2e2207668edef47db9`. Seven captured routes are `/portal`, `/`, `/behavioral-engine`, `/technical-engine`, `/resources`, `/jobs`, and `/settings`.

Viewed all seven existing sanitized 1440×900 captures under `output/wsmm-reference/`. Their private text and figures are synthetic, so exact control/field claims below were checked against the original DOM. Profile values, contact details, messages and drafts were neither quoted nor uploaded. The snapshot proves that a control or captured state exists; it does not prove working search, sending, AI quality, scheduling, synchronization or any particular spaced-repetition algorithm.

Applied Impeccable Critique and Distill guidance to hierarchy, context switching and progressive disclosure. This was a bounded child product comparison, not a complete scored UI audit: recursive delegation and app changes were outside the assignment. No live overlay, server, application test or microphone session was needed. Questions skipped: recommendations were the assigned deliverable; implementation selection belongs to the parent/user.

## Ranked shortlist

| Rank | Addition | Existing WSP home | Why it earns its place | Initial scope |
|---|---|---|---|---|
| 1 | A reusable interview brief | Interview Coach; optionally linked from Resume Builder / Networking | Makes “your story” and “why this firm” practice about the candidate's actual application | Medium |
| 2 | A focused outreach draft/review flow | Networking → Contacts / Follow-ups | Turns stored relationships and reminders into a prepared next action | Medium |
| 3 | A staged next step through recruiting prep | Study Sessions → For you | Helps a first-time candidate choose among tools without adding a dashboard | Small first slice |
| 4 | A review-due queue | Question Bank; Report Card links into it | Brings old weak answers back into practice rather than relying on the user to find them | Small first slice |
| 5 | Relevant materials alongside practice | Study Sessions / Question detail; Books remains the library | Connects learning, a worksheet and rehearsal in the same topic | Small metadata slice |
| 6 | A deliberate audio check before spoken practice | Interview Coach, inside spoken-mode setup | Finds device/support problems before the first answer while keeping typing available | Small UI slice; existing audio owner |

### 1. Reusable interview brief, with honest firm context

**Observed WSMM:** `/behavioral-engine` has the `Firm simulators` mode, an `All firms` selector, and the `Why firm / motivation` category. `/settings` exposes `#profile-target_firms`, `#profile-target_groups`, `#profile-target_geos`, `#profile-story` (label “Hooks you can use”), and `#profile-writing_sample`. This is evidence for explicit candidate/target context and a firm-oriented entry point, not proof of firm-specific scoring or authentic question provenance.

**Current WSP gap:** [MockSetup](../src/data/mock.ts#L24) stores mix, topics, source, difficulty and length; the [saved mock](../src/data/progress.ts#L54) has no resume/firm brief. [Interviewer requests](../src/lib/interviewAI.ts#L27) pass role, question, conversation and answer. The [Coach bridge](../src/components/coach/CoachWorkspace.tsx#L19) shares view/role/theme. Resume content and CRM firm notes already exist, but they are not a shared primary-mock brief.

**Smallest useful proposal:** An optional “Interview brief” reveal during mock setup: target firm/group, the candidate's short pitch, and a small set of approved experience facts. Let the user choose a resume or saved firm to fill a reviewable draft; never silently ingest the whole library. Save a brief snapshot with that interview so later edits do not change an existing assessment. Show one compact “Using your brief” line during the session. Keep original question selection/key-point grading; use approved context for motivation questions and follow-ups only when the connected interviewer supports it.

**Benefit / caveat:** Less repeated typing and more realistic behavioral rehearsal. Label it preparation *for* a firm; do not label WSP questions “asked by” that firm without sourced evidence. Sharing candidate material with an AI provider must be explicit. The captured WSMM form does not establish that its engines use every field.

### 2. Focused outreach draft/review flow

**Observed WSMM:** Networking `/` has `#today-card`, `#today-body`, `#today-actions`, a `Copy` button with `data-copy="today-body"`, a `Skip` action, a `Ready to send` group, and view controls `data-view="queue"` / `data-view="schedule"`. The selected contact and draft are co-located; their private values were not reproduced.

**Current WSP gap:** [CRM views](../resume-builder/app/crm.mjs#L83) already cover Contacts, Firms and Follow-ups, with due filtering and conversation history. [Contact details](../resume-builder/app/crm.mjs#L212) offer a plain email link, notes, follow-ups, history, linked resume and saved job. [CRM schema](../resume-builder/app/crm-state.mjs#L7) contains no subject/body draft or outreach-review state. This is a drafting gap, not a missing CRM or reminder feature.

**Smallest useful proposal:** Add one “Prepare outreach” action to a contact or due follow-up. A focused view shows the contact, last interaction, relevant linked application, and an editable subject/body. Begin with user-approved facts and a simple template; an AI rewrite is optional. Offer Copy and an explicit “Log sent activity” after the user sends through their own mail client. Preserve a draft through navigation with a compatible validated storage extension; reuse existing activity/follow-up owners and conflict handling.

**Benefit / caveat:** Users can act on a reminder without reconstructing the context. Copying/opening a draft must never count as sent or complete the follow-up. Automatic sending, provider contact discovery, bulk sequencing and mailbox write access are separate scope; the HTML snapshot proves none of them works.

### 3. A staged next step through recruiting prep

**Observed WSMM:** `/resources` contains `#resource-path-title` (“Where to start”), five `.path-stage[data-stage]` rows—industry, story, technicals, networking, interviews—`Mark done` controls, contextual resource/practice links, and `data-stage="networking"` captured with `.is-focus`. `/portal` presents `section.today-plan` under “Today's plan”, with a compact sequence and action rows.

**Current WSP gap:** [For you](../src/components/home/ForYouSessions.tsx#L23) selects six lessons from weak concepts, unfinished sessions and role coverage using [forYouSessions](../src/data/forYou.ts). Report Card already supplies topic-level practice actions. These are good academic recommendations; neither is a candidate-controlled recruiting-stage path spanning resume, networking and interview practice.

**Smallest useful proposal:** Put a short “Next step” strip above the existing For you lessons: one recommended action and “View prep path”. That reveal links the five stages to existing destinations, with manual complete/skip controls for nonacademic work. First slice can be navigation plus explicit stage choice; do not infer “resume ready” from a saved file or “networking complete” from contact count. A saved stage checklist can follow if needed, without a duplicate planner/task database.

**Benefit / caveat:** First-time candidates know what to do next while experienced users keep direct navigation. Keep it optional and reversible, not a mandatory gate or a second seven-item navigation rail. WSMM's captured focus state does not establish how its recommendation was calculated.

### 4. Review-due queue using the original question bank

**Observed WSMM:** `/technical-engine` renders `Due now`, `Flashcards`, and `Rapid fire` beside `Topics` and `Mock interview`. Only the Topics state is captured here; a specific interval algorithm, flashcard grading model or rapid-fire timer cannot be inferred from those buttons.

**Current WSP gap:** [Drill records](../src/data/progress.ts#L24) already retain timestamps and recent scored attempts; mock sources include needs-work/starred/not-tried. There is no stored next-review value or age-based review queue in the inspected main-app data. Existing score filters identify weakness but do not distinguish a recent attempt from an old one.

**Smallest useful proposal:** A “Review” secondary action inside Question Bank produces a bounded set of previously practiced questions, prioritizing low scores and older attempts. Reuse the current drill and answer content, save results normally, and show why an item returned. Start with a documented deterministic age/score rule derived from existing records; label it a recommended review, not a validated spaced-repetition model. No flashcard library copy and no new sidebar item.

**Benefit / caveat:** Practice becomes repeatable and focused. Viewing an answer must not count as mastery. A separate timed rapid-fire mode is lower priority until there is evidence users need it; the existing quick mock already covers a shorter interview.

### 5. Contextual reading / worksheet links beside practice

**Observed WSMM:** `/resources` co-locates `Technical Cheat Sheet`, `DCF Practice Materials`, `LBO Practice Materials`, and `Practice in the Technical Engine` in the technical stage. The interview stage pairs a `HireVue Question Library` and deal/stock pitch blueprint with behavioral practice. Those public labels are observed; their linked contents and rights were not imported.

**Current WSP gap:** [Session plan](../src/components/session/SessionView.tsx#L406) lists steps and related lessons. [CoachWorkspace](../src/components/coach/CoachWorkspace.tsx#L9) opens Books or Paper LBO as module views, and its current navigation message has no book/chapter/worksheet target. The inspected session plan has no resource references or contextual Books handoff.

**Smallest useful proposal:** Add a small, initially collapsed “Materials for this topic” section to a relevant study session or question. Map curated WSP-owned material to a book/chapter, Paper LBO or an approved worksheet; keep Books as the full library. Implement exact chapter handoff only through the original reader's supported navigation contract, and retain the practice return route. Start with a handful of verified mappings rather than a new resource marketplace.

**Benefit / caveat:** Students can learn the missing concept and immediately practice it. Borrow the grouping, not WSMM files, templates, bulk questions, year-specific recruiting claims or branding. An existing curriculum lesson link is not a new material and should not be duplicated.

### 6. Audio check before spoken practice

**Observed WSMM:** `/behavioral-engine` renders a labeled `Device check` button alongside its modes. Its open menu and device checks are not captured, so microphone selection, calibration, camera support or recording behavior are unverified.

**Current WSP gap:** [speechSupported](../src/lib/speech.ts#L19) checks browser recognition availability; [speech errors](../src/lib/speech.ts#L26) surface permission/network issues when the recognizer starts. The [Coach readiness boundary](../src/components/coach/CoachWorkspace.tsx#L29) checks that its iframe is ready. Neither is a user-visible device/provider check before a spoken mock. Existing recovery and typing fallback should be preserved.

**Smallest useful proposal:** An optional “Check audio” action revealed only after spoken practice is chosen. Distinguish browser support, microphone permission, speaker playback and provider availability; unknown is not a pass. Reuse the active audio owner for a user-started short check, release it before the interview, and provide Continue with typing. Never auto-record, open a second microphone session, or claim device readiness fixes provider quota.

**Benefit / caveat:** Fewer failed first answers and clearer recovery. The provider's live-voice quota/billing boundary still requires a real provider resolution; the proposed UI cannot remove it.

## What I would not copy

1. **The weekly leaderboard / streak/status cluster.** `#leaderboard` and `#leaderboard-optin` are present on `/portal`; Behaviorals also displays status badges. WSP's Report Card already measures preparation from actual attempts. Social rank adds consent, identity and backend scope and can reward activity over competence. Keep actionable personal progress.
2. **Separate engine navigation bars, changing page palettes, and every mode exposed at once.** The Technicals strip has six major actions; Behaviorals adds a second strip and a large category/firm/view band. Keep WSP's compact green sidebar and reveal context-specific modes inside the current destination. Do not add Behaviorals, Technicals, Flashcards, Resources or Jobs as more sidebar entries.
3. **The jobs feed, data-enrichment integrations and WSMM resource corpus.** `/jobs` shows searchable/filterable listings; `/settings` has credential fields for contact finders/notetakers and reminder controls. A captured UI proves neither fresh jobs nor an operational integration. WSP already has saved jobs for resume tailoring and CRM recruiting links. Extend those only for a concrete need; do not duplicate a feed, solicit new provider credentials, or copy proprietary materials to make the platform look larger.

## Recommended order

Start with the interview brief because the original mock engine is the core product. Then add focused outreach drafting and the single next-step strip. Review-due and contextual materials are the next small improvements; audio preflight belongs with the next voice reliability pass. Implement one complete flow at a time, including draft recovery and keyboard/reduced-motion behavior, rather than shipping six decorative entry points.

Only this report was written. Original WSMM, source code, runtime services, assets, Figma and generated website artifacts were unchanged by this review.
