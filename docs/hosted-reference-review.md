# Hosted reference comparison — 2026-10-06

Reference: https://wsp-interview-app.vercel.app/ in a separate in-app browser tab. Local: http://127.0.0.1:18897/WSP%20Interview%20Prep.html. This is a bounded comparison of the original four destinations plus focused local regression checks, not an assertion that every provider/device/path was exercised. The user's original hosted tab and existing records were not edited. No interview was started or answered on the hosted app.

| Surface | Observed match / intended difference |
| --- | --- |
| Question Bank | All10 topic counts match:226,151,229,176,151,378,153,175,185,196; total2,020. ACC-1 answer and key points match the hosted example. Original score bands Not drilled/<5/5–7/8–10 retained. New Weak/Starred/Mastered shortcuts use those existing records and URL filters. |
| Question interactions | Intended change: row text and eye reveal inline; labeled right arrow opens details. Back retains expanded answer and scroll. Frequently asked replaces Usually asked as requested. |
| Study Sessions | All10 topic counts match:12,8,12,10,7,8,21,7,14,8; total107. Six For you lesson titles/descriptions match verbatim in the inspected starting state. Accounting section headings match. |
| Mock interviews | All12 initial IB recommendation/preset entries remain, including the six previously under More interviews. The new Browse all interviews disclosure exposes them. Original in-progress mock reopened with its current question and composer. No new answer/end action executed. |
| Report Card | Readiness and Topics regions, role selection and topic practice actions retained. Personal score totals differ by browser-origin progress; no records were copied or reset to force parity. |

Focused local checks cover question/eye/arrow/Back/keyboard/focus, independent stars, filter URL restoration and Weak/Starred/Mastered combinations. Seven affected prior cases and the three latest focused checks passed across their relevant runs. TypeScript, production and single-HTML builds passed after the last source changes. Existing large-bundle/mixed-import warnings remain.

Visual checks covered1456×849 and1366×768, including normal-flow answer expansion, no horizontal overflow, transparent mint open-eye state, and preserved square Coach PNG (inactive grayscale/active green). The existing sidebar interpolates240↔56px over220ms and honors reduced motion. A user's pinched browser view (scale1.691) clipped automated captures; a fresh unzoomed tab was used instead of changing that view.

Limits: this pass does not certify paid AI scoring, microphone hardware or hosted/local provider parity. Local primary mocks retain their original static-build fallback. The missing Resume service was restarted through the existing launcher; its new process reports Gemini configured:false, so live voice requires a configured provider. No credentials were read/copied or storage migrations performed. Resume color/paper contrast evidence is in resume-color-review.md; native Figma interactions are documented separately.
