# Local mobile verification — 2026-10-07

Scope: the combined WSP Career Prep workspace at localhost:18898. Changes remain
uncommitted on career-workspace-release. No push, Render deployment, plan change,
credential change, storage migration or runtime-memory modification was performed.
The existing public-link/security commit 992326dc0aa8dcaf31bcab2f7342cb034a761f8a
and concurrent slider-contrast commit 91fa3400ffcbbd9c608495397e20a0d5ea6b8b31
were preserved. The latter is now HEAD; it was not created by this mobile pass.

## Implemented

- Full-width phone workspace with a compact top bar. Navigation covers the entire
  app, with centered links, a centered bounded content column and a 320 ms reveal /
  180 ms close. Reduced motion removes the spatial transition. Background interaction
  and scrolling are disabled while open; Escape, keyboard focus and rapid toggles work.
  Primary destinations now use 18 px semibold text and 56 px rows; history search is
  visually secondary, following the latest hierarchy request.
- Resume header title wraps; Back is part of the header instead of covering it.
  Section labels and actions occupy separate rows, with readable theme-aware inputs.
  Edit and file actions do not overlap with enlarged text. Bottom navigation remains
  reachable. Native document proportions and deliberate zoom/panning are unchanged.
- Shared phone topic picker, stacked role controls, readable question rows,
  in-menu filter submenus and stacked Report Card metrics/topic actions.
- Consistent 44 px phone composer controls. Short-screen mock setup cards retain a
  usable scroll area. The stage scrolls when necessary, preserving at least 112 px
  of readable conversation rather than compressing it into clipped text. Composer
  and all setup choices remain reachable by touch and keyboard.
- Both Coach and Resume embedded surfaces can use the actual available width;
  no fixed minimum width forces accidental horizontal scrolling.
- Unsent Study, practice and running-mock text is kept in tab-local session storage,
  keyed by conversation/question identity. If storage is blocked, an in-memory
  fallback preserves navigation within the current page. Sending clears that draft.
  Mock setup stays mounted but inactive while visiting another section, retaining
  both its choices and unsent text without reactivating voice or global shortcuts.
- Resume Design dropdown icons no longer tile after the mobile field background reset.

The responsive decisions follow [WCAG reflow guidance](https://www.w3.org/WAI/WCAG21/Understanding/reflow)
and [target-size guidance](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html).
This is focused product verification, not a certification of complete WCAG conformance.

## Earlier mobile-pass verification (before AI Coach unification)

| Check | Result |
| --- | --- |
| Layouts | 154 route/theme/viewport combinations, no root horizontal overflow |
| Sizes | 320×844, 390×844, 430×932, 844×390 landscape, 390×420 short-screen, 768×1024 tablet, 1440×900 desktop |
| Destinations | Question Bank, practice, Paper LBO, Coach, mock setup, study list/session, Report Card, Resume Builder, Networking, Books empty state |
| Menu | Full-screen coverage, stationary page, centered column, interruption, Escape/focus/scroll restoration, reduced motion at320/390/430/768 |
| Resume | Field edit/save/reload; real standard PDF/DOCX downloads and DOCX import; native full-document editor and PDF/DOCX export with every paragraph retained |
| Persistence | Native document and immediate edits retained across navigation; unsaved contact draft blocks navigation; unsent Study/drill/running-mock drafts retained across navigation/reload with identity isolation and send/reset clearing; mock setup retained across navigation |
| Phone workflows | Topic changes, quick answer, star/reload; mock setup/send/end; study send/reload; Paper LBO answer/solution/back; contact save/reload; scrollable short-screen form |
| Composers | Both themes; multiline, blank-send gating, one focus ring; main app320/390/430/1200; Coach/Resume390/1200 |
| Voice | Default off, explicit start, mute/unmute, end, restart, pending-permission and navigation cleanup; fake audio and simulated providers only |
| Enlarged text | Resume labels/actions at200% root text; 320 CSS-pixel reflow across routes; no action overlap |
| Unit tests | Final run: 23 files passed, 101 tests passed, 2 existing skipped (`npm test -- --run --maxWorkers=2`); no timeout increases |
| Build | TypeScript, Vite, standalone HTML and Resume packaging passed; existing chunk-size/dynamic-import warnings remain |

Screenshots: `output/mobile/`, including `navigation-centered-390-no-preference.png`,
`flow-resume-editor-dark.png`, `flow-resume-editor-light.png`,
`flow-resume-text-200-dark.png`, `flow-mock-keyboard-dark.png`,
`flow-networking-saved-light.png` and `flow-filters-dark.png`.

## Independent adversarial review

Three independent gpt-6.1-sol/high reviewers covered mobile visuals, desktop/tablet
continuity, and functional regressions using isolated browser contexts. Their reports
and screenshots are in `output/adversarial-mobile/`, `output/adversarial-desktop/`
and `output/adversarial-functional/`.
All confirmed major findings are closed after focused confirmation; no known blocking
issue remains in the exercised workflows. The final rebuilt HTML is 4,630,440 bytes,
SHA-256 `5cc0111f49f19c6933052808255ec54ffd42d30e6e295f2963461ad96e8fbd5a`.

Confirmed findings fixed and rechecked:

- P1: short-screen mock choices collapsed to an unreadable strip. Choices now retain
  a usable viewport, and the short-screen transcript also retains a readable region.
- P1: unsent Study, practice and mock setup drafts disappeared on Report Card round
  trips. Drafts and setup now survive those transitions; inactive voice stays off.
- P2: mobile Resume Design icons tiled across Paper/Font dropdowns. Each control now
  shows one correctly positioned icon, with keyboard selection working in both themes.

Before evidence: `output/goal-review/before/navigation-390-light.png`,
`output/goal-review/before/resume-editor-390-dark.png`, and the confirmed short-screen
mock failure in `output/adversarial-mobile/confirmed-mock-short-dark.png`.
After evidence: `output/mobile/navigation-centered-390-no-preference.png`,
`output/mobile/flow-resume-editor-dark.png`, `output/mobile/flow-resume-design-dark.png`,
and `output/mobile/flow-mock-setup-keyboard-light.png`.

## Boundaries

- Browser emulation, not physical iOS/Android hardware. Short viewport testing
  simulates space lost to a keyboard; it does not verify actual OS keyboard animation,
  Safari browser-chrome behavior or physical microphone quality.
- Live AI/voice providers were not exercised. Message/error workflows used explicit
  offline responses; voice lifecycle checks used synthetic audio/provider responses.
  No production secrets were copied and no hosted AI requests were made.
- User browser storage was not cleared. Automated checks use disposable browser
  contexts and synthetic records. Gmail was not connected or accessed.
- Render's 512 MB configuration and rendering optimizations were left untouched;
  this local UI pass makes no new claim about live memory usage.
- Existing document editing uses an intentionally scrollable full-proportion page.
  Zoom/pan remains available instead of reflowing or truncating resume content.
- Mock setup retention covers same-page navigation, not a full browser reload before
  an interview starts. Storage-blocked draft fallback covers the current page only.
  Study/drill/running-mock reload retention was verified with available session storage.

## AI Coach modes and composer follow-up

Still local-only, on the same branch and HEAD. The runtime, security configuration,
server secrets and Render's 512 MB setup are unchanged.

- One AI Coach sidebar destination now contains Study, Ask Coach and Mock Interview.
  Equal-width, centered mode buttons share a persistent header; each mode retains its
  own existing URLs and unfinished work. Study's illustrated catalog remains intact.
- The layout skill identified unequal navigation, inconsistent content origins and
  a stretched mock transcript. Three new built-in imagegen concepts were compared;
  the screenshot-based iteration was selected to preserve the existing WSP identity.
  Only the mode control and spacing changed. Mock's entry is compact, and setup
  questions, choices and the composer are grouped without a large blank gap.
- The shared React composer is used by Study, setup, running mocks and question drills:
  plus actions, dictation, opt-in voice and circular Send. Coach and Resume adapters
  use the same 22 px radius, 16 px text and 44 px controls; Resume retains its permissions
  and document actions. The new inline Coach SVG matches the supplied bubble/sparkle
  reference; the former large raster is no longer embedded in the standalone HTML.
- Study and setup voice deliberately populate an editable draft and require Send.
  Voice stop/mute guards prevent late playback from reopening the microphone.
  The packaged Ask Coach keeps its native voice session; a guarded source adaptation
  keeps End visible beside Send while typing. No generated bundle was hand-edited.

Design references: [Apple's closely related subview guidance](https://developer.apple.com/design/human-interface-guidelines/segmented-controls),
[W3C keyboard/selection guidance](https://www.w3.org/WAI/ARIA/apg/patterns/tabs/) and
[NN/g's research on supporting prompt framing](https://www.nngroup.com/articles/ai-prompt-structure/).
Mode controls retain native button navigation and existing routes, not incomplete ARIA tabs.

Verification:

- Clean integrated unit run: 25 files, 107 passed, 2 existing skipped. No timeout increases.
- TypeScript, Vite, standalone HTML and guarded Coach packaging passed. Existing build
  warnings about chunk size, dynamic imports and upstream asset/CSS handling remain.
- `scripts/check-mobile-workflows.mjs`: both themes, mock setup/send/end, Study save/reload,
  question stars, Report Card, Paper LBO, contact save/reload, Resume editing, enlarged
  text and full-screen navigation passed with isolated storage and offline providers.
- `scripts/check-composers.mjs`: equal mode widths, 44 px targets, multiline/send,
  no horizontal overflow, and mock draft round-trip at 320/390/430/1440 passed in both themes.
- `scripts/check-draft-retention.mjs`: Study, drill and setup navigation retention plus
  Study/drill reload and send clearing passed.
- Independent layout review covered 320×700, 390×844, 430×932, 768×1024, 896×414,
  1440×900 and 720×450 reflow-equivalent viewports in both themes. Confirmed phone
  role-picker overlap and four-pixel recommendation overflow were fixed and rechecked.
- Final desktop setup transcript is fully visible (167 px content and client height).
  The mobile mock stage intentionally scrolls: native keyboard focus and touch scrolling
  reveal Send at 390×420, and tapping it submits successfully. Long topic lists remain usable.
- Source layout detector returned no findings. This does not imply full accessibility certification.

Latest standalone HTML: 3,430,120 bytes; SHA-256
`cf30c88fe082ba060ae4a7bd769b992c8cf7eb4d2f981012e5690370029202bd`.
Fresh visual evidence: `output/ai-layout-final/confirmed-light-1440-setup.png`,
`confirmed-light-1440-home.png`, `confirmed-light-320-setup.png`,
`confirmed-dark-390-setup.png`; composer captures are in `output/composers/`.

The earlier boundaries still apply: emulation is not physical-device verification;
AI/audio providers are simulated or offline, not live end-to-end AI quality tests.
Native document exports were verified in the earlier mobile pass and their renderer
was not changed by this follow-up. Unstarted mock setup still survives navigation,
not a full reload. No push or deployment was performed.

### Coach loading and animated mode slider — 2026-10-07

The supplied recording showed a premature host-ready signal followed by the child
history/sidebar layout. Coach now initializes directly and reveals the usable composer
and initial history layout together behind a stable skeleton. A failed load still exposes
the existing timeout/reconnect recovery; errors and loading are not suppressed.

The visited Coach iframe stays mounted, hidden and inert while another mode is active.
Validated parent messages invoke native voice End, dictation Stop and generation Stop;
returning never restarts voice. No server/runtime or 512 MB configuration changed.

Local isolated Chromium measurements (not production latency guarantees):

| Measurement | Before | After |
| --- | --- | --- |
| Warm Coach return, 1440×900, three cycles | Approximately 605 ms | 49 / 46 / 46 ms |
| Warm Coach return, 390×900, three cycles | Approximately 602 ms | 51 / 49 / 50 ms |
| Phone menu fully expanded | Approximately 377 ms | Approximately 215 ms |

Cold loading remains approximately 0.9–1.1 seconds locally and the packaged Coach
document remains approximately 12.4 MB. Warm retention avoids reparsing that document;
it retains one client-side view, not another Render process.

`scripts/check-coach-loading.mjs` passed delayed/failed readiness, skeleton/inert state,
same iframe/contentWindow and synthetic draft across three returns, exactly one Coach
document request, mode-pill alignment, interrupted transitions and reduced motion.
`coach/check-browser.mjs` passed simulated microphone/socket cleanup and typed voice
draft recovery. The focused workspace/navigation/retention unit run passed 10 tests.
The final source build and generated artifacts passed; no bundles were edited by hand.

Figma iteration compared editable soft and outlined sliders with three equal modes,
plus a dark phone variant. The soft slider was selected to retain the existing identity.
Its 180 ms native prototype transition was clicked through Study → Ask Coach → Mock;
the application counterpart uses CSS and removes motion under reduced-motion preference.
See `docs/figma-coverage.md` for links and the bounded component coverage.

Fresh screenshots: `output/playwright/coach-warm-return-1440.png`,
`output/playwright/coach-warm-return-390.png`; Figma comparison exports are in
`output/coach-loading/`. All prior device/provider and local-only boundaries still apply.

### Study / Ask Coach conversation consistency

Study now matches Coach's centered reading/composer column, 16 px regular text,
26.88 px assistant leading, neutral student bubbles and canvas tone. Both preserve
their own response actions and workflows; no new Study response-generation or
sharing semantics were introduced. Plain-text Study messages now preserve line breaks
and wrap long tokens without changing saved text. Mobile breadcrumbs wrap and keep
the current lesson visible, with a protected 44 px Back target.

- `scripts/check-conversation-layout.mjs`: 10 viewport/theme cases passed at
  1440×900, 390×900, 320×900, 430×900 and 720×450 in both themes. Matching composer
  widths were 724, 366, 296, 406 and 606.41 px respectively. Multiline keyboard input,
  Send, save/reload, long-token wrapping, contrast ≥4.5, audio-control presence,
  breadcrumb containment and no horizontal overflow passed with mocked/offline providers.
- Focused SessionView and AIComposer unit run: 7 passed, including exact multiline
  save/reopen and harmless literal markup. TypeScript and both host builds passed;
  Coach was rebuilt through its existing packaging script. Type detector: zero findings.
- Parent visually inspected populated Study and Ask Coach at 1280×720. Populated
  Coach computed text was 16 px / 26.88 px, weight 400. Automated Ask coverage used
  an empty conversation with an unsent draft; physical audio/provider output was not retested.
- Final screenshots: `output/playwright/conversation-study-final-1440.png` and
  `conversation-{study,ask-empty}-{1440x900,390x900}-{light,dark}.png`.

No sidebar restructuring, backend changes, push or deployment in this follow-up.
The earlier imagegen sidebar proposal remains a proposal, not implemented functionality.

### Checkbox and Send control polish

The duplicate-resume checkbox now uses the primary-action foreground for its tick:
contrast is 6.52:1 in light and 10.61:1 in dark. Enabled Send circles in the shared
Study/Mock composer and Resume Coach match the existing filled Ask Coach action.
Native checkbox behavior, forced-colors fallback, disabled state and active Stop
remain intact; no runtime or persistence logic changed.

`node scripts/check-control-polish.mjs` passed four viewport/theme cases at
1440×900 and 390×900. Checks cover keyboard/label toggling, focus, Cancel without
creating a resume or changing the saved preference, blank/typed/cleared drafts,
44 px Send targets, contrast and Resume Stop using an intercepted provider request.
Both host builds and `git diff --check` passed. Parent visually inspected the
light/dark mobile checkbox and laptop/mobile filled Send screenshots in
`output/playwright/controls-*.png`. Physical audio and live provider calls were
not exercised. All changes remain local; nothing pushed or deployed.

### Labeled mobile navigation control

Replaced the boxed icon-only mobile/tablet toggle with a quiet Menu/Close label,
20 px icon and stable 84×44 px target. The logo remains centered above 360 px and
aligns right below that width to prevent overlap. Existing full-screen navigation,
focus/scroll restoration and desktop sidebar behavior are unchanged.

Sidebar unit tests: 2 passed. The updated `scripts/check-mobile-navigation.mjs`
failed on the old unlabeled control, then passed 20 width/theme/motion cases
(320/390/430/768/896), two ready Coach captures at 896×849, and two desktop cases.
Parent inspected light/dark Coach and 320 px screenshots. Both builds passed;
the final hover refinement was separately checked in both themes for transparent
default, visible hover/focus, Enter/Escape and focus restoration. Browser emulation
only; no push, deployment, user-storage modification or provider interaction.

### Mock entry actions and shared role alignment

Two preview-only built-in imagegen iterations compared paired Start/Browse actions
under the introduction with a section-level Browse action. The paired direction
was implemented in source: Start is below its copy, Browse is a 44 px outlined
action beside it, and both stack full-width on phones. Existing catalog/search,
recommendations, Continue and Start-new behavior remains. Shared RolePicker now
centers selected text under `appearance: base-select` with a 44 px field, fixing
the top-aligned text rather than shifting the entire header. Header height and
iframe/composer viewport contracts were preserved.

Three bounded subagents reviewed layout, selector root cause and regression checks.
MockInterviews/ModeRetention: 15 tests passed; both host builds passed. The focused
browser check `scripts/check-mock-layout.mjs` passed 12 viewport/theme cases at
1440×900, 896×849, 320/390/430×900 and 720×450. Checks cover action grouping and
visibility, catalog search/empty/selection, keyboard role selection and persistence,
Start/Continue/new setup, unsent interview draft reopening/reload, shared RolePicker
on Question Bank/Report Card, stable mode headers and composer fit. A separate
320 px longest-role check passed; native select fallback was also exercised.
The layout detector returned no findings and `git diff --check` passed.

Parent inspected actual light desktop/tablet and dark phone screenshots under
`output/playwright/mock-home-*`; independent visual review also covered both themes.
Verification used isolated synthetic browser storage, blocked provider/mutation
requests and browser emulation, not physical devices or live AI. Existing runtime,
data, features and deployment are untouched; all work remains local.

### Coach connection and dark response menus — October 7

The local DCF request reproduced HTTP422: the gateway was using the original
Books-enabled4194 backend while the combined client sends Books-free grounding.
The launcher now uses the same packaged backend contract as Render on local4195,
preserving4194 and the saved18898 browser origin. Existing environment/Keychain
credentials stay server-side; no credential files, browser data or validation
rules were changed. Only the verified local gateway was restarted.

A real DCF prompt returned HTTP200 and a complete2,512-character answer locally;
an unsent follow-up survived reload. The same prompt returned a complete answer
on https://resume-builder-mbce.onrender.com/coach at deployed commit
`91fa3400ffcbbd9c608495397e20a0d5ea6b8b31`. Render's512MB service was left unchanged:
no restart/failure events or error logs during the check, with one-minute sampled
memory about186–202MiB (text workflow only, not document-render peak verification).

Launcher tests9 passed; gateway tests16 plus the new local-health privacy check
passed. The strengthened small-instance test covers real DCF compact grounding,
canonical attached questions, complete terminal streams, forged-context/origin
rejection before provider access, and the existing64MB Node startup.

The local response-menu adapter now replaces hard-coded navy/blue colors with
existing neutral theme tokens; history Delete keeps its danger color with improved
contrast. `node coach/check-menu-theme.mjs` passed1440/390px in both themes,
including response/history/attachment/nested menus, contrast≥4.5, hover and keyboard
Escape/focus restoration. Parent visually inspected dark desktop and light phone.
Evidence: `output/playwright/coach-local-dcf-fixed.png`, hosted/local before-check
captures, and `output/coach-menu/response-*.png`. Voice was not retested. Menu styling
and launcher changes remain local; nothing was committed, pushed or deployed.

### Dark text readability — October 7

Applied the Colorize guidance to existing semantic text tokens, keeping the dark
canvas, cards and mint action palette. Body text is brighter off-white; secondary
copy, metadata, inactive tabs and placeholders use brighter sage neutrals. The
shell, Coach/Paper LBO adapter and Resume/Networking adapter are aligned. Light
mode and printed document colors are unchanged.

`node scripts/check-dark-text.mjs` passed 40 rendered cases (10 routes at 1440x900
and 390x844 in both themes), with 338 text/placeholder samples: minimum contrast
9.12:1 in dark and 4.61:1 in light. Checks include preserved surface/light tokens,
topic-count visibility, a synthetic Coach response, no horizontal overflow and no
page errors. Evidence is in `output/dark-text/results.json` and adjacent screenshots.
Parent visually inspected laptop/phone captures, plus real Resume editor fields
and the Networking contact dialog at both widths. Document paper remained white
with unchanged ink. Browser contexts were disposable; no provider calls or user
storage were used. Both application builds passed; no push or deployment occurred.
