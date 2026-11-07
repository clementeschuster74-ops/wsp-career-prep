# Resume Builder color refinement

Changed only `resume-builder/embedded.css`. Existing UI geometry, data, job handlers, original checkout, copied application files and asset manifest are unchanged. The approved green identity now separates canvas, ordinary surface, raised dialog, inset controls and selected state. Mint is reserved for primary actions, selection and positive status.

| Role | Dark | Light |
|---|---|---|
| Canvas | `#101614` | `#fafbfa` |
| Ordinary surface | `#1b2420` | `#ffffff` |
| Raised dialog | `#222b28` | `#ffffff` |
| Inset fields | `#151d1a` | `#f0f4f1` |
| Control boundary | `#687e70` | `#718878` |
| Primary text | `#f0f4f1` | `#26332b` |
| Strong text | `#f0f4f1` | `#17271d` |
| Secondary text | `#b3bfb7` | `#52675a` |
| Selection surface | `#243e31` | `#dceee3` |
| Action / selection accent | `#98dcb3` | `#236747` |
| Primary action text | `#122019` | `#fafbfa` |
| Warning | `#efc684` | `#825719` |
| Error | `#ffabb0` | `#a02e37` |
| Backdrop | `rgb(3 9 6 / 44%)` | `rgb(16 28 21 / 30%)` |

Inputs, the job-source selection, secondary buttons and Networking form controls use these semantic roles. The job picker keeps its selected label and filled state, existing status/error messages and recovery controls. The selected-tab bottom line was removed at the user’s request. Paper-specific variables remain independent.

## Verification

One cohesive color patch; confirmation at1440×900 and1366×768 in both themes. Isolated headless Chromium contexts used synthetic catalog fixtures after an initial real catalog observation. No user browser profile, personal resume, live AI, microphone or private provider state was used. Modal captures wait for the existing entrance animation to finish.

Computed contrast from the rendered modal (dark/light): heading13.10/15.62, secondary text7.65/6.09, field text15.47/11.89, placeholder8.06/5.49, selected tab7.31/5.60, primary action10.61/6.52. Field boundaries against dialog3.33/3.82 and against field3.93/3.44. All measured text pairs exceed4.5:1 and measured control boundaries exceed3:1. Full computed colors and ratios: `output/resume-color/contrast-check.json`.

Structured paper stays `#ffffff` with `#303030` text and `#0a2540` document navy; native SuperDoc stays white with black text. Both were inspected in dark/light confirmation. Library, editor and empty Networking states were also inspected. No page errors were recorded.

Evidence: `output/resume-color/find-jobs-{dark,light}-{1440,1366}-synthetic.png`, library equivalents, `editor-dark-1440.png`, `editor-light-1366.png`, and Networking equivalents. `find-jobs-error-dark-1366-synthetic.png` uses a simulated503 response to exercise the existing recovery text while retaining previously loaded entries. These examples are QA fixtures, not live job recommendations.

## Existing service behavior and limitations

The initial live Find jobs observation populated openings within the2.5second observation window; a stuck-loading problem was not reproduced. Existing source uses a45second catalog timeout and preserves the Refresh/saved-job recovery message. No loading, retry or provider logic was changed.

During confirmation the original18895 service disappeared and bootstrap returned503. Its existing startup recovery rendered correctly. The missing backend was restored through the existing launcher helper without replacing another process or editing its checkout. The restored service reports Gemini `configured:false`; the terminated process's private environment was not recovered or copied. This color task does not claim live voice availability.

Parent follow-up fixes the observed split Duplicate label by changing the shared grid minimum to320px, with a100% fallback for narrower containers. At1456px the current library has three362.664px columns with no overflow and intact Tailor for job/Duplicate labels. No action behavior changed. Native picker styling still uses the installed browser's existing support/fallback. Mobile and live provider behavior were not retested.

## Short laptop footer correction

The populated1280×720 case reproduced clipping: dialog bottom700px, footer actions bottom715px, form scrollHeight718px versus clientHeight678px. Eight long synthetic jobs exposed the issue that the earlier two-row color fixture did not.

For iframe widths≥901px and heights601–800px, the jobs form now keeps overflow hidden, its jobs section can shrink with `min-height:0; flex:1 1 auto`, and the job list is the only scrolling region. Header, filters and footer remain fixed. Existing≤600px fallback and1440×900 geometry are unchanged. No field/action sizes, palette or job logic changed. The selected job-source tab now has `box-shadow:none`; no replacement underline/border was added.

`node output/resume-color/job-layout-check.mjs` passed five cases:1280×720 dark/normal and light/reduced;1366×768 light/normal and dark/reduced;1440×900 dark/normal. At720px, footer actions occupy631–675px (44px tall) inside the680px dialog; job list height256px scrolls952px of content. At768px footer ends719px. All actions receive pointer hits and keyboard Tab reaches Cancel from the final job; list scrolling leaves footer geometry unchanged. Saved jobs, no-match search, Clear filters and Cancel were exercised. Selected-tab shadow is none. No page errors. All job/watch responses were isolated QA fixtures, with no provider or live catalog requests.

At1440×900, dialog, form, list and footer geometry exactly matched the captured pre-fix baseline. Evidence: `output/resume-color/job-layout-check.json`, `jobs-layout-before.json` and `jobs-footer-*.png`. The parent’s320px minimum resume-card grid rule remains intact.
