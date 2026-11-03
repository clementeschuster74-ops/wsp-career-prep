# Web reference screenshots

These screenshots are the reference the native app is compared against. clemente's rule from 2026-10-15 has three parts. Each screen keeps the web's information, functions and visual identity. Presentation adapts per device: iPhone is compared against the web at Mobile, and iPad and Mac against Laptop L. Real web breakage may be fixed natively, and each such fix is listed. Any other difference from the web is drift.

- Where: this folder on branch `claude/project-thread-xino21` (for the Mac) and `/mnt/project-files/web-reference/` (cloud threads). Don't merge it into apple-native; it's review material, not app code. Native shots go on branch `native-shots` under `<wave>/` with the same file names.
- Source: the web app in `src/` at apple-native 918bbd8 (the web sources are unchanged on the port branches), served by `vite` on spare port 5391.
- Browser: Chromium, reduced motion, a fresh student who skipped their name, with the role Investment Banking and no progress. Nothing is invented; the empty states are what a new student sees.
- Sizes:
  - `mobile/`: 375×812 at 2x (DevTools "Mobile M"), touch on. `*.full.png` is the whole scrolling page.
  - `laptop-l/`: 1440×900 at 1x.
- Each size has `light/` and `dark/` folders.
- Contact sheets: `sheet-mobile-light.png`, `sheet-mobile-dark.png`, `sheet-laptop-l-light.png`, `sheet-laptop-l-dark.png`.
- Retake: `tools/capture.mjs <out>` and then `tools/capture2.mjs <out>`. Both need `playwright-core` and a dev server on 5391.

| File                                                       | Screen                                       | Web route                                    |
| ---------------------------------------------------------- | -------------------------------------------- | -------------------------------------------- |
| 00-welcome                                                 | Landing                                      | /progress (first visit)                      |
| 01-setup-name, 02-setup-role, 03-setup-date, 04-setup-done | Setup steps 1–3, then done                   | Get started → Skip → Continue → Not sure yet |
| 10-progress                                                | Progress                                     | /progress                                    |
| 11-progress-plan                                           | Progress with the study plan link            | /progress?plan                               |
| 12-placement-test                                          | Placement test intro                         | /progress/test                               |
| 20-questions                                               | Question Bank, Your list                     | /questions                                   |
| 21-questions-sets, 22-questions-mine                       | Sets tab, Mine tab                           | /questions?list=sets, ?list=mine             |
| 23-question-ACC-1                                          | One question                                 | /questions/ACC-1                             |
| 24-paper-lbo                                               | Paper LBO                                    | /paper-lbo                                   |
| 25-search                                                  | History search (⌘K / Ctrl+K)                 | over /questions                              |
| 26-menu                                                    | Phone full-screen menu (mobile only)         | Menu button                                  |
| 30-coach                                                   | AI Coach start                               | /coach                                       |
| 31-ask                                                     | Chat (gateway offline)                       | /ask                                         |
| 32-sessions                                                | Study sessions library                       | /sessions                                    |
| 33-session-acc-fs-1                                        | One study session                            | /sessions/acc-fs-1                           |
| 34-mock-home, 35-mock-new                                  | Mock interview home, setup                   | /mock-interviews, /mock-interviews/new       |
| 40-resume-builder, 41-networking                           | Resume Builder, Networking (gateway offline) | /resume-builder, /networking                 |
| 42-books                                                   | Books (empty)                                | /books                                       |
| 43-profile                                                 | Profile and settings panel                   | the profile button                           |

The web shows the placeholder name "John Doe" ("Welcome, John") when the name step is skipped (`src/lib/student.ts`). The native app copies it.
