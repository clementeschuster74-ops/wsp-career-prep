# Native app vs the React app: gaps on 2026-11-21

The React app as served on port 5241 (`home-v20`, 7b704d94 plus its uncommitted Home edits) is the
reference. iPhone is compared against the web at 375×812. Web shots: `web-reference-2026-11-21/`.
Native shots before any change: `native-shots-2026-11-21/before/` (same file names).
Both folders were removed from main on 2026-12-07 and are still in Git at commit `46ba9d5b`
(`git show 46ba9d5b:<path>`, or `git checkout 46ba9d5b -- web-reference-2026-11-21` for a set).
Ranked by how visible the difference is. "Keep" marks a native adaptation that stays.

## Home (iPhone), first

| # | Part | Web | Native now | Kind |
|---|---|---|---|---|
| 1 | Hero | Navy card, illustrated banker at the right, white Nunito title, bright cyan 3D "Start mock →" at the left | Pale blue card, "Your next step" label, book art, full-width dark cyan button | Layout, color, art |
| 2 | Sections | From your coach, This week, Weak spots, Weekly goal (ring), Coming up, Your progress, then "In detail": Score trend, Mock interviews, By topic, Achievements | Ask your coach and Practice questions tiles, Up next, Quick actions, Upcoming dates, By topic, Achievements | Missing: coach note, This week, Weak spots, Weekly goal card, Your progress, In detail heading, Score trend, Mock interviews. Extra: the two tiles, Up next, Quick actions |
| 3 | Cards | White surface, 1 px border, bold Nunito titles | Blue-tinted fills, no border, Inter titles | Color, type |
| 4 | Greeting | "Welcome" in Nunito with cyan sparkle strokes either side | "Welcome, John" in Inter | Type; the name follows the web's rule (none when skipped) |
| 5 | Level | Graduation cap art, level name, info button, progress bar, ⋯ on one row under the greeting | A stat strip above the greeting: Intern → Analyst bar, 0/20 ring, outline flame, ⋯ in a glass circle | Layout, art |
| 6 | Top bar | Menu button, Wall Street Prep logo centered, flame art with the streak | None (the strip above) | Missing logo and flame art. Keep: the tab bar replaces the menu button |
| 7 | By topic rows | "Practice →" link per row | Chevron per row | Small |
| 8 | Achievements | "0 of 26" on one line, four emblems (three locked, one earned style) | "0" over "of 26 earned", three outlines, a "First Drill" row | Small |
| 9 | Streak count | 84 for a new student: a fixed demo number in `Home.tsx` (`TOP_BAR_FLAME`) | The real streak (0) | Keep the real number; the web's is a placeholder |

## Other screens (iPhone)

| Screen | Gap | Rank |
|---|---|---|
| Log-in | Web: banker hero image with the logo, "Log in", "Wall Street Prep Interview Prep", demo note. Native: book art, another subtitle, "New here? Sign up", no demo note | High |
| Setup | Web: hero image, three steps with dots ("1 of 3"), date field, "You're set." with Go to Home. Native: intro carousel first, progress bar, inline calendar, an extra weekly-goal step, a summary with the path | High |
| AI Coach | Web: "AI Coach" title with the role picker, full-width Chat/Study switch, "What can I help you with?" left-aligned over the composer, disclaimer line. Native: "Ready to sharpen your technicals?" centered, smaller switch, one-row composer | High |
| Questions | Web: "Questions" title with its icon, role picker, topic picker as a full-width field, mark buttons row. Native: no title, a name chip, topic as an inline link, count at the right | Medium |
| Paper LBO | Web: "Paper LBO" card with New case and Start timer, Foundation/Standard/Advanced switch, stacked fields. Native: a Standard menu, fields side by side, Check answer and Show solution visible | Medium |
| Applications | Web: centered "Applications Tracker", program pills, filter fields, a table. Native: a search field, one program menu, a list | Medium (the list is a phone adaptation; pills and title can match) |
| Path | Web: title with the role picker. Native: back button, no role picker | Low |
| Study sessions | Web: title "Study sessions" large, search, filter button, "All (107)" field. Native: small centered title, the same lists | Low |
| Mock interviews, Mock setup | Titles are smaller and centered natively; lists match | Low |
| Question page | Matches | None |
| Books | Matches | None |
| Top bar on every screen | Web: menu button and logo. Native: tab bar and per-screen bars | Keep |
| Study session, Resume Builder, Networking | Not comparable today: the web shows "not connected" for Resume and Networking on 5241, and the native session had no AI gateway | Blocked |

Dark mode follows the same list; the native dark tokens already use the web's navy theme.

## Status after the iPhone pass, 2026-11-21

After shots: `native-shots-2026-11-21/after/iphone/`. Checked in one iPhone simulator only.

| Screen | Status |
|---|---|
| Home | Matched (rows 1 to 8 above), checked again on 2026-11-21 against a 375-wide capture of the web (`native-shots-2026-11-21/web-home`): By topic rows (15 pt medium names, taller rows, hairlines ending with the words), Achievements (count on one line, three locked emblems and the next one ringed) and the plus on Coming up were off and are fixed. Done since: the web's fire art, the "⋯" data menu, the weekly goal edited in its card. Open: topic icons on This week's rows. Row 9 kept (the real streak). |
| Log-in | Matched. Sign up removed: the web has none. |
| Questions | Matched: title, role picker, topic as a field, logo in the bar. |
| Path | Matched: title row with the role picker. |
| Applications | Matched: centred title and program pills. The list stays (phone adaptation). |
| Paper LBO | Left as is: the one-screen layout was asked for on 2026-10-16; the web's stacked layout needs scrolling to reach Check answer. |
| Setup | Matched: the web's three short steps (name, role, date), then Go to Home. |
| AI Coach | Kept as the ChatGPT-style screen (decided 2026-11-21); behaviour borrowed from ChatGPT is listed in `chat-reference.md`. |
| Study sessions, Mock interviews | Kept: the title in the system bar with Back. |

The web's headings use Nunito, bundled in the app (`Font.display`).
