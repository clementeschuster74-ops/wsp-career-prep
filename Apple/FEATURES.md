# Feature map: web to native

Every feature and meaningful UI state of the Wall Street Prep Interview Prep web app (`src/`, the spec) mapped to its home in the native SwiftUI app. No feature is deleted: features may be merged, moved or hidden behind progressive disclosure, but dropping one needs the user's sign-off (see "Device fit").
Status legend: **planned** = has a native home, not built; **built** = implemented, not yet verified against its check; **verified** = its check passed, with evidence in `Apple/STATUS.md`. **removed (owner)** = clemente chose to leave it out of the native app.
Phases follow `docs/swiftui-plan.md` §5 (0 Foundation, 1 Questions, 2 Drill, 3 Progress, 4 AI Coach, 5 Vision/Watch/widgets and module decision, 6 Release). This session covers phases 0 and 1.
Native IA (owner, 2026-10-15): the web's features, words, colours and layout, built from SwiftUI's own components styled close to the web (clemente 05:18Z, 05:21Z); navigation follows Apple's guidelines where it improves the flow (Apple/docs/web-fixes.md, Navigation changes). iPhone: a TabView (AI Coach, Questions, Home in the centre, Explore, then the Search tab with role `.search` at the trailing end) with system navigation bars, sheets, swipe actions and context menus. iPad and Mac: Apple's sidebar (`NavigationSplitView`): Home, Questions, AI Coach, then Explore's three pages, then Chats with Search, Pinned and History. Web sources are repo-relative `path:line`.

## Shell & navigation

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| SH-01 | App shell: one nav + one workspace; fade on page change only (not on filter/tab/step changes) | src/App.tsx:152-161 | TabView root; crossfade on tab switch only; none under Reduce Motion | Apple's sidebar (NavigationSplitView) beside the detail column; fade on page change only; none under Reduce Motion | 0 | built |
| SH-02 | Seven destinations (Progress, Questions, AI Coach, Resume Builder, Networking, Applications, Books) with icons and blurbs | src/data/nav.ts:29-67 | Tabs AI Coach, Questions, Home (the web's Progress) in the centre; Explore › Resume Builder, Networking, Applications, Books | Sidebar: Home, Questions, AI Coach, then "Explore" with Resume Builder, Networking, Applications, Books (the web's order) | 0 | built |
| SH-03 | Current-page highlight; AI Coach current on /coach, /ask, /sessions, mocks; Questions current on Paper LBO | src/data/nav.ts:26-27; src/components/sidebar/Sidebar.tsx:642-648 | Selected tab; Coach tab stays selected across Chat/Study/Mock; Questions tab owns Paper LBO | Sidebar selection (system), with the same grouping | 0 | built |
| SH-04 | AI Coach nav mark (CoachMark), grayscale when not current | src/components/sidebar/Sidebar.tsx:651-655; src/components/shared/CoachMark.tsx:1-26 | Coach tab icon = CoachMark symbol, tinted when selected | Sidebar row icon, same rule | 0 | built |
| SH-05 | Each section reopens where the student left it (drill not restored); re-click current section goes to its top | src/lib/lastPlace.ts:5-45; src/App.tsx:149-151 | Each tab keeps its NavigationStack path; re-tap selected tab pops to root; open drill not restored | Per-sidebar-item path kept (SceneStorage); reselect pops to root | 0 | built |
| SH-06 | AI Coach entry always opens the start screen (no last place) | src/App.tsx:166-168; src/lib/coachMode.ts:81-84 | Coach tab tap from another tab shows start screen | Sidebar AI Coach always shows start | 4 | built |
| SH-07 | Logo button goes to Progress; light/dark logo; hidden in rail | src/components/sidebar/Sidebar.tsx:596-606 | Logo on Welcome; the Home tab is the landing page; no wordmark in Home's bar (HIG: not titled with the app's name) | No logo row: Home is the sidebar's first row (HIG: not titled with the app's name; web-fixes) | 0 | built |
| SH-08 | Collapse sidebar to 56px icon rail (wide screens), animated, reduced-motion instant | src/components/sidebar/Sidebar.tsx:531-569; src/index.css:1798-1848 | n/a (tab bar) | The system's hidden sidebar in place of the rail: its sidebar button, the iPad edge swipe and ⌃⌘S (SidebarCommands), kept per window (web-fixes) | 0 | built |
| SH-09 | Rail tooltips on nav and chat controls | src/index.css:1841-1867 | n/a | n/a: no rail (the system's hidden sidebar, SH-08) | 0 | built |
| SH-10 | Rail keeps chat controls; footer (profile, demo) hidden and inert | src/components/sidebar/Sidebar.tsx:321-330,684-699 | n/a | n/a: no rail; hidden, the sidebar's New conversation is still ⇧⌘O and the profile the iPad sidebar's initials or Settings (Mac) | 0 | built |
| SH-11 | Chats group on every page: New conversation, Search, Pinned, History | src/components/sidebar/Sidebar.tsx:664-718 | Search tab (every screen) holds Pinned and History; New conversation in Coach tab toolbar | Sidebar "Chats" section on every screen: Search, Pinned, History; New conversation is the sidebar's bar button | 4 | built |
| SH-12 | Search hint ⌘K on Apple platforms, aria-keyshortcuts | src/components/sidebar/Sidebar.tsx:30-31,684-696 | Hardware keyboard ⌘K selects Search tab | ⌘K shown in menu (Mac) and ⌘-hold HUD (iPad) | 1 | built |
| SH-13 | New conversation: opens Coach start on last tab, clears unsent start draft only, focuses composer | src/App.tsx:139-148,171 | Coach tab toolbar compose button | The sidebar's bar button + ⇧⌘O menu command | 4 | built |
| SH-14 | Phone top bar (Menu, logo; pencil only on AI Coach pages) | src/components/sidebar/Sidebar.tsx:607-617 | Replaced by tab bar; Coach nav bar carries compose button | n/a | 0 | built |
| SH-15 | Phone full-screen menu (focus trap, Escape, scroll lock, inert workspace) | src/components/sidebar/Sidebar.tsx:383-415 | Merged into tab bar (system focus handling) | n/a | 0 | built |
| SH-16 | Phone menu closes on choice, then acts | src/components/sidebar/Sidebar.tsx:416-422 | Tab selection is immediate | n/a | 0 | built |
| SH-17 | Phone menu short lists: Pinned 3, History 3, each hidden when empty; body scrolls only when nothing fits | src/components/sidebar/Sidebar.tsx:458-469; src/index.css:2101-2165 | Search tab empty-query view: Pinned and History sections, hidden when empty | n/a | 4 | built |
| SH-18 | Breakpoint switch at 900px resets sidebar and closes flyouts | src/components/sidebar/Sidebar.tsx:358-382 | n/a | Size-class change (Split View, Stage Manager): compact uses the tab layout, regular Apple's sidebar, shown again; popovers dismiss | 0 | built |
| SH-19 | Pinned list in sidebar, newest first, only rows that fit (sidebar never scrolls) | src/components/sidebar/Sidebar.tsx:462-487,702-708 | Search tab › Pinned section | Sidebar Pinned rows, every pinned chat (the system sidebar scrolls; web-fixes); the Pinned control opens the flyout as a popover | 4 | built |
| SH-20 | History list: unpinned chats + study sessions + mocks by last activity, max 8, fewer when short | src/components/sidebar/Sidebar.tsx:458-487,709-715 | Search tab › History section | Sidebar History rows, max 8 (the sidebar scrolls); the History control opens the flyout as a popover; Search finds the rest | 4 | built |
| SH-21 | Active history row (aria-current) for open session or mock | src/components/sidebar/Sidebar.tsx:439-447 | Row checkmark/highlight in Search tab | The open row in medium Ink Strong, read as selected; AI Coach keeps the sidebar selection | 4 | built |
| SH-22 | Open history row: chat thread, study session (fresh), mock | src/components/sidebar/Sidebar.tsx:426-447 | Push the item in Coach tab | Opens it in the workspace | 4 | built |
| SH-23 | Chat row … menu: Pin/Unpin in background; pin mark | src/components/sidebar/Sidebar.tsx:170-284 | Row swipe action + context menu Pin/Unpin; pin glyph | The web's … button on hover or focus (always on touch) opens Pin/Unpin; pin mark while pinned; context menu as an extra | 4 | built |
| SH-24 | Row menu placement and dismissal (above near bottom; closes on scroll, resize, Escape) | src/components/sidebar/Sidebar.tsx:174-217 | System context menu | Pin/Unpin in the system menu from the row's … button; the system places and dismisses it (scroll, resize, Escape) | 4 | built |
| SH-25 | Focus follows a pinned/unpinned chat to its new list; deleted chat sends focus to Search | src/components/sidebar/Sidebar.tsx:352-366,488-498 | AccessibilityFocusState moves to row; else Search field | Same; keyboard focus too | 4 | planned |
| SH-26 | Pinned flyout: every pinned chat | src/components/sidebar/Sidebar.tsx:97-168 | Search tab › Pinned › See all | Popover from sidebar Pinned | 4 | built |
| SH-27 | Pinned flyout empty: "No pinned chats yet." | src/components/sidebar/Sidebar.tsx:450-452 | Empty Pinned list message | Popover empty message | 4 | built |
| SH-28 | History flyout grouped (Study sessions, Mock interviews, Chats) with counts and relative days | src/components/sidebar/Sidebar.tsx:115-164; src/lib/utils.ts:61-68 | Search tab › History › See all (sectioned list) | Popover from the sidebar's History control, grouped with counts and relative days | 4 | built |
| SH-29 | History flyout empty: "No study sessions, mock interviews or chats yet." | src/components/sidebar/Sidebar.tsx:453-457 | Empty History message | Popover empty message | 4 | built |
| SH-30 | Flyout behavior: beside trigger, clamped, one at a time, Escape/outside closes, focus returns | src/components/sidebar/Sidebar.tsx:499-525 | n/a (pushed lists) | The flyout as a popover beside its trigger: one at a time, Escape/outside closes, focus returns | 4 | built |
| SH-31 | Live list sync on progress change, Coach BroadcastChannel and tab show | src/components/sidebar/Sidebar.tsx:345-347; src/data/coachChats.ts:58-92 | ProgressStore (the web's JSON file) and ChatStore observed live; refresh on scene active | Same, across windows | 4 | built |
| SH-32 | Chat listing rules: titled, not archived, valid date; hide untouched "New Coach conversation"; empty when store missing or erasing | src/data/coachChats.ts:15-56 | Same filter on native chat store | Same | 4 | planned |
| SH-33 | Mock, Resume/Networking editor and Ask chat kept alive while hidden | src/App.tsx:81-92,199-231 | View state owned above tabs; switching back keeps state | iPad keeps each visited destination alive; the Mac builds only the one showing. On both the window keeps the mock (MockRetention), the editor (ResumeEditor) and the Chat (one ChatModel: the open chat, the held request, each chat's staged files and answer switch) outside the views; a hidden Chat stops its reply and dictation | 4 | built |
| SH-34 | Background prefetch of question data and page code | src/App.tsx:48-57 | ContentStore decodes bundle off-main at launch | Same | 0 | built |
| SH-35 | URL is the source of truth; filters replace history, pages push | src/lib/router.ts:1-46; src/lib/routes.ts:17-42 | Codable NavigationPath + SceneStorage restoration; filter changes don't push | Same per window | 0 | built |
| SH-36 | Route table and fallbacks (unknown → Progress; /report-card, /focus-areas, /practice-tools redirects) | src/lib/routes.ts:30-54; src/App.tsx:78-80 | `onOpenURL` router mirrors web paths; unknown → Progress; legacy paths mapped | Same | 1 | built |
| SH-37 | File/standalone hash routing | src/lib/router.ts:15-35 | Not applicable (no file mode); router accepts `#/path` links too | Same | 1 | planned |
| SH-38 | History-entry state (first message, files, attached question, voice flag) consumed once | src/lib/router.ts:23-36; src/lib/coachMode.ts:86-107 | Navigation value payload, cleared after first use | Same | 4 | built |
| SH-39 | Study session deep links (?from, ?c, &m, ?focus; unknown lesson → library) | src/App.tsx:95-107,234-245 | Router → Coach tab › session | Same | 4 | built |
| SH-40 | Mock deep links (home, new, ?start, id, legacy ?source) | src/App.tsx:76-77,278-291 | Router → Coach tab › mock | Same | 4 | built |
| SH-41 | Scroll to top on page change | src/lib/lastPlace.ts:40-45 | New screens open at top; tab re-tap scrolls to top | Same | 0 | built |
| SH-42 | AI Coach breadcrumb (Back to Chat/Study; AI Coach / Study / page, wrapping; the Mock chip is gone from the web) | src/components/shared/Breadcrumb.tsx:1-88 | Navigation bar back button + title | Same: the system navigation bar on every width (Back with long-press history and the edge swipe, the page title and subtitle, the Mac's window title); no Mock chip | 4 | built |
| SH-43 | Breadcrumb on phones (crumbs hidden; Mock word sr-only ≤430px; 44px back) | src/components/shared/Breadcrumb.tsx:28-74 | System nav bar (44pt back) | Same system bar | 4 | built |
| SH-44 | Ask chat breadcrumb (AI Coach / Chat) | src/App.tsx:226-231 | Navigation bar titled "Chat" with New chat as its one trailing button (the shell's New conversation isn't repeated) | Same | 4 | built |
| SH-45 | Current-page highlight slides between nav items, and into the rail's square as the sidebar collapses | src/components/sidebar/Sidebar.tsx:527-530,633-636 | Tab bar selection (system) | The system sidebar selection (no slide); none under Reduce Motion | 0 | built |
| SH-46 | Sidebar toggle: menu bars turn a quarter as it opens; label Menu / Close navigation (phone) or Expand / Collapse sidebar (wide, also its tooltip) | src/components/sidebar/Sidebar.tsx:531-569 | n/a (tab bar) | The system sidebar button (Show/Hide Sidebar, ⌃⌘S) in place of the web's toggle (web-fixes) | 0 | built |
| SH-47 | A chat just pinned or unpinned stays listed in its new list, even past the rows shown, until the page or layout changes | src/components/sidebar/Sidebar.tsx:352-366,464-469 | Row stays in its new Search tab section until the tab is left | Sidebar keeps the row until the page changes (a layout change rebuilds the sidebar) | 4 | built |

## Welcome

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| W-01 | Gate: once per tab, only on plain landing; deep links/queries skip; blocked storage shows every time | src/components/Welcome.tsx:16-30,47-55 | fullScreenCover on cold launch to Progress; skipped for deep links and restored state; once per launch | Full screen over the window (the web's welcome), same rules | 3 | built |
| W-02 | New vs returning detection (no name/progress/goals/role = new; unreadable storage = new) | src/components/Welcome.tsx:32-40,56 | Same rule on native store | Same | 3 | built |
| W-03 | Frame: Wall Street Prep logo (light/dark), safe areas, one fade, none under reduced motion | src/components/Welcome.tsx:80-105 | Full-screen onboarding view | Same full screen: logo top left, content in a 760 pt column | 3 | built |
| W-04 | Landing: "Welcome to Wall Street Prep Interview Prep." + Get started; Escape doesn't skip | src/components/Welcome.tsx:158-177 | The intro (owner 2026-10-31, "a full on onboarding"): three pages to swipe, each a Path illustration asking its question in a bubble, a Display line and a sentence (the bank's size, how often each question comes up, scoring to Nailed It and mocks); page dots (a tap turns, VoiceOver adjusts); the chunky Get started always shown | Same, in a 560 pt column | 3 | built |
| W-05 | Step counter (3 pills, "N of 3"; invisible on done) | src/components/Welcome.tsx:179-181,204-228 | A progress bar beside Back on each question, a fifth more each step, full on the plan | Same | 3 | built |
| W-06 | Step transitions (12px slide + fade; none under reduced motion) | src/components/Welcome.tsx:140-156 | Push/pop-style slide; crossfade under Reduce Motion | Same | 3 | built |
| W-07 | Sticky action bar (safe-area inset; main action first; Back icon-only ≤400px) | src/components/Welcome.tsx:107-117,194-203 | `safeAreaBar(edge: .bottom)` button bar | Same | 3 | built |
| W-08 | Step 1 name: autofocus, Continue disabled when blank, Enter submits, Escape keeps draft, Skip | src/components/Welcome.tsx:231-252,270-315 | TextField with `@FocusState`, `.onSubmit`, Skip button | Same + Return key | 3 | built |
| W-09 | Name rules: 24 graphemes, trimmed, spaces collapsed | src/lib/learner.ts:11-18 | Swift `Character` count limit | Same | 3 | planned |
| W-10 | Step 2 role: radio list, saved immediately, Enter continues | src/components/Welcome.tsx:317-382 | Six chunky cards (Surface in a 2 pt Card Border on its lip, sinking as pressed; chosen Brand Soft in a Brand border on a Brand lip, bold Prep Cyan, no check), each with the role's always-asked count | Same cards, one column | 3 | built |
| W-11 | Step 3 date: min today, Continue disabled without date, "Not sure yet", replans | src/components/Welcome.tsx:384-436 | The system calendar shown inline (from today on): iOS's multiple-date calendar keeping one day, the Mac's graphical calendar; nothing is saved until the student picks a day (today included, in one tap), so Continue waits as on the web; + Not sure yet | Same | 3 | built |
| W-12 | Name saved only when date step completes; abandoned setup restarts unless a role was chosen | src/components/Welcome.tsx:254-263 | Same persistence timing | Same | 3 | built |
| W-13 | Back keeps answers; Back from step 1 returns to landing | src/components/Welcome.tsx:57-62,189-203 | Back button in bar | Same | 3 | built |
| W-14 | Done: "You're set, {name}." + role + date (year only if not this year); Go to Progress | src/components/Welcome.tsx:438-469 | The plan: "You're set, {name}." over a card of the role, the interview with how soon and the weekly goal, then the path's five stages as the Path page's nodes rising one after another, each with where it stands for the role, the first marked Start here; Start preparing goes to Home | Same | 3 | built |
| W-15 | Greeting typography: long names (>12) step down; full stop never wraps alone | src/components/Welcome.tsx:127-138 | `ViewThatFits`/minimumScaleFactor; non-breaking period | Same | 3 | built |
| W-16 | Welcome back: name, role in brand green; Let's go, Change role, Change/Add name | src/components/Welcome.tsx:471-578 | The illustration of the stage the student is on, "Welcome back, {name}.", a card of Prepared for and Role (each opens its question in place), the interview with how soon and the path's five nodes; the chunky Let's go | Same | 3 | built |
| W-17 | Welcome back keys: Esc/Enter enters; Esc in change view goes back | src/components/Welcome.tsx:498-517 | Hardware keyboard only | `.keyboardShortcut` Return/Escape | 3 | built |
| W-18 | Returning student without a role must pick one first (no Back, no Escape) | src/components/Welcome.tsx:477-479; src/lib/role.ts:51-58 | Role step forced before greeting | Same | 3 | built |
| W-19 | Change role from welcome back (saves immediately, focus back to Change role) | src/components/Welcome.tsx:486-497 | Role step, returns to greeting | Same | 3 | built |
| W-20 | Change/Add name (Cancel/Escape back; Save enters app) | src/components/Welcome.tsx:524-535 | Name step | Same | 3 | built |
| W-21 | Learner name storage ('learner', declined flag; visit-only when blocked); Progress greets by first name | src/lib/learner.ts:1-48 | `@AppStorage` key `learner` (LearnerStore), the web's JSON | Same | 3 | planned |
| W-22 | Each screen's main button takes focus as it opens, with no ring for a mouse user (the ring shows once the keyboard is used) | src/components/Welcome.tsx:119-125,491-497 | `defaultFocus` / `@FocusState` on the main button | Same; focus ring only with keyboard | 3 | built |
| W-23 | Step explainers: name "Saved on this device only. You can change it here on the welcome screen next time."; role "It shapes your question list and your level…"; date "Progress counts down to it…" | src/components/Welcome.tsx:304-306,341-343,413-415 | Each question's explainer shown under its heading (name, role, date, weekly goal) | Same | 3 | built |
| W-24 | Weekly goal question (native onboarding only, owner 2026-10-31) | src/lib/goals.ts `WEEKLY_GOALS` | After the date: four chunky cards, Light 10, Steady 20 (the default), Serious 30, Intense 50 a week, saved as Home's stepper saves it | Same | 3 | built |

## Progress

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| P-01 | Routes: /progress, /progress/test, /progress?plan, legacy redirects | src/components/report/ReportCard.tsx:38-41; src/lib/routes.ts:27-53 | Home tab root; test = fullScreenCover; plan = sheet; router maps links | Home page in the workspace; the test is its own page; plan in a sheet styled as the web's dialog card | 3 | built |
| P-02 | Greeting "Welcome, {first}" / "Welcome back, {first}" + subline | src/components/report/ReportCard.tsx:50-53,70-79 | First content under the large title "Home", in the headline style | Same, under the inline title "Home" | 3 | built |
| P-03 | Greeting takes focus on landing (not from sidebar) | src/components/report/ReportCard.tsx:54-59 | VoiceOver focus to greeting after Welcome | Same | 3 | built |
| P-04 | "Preparing for [role]" picker on Progress (app-wide) | src/components/report/ReportCard.tsx:64-69 | … Progress actions, then the profile initials, as the bar's trailing items; the role card ("Preparing for", role, level) opens the role choice in a sheet; the role is also set in Profile and settings | … as the bar's trailing item; the role in Profile and settings; the title "Home" | 3 | built |
| P-05 | Practice card empty: one-square-per-day explainer, empty grid | src/components/report/Practice.tsx:56,82-85 | Empty card copy | Same | 3 | built |
| P-06 | Practice view tabs Overview/Topics (arrow keys, sliding underline) | src/components/report/Practice.tsx:89-118 | The web's underline tabs Overview / Topics, full width over a rule; underline slides | Same, inline with the ranges; arrow keys | 3 | built |
| P-07 | Ranges 7 days / 30 days (default) / All time | src/components/report/Practice.tsx:22-26,119-136 | The web's range pill group (sliding surface pill on a tinted track) on its own row | Inline with the tabs | 3 | built |
| P-08 | Range and view survive Back; fresh visit = 30 days, Overview | src/components/report/Practice.tsx:46-52 | SceneStorage | Same | 3 | built |
| P-09 | Figures: Questions answered, Concepts studied, Active days, Streak or Last practice | src/components/report/Practice.tsx:62-72,149-161 | 2×2 grid, numericText transition | 4 across | 3 | built |
| P-10 | Streak and active-day rules (through yesterday; drills, mocks, concepts) | src/data/activity.ts:7-34,70-92 | Logic port + parity test | Same | 3 | built |
| P-11 | Year grid heatmap (52 weeks, Sun–Sat, Mon/Wed/Fri, months, 5 shades) | src/components/report/Practice.tsx:223-375 | Canvas/Grid heatmap | Same | 3 | built |
| P-12 | Grid week count 52 / 26 / 13 by width | src/index.css:2703-2735 | 13 weeks portrait, 26 landscape | 52 weeks | 3 | built |
| P-13 | Day label tooltip (350ms hover, instant on focus) | src/components/report/Practice.tsx:235-281 | Tap or long-press shows day label | Pointer hover + keyboard focus | 3 | built |
| P-14 | Grid keyboard nav + accessible names per day | src/components/report/Practice.tsx:248-261,296-356; src/data/activity.ts:131-142 | VoiceOver day labels; adjustable by week | Arrow keys, Home/End | 3 | built |
| P-15 | Topics view: share by topic with meters, never truncated | src/components/report/Practice.tsx:171-221 | Stacked rows | Inline details | 3 | built |
| P-16 | Topics view empty: "No practice in the last 7/30 days." / "No practice yet." | src/components/report/Practice.tsx:179-184 | Empty copy per range | Same | 3 | built |
| P-17 | Recommended next step card (title, detail, primary action) | src/components/report/ReportCard.tsx:84-88,166-192 | On Home, after the greeting and the role card | Spans 2 of 3 columns | 3 | superseded by P-93 (web 2026-10-29) |
| P-18 | AI next step pick with reason "· Picked by AI" (/api/plan/next) | src/data/nextStep.ts:416-464 | Same card; reason line | Same | 3 | built |
| P-19 | AI next step fallback (no server/key, 30s timeout, invalid reply) keeps rule step | src/data/nextStep.ts:416-441 | Rule step stays, no label | Same | 3 | built |
| P-20 | AI next step cache (day; null 10 min; corrupt/future rejected) | src/data/nextStep.ts:377-412 | Cached in `@AppStorage` (the web's next-step cache key) | Same | 3 | built |
| P-21 | Rule order: unfinished mock/study (newest first), placement test | src/data/nextStep.ts:55-115 | Logic port + parity test | Same | 3 | built |
| P-22 | Rule order: plan item, placement suggestion when date set | src/data/nextStep.ts:116-144 | Logic port | Same | 3 | built |
| P-23 | Rule order: topics, mock, weak spots, marked Weak, up to 3 sets | src/data/nextStep.ts:146-205 | Logic port | Same | 3 | built |
| P-24 | This week: N of goal, meter, "N to go by Saturday." / "Weekly goal reached." | src/components/report/Dashboard.tsx:60-109 | This week card | Same | 3 | superseded by P-97 (web 2026-10-29) |
| P-25 | Interview line: N days / tomorrow / today / passed, optional bank | src/components/report/Dashboard.tsx:110-124; src/lib/goals.ts:51-73 | Calendar row in This week | Same | 3 | built |
| P-26 | "Add your interview: role, bank and date" when no date | src/components/report/Dashboard.tsx:113-123 | Button opens goals sheet | Same | 3 | superseded by P-98 (web 2026-10-29) |
| P-27 | Edit goals form (role, bank ≤60, date, weekly goal 10/20/30/50) | src/components/report/Dashboard.tsx:137-244 | The web's goals form as a system `Form` in a sheet (medium and large detents), Cancel and Save in its bar, one success haptic on Save; menu pickers, a labeled Bank field ("Optional"), the compact date picker with a clear button | The same `Form` in a popover from Edit goals (iPad: Cancel and Save in its bar, ⌘Return saves; Mac: a columns form with Cancel and Save under it) | 3 | superseded by P-97, P-98 (web 2026-10-29) |
| P-28 | Save goals: trim, set role, replan on change, focus back | src/components/report/Dashboard.tsx:72-77; src/data/plan.ts:206-224 | Save in sheet | Same | 3 | built |
| P-29 | Cancel/Escape discards edits | src/components/report/Dashboard.tsx:68-71,155-159 | Cancel in sheet | Cancel / Escape | 3 | built |
| P-30 | Goals persistence and validation (bad date → none; goal → 20) | src/lib/goals.ts:11-49 | `@AppStorage` with validation | Same | 3 | planned |
| P-31 | Plan line: no test → "Plan it: take the placement test" (hidden without future date) | src/components/report/StudyPlan.tsx:30-77 | Link row in This week | Same | 3 | superseded by P-99 (web 2026-10-29) |
| P-32 | Plan line: "Finish the placement test (N of M)" | src/components/report/StudyPlan.tsx:57-64 | Link row | Same | 3 | built |
| P-33 | Plan line: "Plan the days to your interview" (finished test, no plan) | src/components/report/StudyPlan.tsx:65-70 | Button row | Same | 3 | built |
| P-34 | Plan line: "Building your plan…" live status | src/components/report/StudyPlan.tsx:40,79-83 | The web's plan line reading "Building your plan…", announced by VoiceOver | Same | 3 | built |
| P-35 | Plan line: "Week N of M · focus" + View plan | src/components/report/StudyPlan.tsx:41-56 | Row opens plan sheet | Same | 3 | superseded by P-99 (web 2026-10-29) |
| P-36 | Study plan dialog: "Your plan to {date}", by AI or by rules, summary + coverage warning | src/components/report/StudyPlan.tsx:84-226 | Sheet (large detent) | Sheet | 3 | built |
| P-37 | Plan week rows (current bold "· this week"; X of Y done; future counts) | src/components/report/StudyPlan.tsx:143-176 | List sections | Same | 3 | built |
| P-38 | Current week items: session or question rows, done check + strikethrough | src/components/report/StudyPlan.tsx:176-184,228-267; src/data/plan.ts:247-266 | Rows open drill or session | Same | 3 | built |
| P-39 | Show N more / Show fewer (6 first) | src/components/report/StudyPlan.tsx:94,185-194 | Disclosure button | Same | 3 | built |
| P-40 | Retake the test / Update plan ("Updating…") / Done | src/components/report/StudyPlan.tsx:203-222 | Retake the test and Update plan in the sheet's bottom bar; Done is the bar's system close button | Same | 3 | built |
| P-41 | AI plan (/api/plan, 80s) accepted only if it passes every check | src/data/plan.ts:74-204; docs/CURRENT_STATE.md:126-149 | Plan builder via gateway | Same | 3 | built |
| P-42 | Rules plan fallback + "goal too small" coverage warning | src/data/plan.ts:74-123; src/components/report/StudyPlan.tsx:128 | Logic port + parity test | Same | 3 | built |
| P-43 | Plan race safety (newer build wins; reset discards) | src/data/plan.ts:140-204,226-236 | Task cancellation + generation token | Same | 3 | built |
| P-44 | Your level panel (Intern, Analyst, Associate, Managing Director) | src/components/report/ReportCard.tsx:92-133 | Level card | Same | 3 | superseded by P-95 (web 2026-10-29) |
| P-45 | Level ladder (4 rungs, current filled ≥4%, aria-current step) | src/components/report/ReportCard.tsx:436-475 | Ladder view, rungs animate in sequence | Same | 3 | superseded by P-95 (web 2026-10-29) |
| P-46 | Readiness computation (coverage, strength, MD rule, depth) | src/data/readiness.ts:29-133,173-184 | Logic port + parity test | Same | 3 | built |
| P-47 | Goal text: what's left, or "You've reached it…" | src/components/report/ReportCard.tsx:503-517; src/data/readiness.ts:96-106 | Line under ladder | Same | 3 | built |
| P-48 | Coverage and Strength gauges ("—" with no practice) | src/components/report/ReportCard.tsx:118-131,477-501 | Two Gauges | Same | 3 | superseded by P-95 (web 2026-10-29) |
| P-49 | "How your level is worked out" info popover | src/components/report/ReportCard.tsx:354-434 | Info button → sheet | Popover | 3 | built |
| P-50 | Score trend: 12-week column chart, empty weeks blank, staggered bars | src/components/report/ScoreTrend.tsx:7-130 | The web's 12-column chart (drawn columns, empty weeks blank, staggered bars) | Same | 3 | built |
| P-51 | Score trend empty copy until first scored drill | src/components/report/ScoreTrend.tsx:122-127 | Empty card copy | Same | 3 | built |
| P-52 | Week readout ("Week of … average X across N answers") + keyboard | src/components/report/ScoreTrend.tsx:17-35,61-120 | Tap a column to select its week; VoiceOver reads each column with the web's aria-label | Pointer hover + arrow keys | 3 | built |
| P-53 | Mock interviews summary ("N completed", latest with average or "—") | src/components/report/Dashboard.tsx:246-315 | Mocks card; latest opens report | Same | 3 | superseded by P-101 (web 2026-10-29) |
| P-54 | Mock start or resume button; intro copy with none finished | src/components/report/Dashboard.tsx:287-303 | Button opens mock (phase 4) | Same | 3 | superseded by P-96 (web 2026-10-29) |
| P-55 | Weak spots panel (concepts + Study it; empty until focus data loads) | src/components/report/ReportCard.tsx:194-223; src/lib/weakLessons.ts:1-25 | Weak spots card | Same | 3 | built |
| P-56 | Weak spots empty copy | src/components/report/ReportCard.tsx:199-203 | Empty card copy | Same | 3 | built |
| P-57 | Weak spot rule (2+ questions, helped, shaky; cleared by 2 hits; "learned") | src/data/focus.ts:64-96 | Logic port + parity test | Same | 3 | built |
| P-58 | By topic table (Topic, Level, Avg, To goal, Next step; name opens Your list) | src/components/report/ReportCard.tsx:142-161,225-352 | List of topic rows | `Table` on regular width | 3 | built |
| P-59 | Level cell: level / "Not tested" / "Not graded" + counts | src/components/report/ReportCard.tsx:266-279 | Row subtitle | Column | 3 | built |
| P-60 | "N of M concepts understood" with explainer tooltip | src/components/report/ReportCard.tsx:239-247,280-298 | Tap reveals explainer | `.help()` + popover | 3 | built |
| P-61 | Avg ("—" none yet) and To goal bar | src/components/report/ReportCard.tsx:300-330 | Row metrics | Columns | 3 | built |
| P-62 | Next step pill (Practice, Redo under 5, Redo 5–7, Raise to 8.5+, Done) opens filtered Questions | src/components/report/ReportCard.tsx:331-348; src/data/nextStep.ts:209-286 | Row trailing button | Column button | 3 | built |
| P-63 | Phone stacked layout of By topic (≤701, 381, 335px) | src/index.css:2390-2448 | Stacked row layout; AX sizes stack further | n/a (table) | 3 | planned |
| P-64 | Per-topic grade (untested, low, mid lists; ungraded if only sometimes-asked) | src/data/readiness.ts:136-184 | Logic port | Same | 3 | built |
| P-65 | Dashboard groups: today / where you stand / what to work on | src/components/report/ReportCard.tsx:61-162 | Single scrolling column: greeting, role card, next step, Recent, then This week, Practice, Your level, Score trend, Mock interviews, Weak spots, By topic | 2+1 grids | 3 | superseded by P-93 (web 2026-10-29) |
| P-66 | Placement start page (count by topic, about an hour, out loud or typed, scored at end, stop any time) | src/components/report/PlacementTest.tsx:93-189 | The web's start page, pushed on the Progress stack | Page in the workspace (‹ Progress back) | 3 | built |
| P-67 | Start again / retake (?new) with replace note | src/components/report/PlacementTest.tsx:71-72,104-109,175-186 | Same page, Start again | Same | 3 | built |
| P-68 | Question selection (~50, proportional, deterministic) | src/data/placement.ts:10-89 | Logic port + parity test | Same | 3 | built |
| P-69 | "‹ Progress" back on every placement screen | src/components/report/PlacementTest.tsx:63-70 | The navigation bar's back button (Progress) on the pushed page | The web's ‹ Progress button above the column | 3 | built |
| P-70 | Runner: Question N of M, bar, topic + tier, 90s countdown (bold at 0, never stops) | src/components/report/PlacementTest.tsx:200-403 | Runner view, timer text | Same | 3 | built |
| P-71 | Submit answer (disabled empty; ⌘Return; background AI scoring, rules fallback) | src/components/report/PlacementTest.tsx:220-246,302-306 | Submit button; scoring Task | ⌘Return | 3 | built |
| P-72 | "I don't know" records all missed and moves on | src/components/report/PlacementTest.tsx:191-198 | Secondary button | Same | 3 | built |
| P-73 | Dictate pill ("Listening · Stop"; read-only while listening; errors) | src/components/report/PlacementTest.tsx:353-387 | On-device speech button in answer box | Same | 3 | built |
| P-74 | Topic dropped early after two wrong first answers | src/data/placement.ts:96-116 | Logic port | Same | 3 | built |
| P-75 | Stop for now / resume at next unanswered | src/components/report/PlacementTest.tsx:255-261 | Stop button; resume from Progress | Same | 3 | built |
| P-76 | "Scoring your last answer(s)…" live status | src/components/report/PlacementTest.tsx:252-270 | Announced progress state | Same | 3 | built |
| P-77 | Finish marks test done and auto-replans if date ahead | src/components/report/PlacementTest.tsx:210-218 | Same | Same | 3 | built |
| P-78 | Reset while scoring discards score | src/components/report/PlacementTest.tsx:220-236 | Generation guard | Same | 3 | built |
| P-79 | Results summary (right/partly/wrong split; by AI or "N scored by key terms") | src/components/report/PlacementTest.tsx:405-461 | Results view | Same | 3 | built |
| P-80 | Results plan status: building / ready + See your plan / Build my plan / add date | src/components/report/PlacementTest.tsx:462-482 | Status row with action | Same | 3 | planned |
| P-81 | Results by topic (stopped early note, split bar) | src/components/report/PlacementTest.tsx:485-514 | Topic rows, bar under name | Inline bar | 3 | built |
| P-82 | "Every answer" collapsible list, rows open the question | src/components/report/PlacementTest.tsx:516-551 | DisclosureGroup | Same | 3 | built |
| P-83 | Results: Retake the test / Back to Progress | src/components/report/PlacementTest.tsx:553-568 | Bottom buttons | Same | 3 | built |
| P-84 | Placement test is per role | src/components/report/PlacementTest.tsx:58 | Same | Same | 3 | built |
| P-85 | Heatmap shade steps: 0, 1–2, 3–5, 6–9, 10+ a day; an empty day is a faint ink tint kept apart from the first green | src/components/report/Practice.tsx:31-40 | Same steps in the heatmap colors, light and dark | Same | 3 | built |
| P-86 | Practice card eases to the new height when the view or range changes | src/components/report/Practice.tsx:60-61 | Animated height change; none under Reduce Motion | Same | 3 | built |
| P-87 | This week card eases to the Edit goals form's height and back, so the page below doesn't jump | src/components/report/Dashboard.tsx:65-66 | n/a (goals in a sheet, P-27) | n/a (goals in a popover, P-27: the card keeps its size) | 3 | superseded by P-97 (web 2026-10-29) |
| P-88 | Latest mock's date: Today, Yesterday, N days ago, else "Oct 6" | src/components/report/Dashboard.tsx:274-276,309-315 | Relative date formatter | Same | 3 | built |
| P-89 | Placement picks: always-asked counted double in topic shares, at least 2 per topic, about two thirds always-asked; prefers undrilled questions, an easy-medium-hard spread and untested concepts; topics take turns, easier first | docs/CURRENT_STATE.md:114-117; src/data/placement.ts:10-89 | Logic port + parity test | Same | 3 | built |
| P-90 | Each placement answer is saved as an ordinary drill (level, practice, Weak spots and Questions see it); starting again keeps the old answers as practice | src/components/report/PlacementTest.tsx:46-49,104; docs/CURRENT_STATE.md:121-124 | Same store writes | Same | 3 | built |
| P-91 | A plan applies only to its role and interview date, and only until that date | docs/CURRENT_STATE.md:108-110; src/data/plan.ts:269-276 | Validity check when the plan is read | Same | 3 | built |
| P-92 | Rules plan order: weak-concept sessions, the test's wrong and partly right questions, untested always-asked (weakest topic first), always-asked under 8, then usually-asked; with more than one week the last ends with a mock; labelled "planned by rules (the AI planner wasn't available)" | docs/CURRENT_STATE.md:138-143; src/data/plan.ts:74-123 | Logic port + parity test | Same | 3 | planned |
| P-93 | Home as hero and sections: Your next step, At a glance, Quick actions, Upcoming dates, Achievements, Your progress | src/components/home/Home.tsx Overview | One column; the hero and the glance fill the first screen | Main column beside a 340 pt rail, Your progress under both | 3 | built |
| P-94 | Your next step: one mock on what is left of the stage (≤10 questions; whole stage for Your Story / Behavioral Stories), "Start mock →", the stage track, "Or instead" study sessions and mock suggestions (AI picks the lead) | src/components/home/Home.tsx NextStep, useOtherSteps (WIP at 5241) | Hero card, 3 other steps | 5 other steps | 3 | built |
| P-95 | Level at a glance: "{Level} · N to {Next}" / raise your average / the top level; sheet with ladder, goal line and how it is worked out | src/components/home/Home.tsx StatStrip; src/data/readiness.ts questionsToNext | Level tile, sheet | Same, in the rail | 3 | built |
| P-96 | Four counts with short units (drilled, nailed, session(s), mock(s) passed), faint at 0, each opening its list | src/components/home/Home.tsx StatCell | Hairline grid, 4 across or 2×2 | 2×2 in the rail | 3 | built |
| P-97 | Weekly goal: ring, pencil → − / + stepping 5–50 saved at once, Sun–Sat dots; green with a check once reached | src/components/report/Dashboard.tsx WeeklyGoal; src/data/planSchema.ts WEEKLY_GOALS | Compact tile beside the level (56 pt ring beside the count) | In the rail | 3 | built |
| P-98 | Upcoming dates: interview card (bank, day, countdown) with the plan row; tracker banks at an interview stage, opening, closing, starred; Star banks to follow; one date form (Firm, What, When) | src/components/home/Upcoming.tsx; src/lib/applicationDates.ts | Section card, form in a sheet | In the rail | 3 | built |
| P-99 | Plan row as one button: Take the placement test / Finish… / Plan the days… / Week N of M · focus → / Plan out of date, Rebuild | src/components/report/StudyPlan.tsx PlanLine | Under the interview | Same | 3 | built |
| P-100 | Quick actions: Jump back in / Drill starred / Drill a topic; Resume your mock / Start a mock; the AI-picked resume row (resumeSteps) | src/components/home/Home.tsx QuickActions; src/data/resumeSteps.ts | Section card | Main column | 3 | built |
| P-101 | Mock interviews history: Passed / Not passed or the average band, date; Show all | src/components/home/Home.tsx MockHistory | Your progress card | Same | 3 | built |
| P-102 | Achievements on Home: earned of total, latest three emblems (or first three to earn), nearest badge with its bar | src/components/home/Achievements.tsx AchievementsCard | Section card | Main column, under Quick actions | 3 | built |
| P-103 | Streak freezes: one per 7 days in a row (two at most), spent on a missed day; snowflake tiles and the freeze row in Practice streak | src/data/activity.ts streakState; Home.tsx PracticeStreak | Streak sheet | Streak popover | 3 | built |
| P-104 | Path as its own place (/path): the stages as a map with banners, 3D steps, Start bubble, trophies and Scott's pictures | src/components/home/PathMap.tsx; src/data/path.ts | Explore row and Home's Path link | Sidebar row after Home | 3 | built |
| P-105 | Score trend scale as band icons; the empty grid under "After your first drill" | src/components/report/ScoreTrend.tsx | In Your progress | Same | 3 | built |
| P-106 | By topic: Level with concepts, Avg band, To goal meter, next step; untested shows name and step only | src/components/report/ReportCard.tsx ByTopic | Two lines a topic | Same | 3 | built |

## Questions

Phase 1 also carries Paper LBO (a Questions tab on web, not named in plan §5; proposed here, lead to confirm).

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| Q-01 | Header "Questions" + role picker; role/depth tailor every list | src/components/questions/QuestionBank.tsx:586-595 | Questions tab nav title; the role is set in Profile and settings (clemente, 2026-10-15) | The bar title "Questions" (the Mac's window title); the role is set in Profile and settings (clemente, 2026-10-15) | 1 | built |
| Q-02 | View tabs All questions / My questions / Sets / Paper LBO / Brain Teasers (arrows, short labels ≤480px). The Drills tab is removed (owner, 2026-10-22): a bare /questions and an old list=drills link open All questions | src/components/questions/QuestionBank.tsx:596-648 | A segmented control All / Mine / Sets / LBO / Teasers (short labels on phones) at the top of the list | The same tabs with full labels | 1 | built |
| Q-03 | Sets tab re-press returns to list of sets | src/components/questions/QuestionBank.tsx:596-648 | Re-select Sets pops to sets list | Same | 1 | built |
| Q-04 | List state restorable (view, topic, search, filters, sort, page, set, open question); legacy tier ids and multi-value links | src/lib/routes.ts:85-175; src/data/relevance.test.ts:43 | SceneStorage + router; must-know/essential → always/usually | Same per window | 1 | built |
| Q-05 | Your list (default): always + usually per topic (+ sometimes at Comprehensive), frequency label per row | src/components/questions/QuestionBank.tsx:86-111; src/data/relevance.ts:49-64 | Default scope | Same | 1 | built |
| Q-06 | Your list topic tabs with counts + All topics; opens on role's first topic | src/components/questions/QuestionBank.tsx:717-729; src/components/home/ChapterTabs.tsx:8-81 | The web's phone "Topic" select (bordered field, full width) with counts and All topics | Topic chips with counts, wrapping | 1 | built |
| Q-07 | All questions by topic (default Accounting or open question's topic; tier order, then own questions) | src/components/questions/QuestionBank.tsx:157-169; src/data/relevance.ts:35-39 | All questions tab + the phone topic select | All questions tab + topic chips | 1 | built |
| Q-08 | List search (number, wordings, answer; clear; "Search your list"/"Search all questions") | src/components/shared/ListSearch.tsx:1-38; src/data/questions.ts:27-36 | `.searchable` on list | The web's search box (340 pt) in the page toolbar; ⌘F as an extra | 1 | planned |
| Q-09 | Your list search spans all topics, restores topic on clear | src/components/questions/QuestionBank.tsx:133-146 | Same behavior | Same | 1 | built |
| Q-10 | All questions search grouped: current topic first, then the other topics under their headings with a count (no "No matches in…" / "Also in other topics" lines) | src/components/questions/QuestionBank.tsx:187-203,833-857 | Sectioned results | Same | 1 | built |
| Q-11 | Mastered and Weak toggles (either tag; tooltips) | src/components/questions/QuestionBank.tsx:752-772 | Filters sheet toggles + chips; toolbar quick toggles | Mastered and Weak buttons beside the search box, tooltips on hover | 1 | built |
| Q-12 | Starred toggle ("Your saved questions") | src/components/questions/QuestionBank.tsx:773-786 | Same | Same | 1 | built |
| Q-13 | Filters menu: the icon with a cyan dot while any is on ("Filters, N on" to VoiceOver), Frequency, Difficulty, Score, Sort; one option per facet, re-pick turns off | src/components/questions/FilterControls.tsx:91-391 | Filters icon (dot) → filters sheet; chosen options bold Prep Cyan on Brand Soft, no check | Filters icon (dot) in the page toolbar → the same list in a popover | 1 | built |
| Q-14 | Frequency filter (Always, Usually; Sometimes only at Comprehensive) with tier icons | src/components/questions/QuestionBank.tsx:299-308; src/components/questions/MetaIcons.tsx:95-114 | Filters sheet section | Submenu | 1 | built |
| Q-15 | Difficulty filter (Easy/Medium/Hard, 3-bar icon) | src/components/questions/QuestionBank.tsx:311-321 | Filters sheet section | Submenu | 1 | built |
| Q-16 | Score filter (Not drilled, <5, 5–7, 8–10) | src/components/questions/QuestionBank.tsx:322-332 | Filters sheet section | Submenu | 1 | built |
| Q-17 | Score bands incl. "Not scored" for legacy drills | src/data/questionMeta.ts:72-80; src/data/progress.ts:1033-1052 | Logic port | Same | 1 | planned |
| Q-18 | Eight sort orders; ties by topic order, bank before own, number; unscored last | src/data/questionOrder.ts:10-43 | Sort section in filters sheet | Sort submenu | 1 | planned |
| Q-19 | Active filter and sort chips, each removable (44pt) | src/components/questions/FilterControls.tsx:393-412 | Chip row under search | Same | 1 | built |
| Q-20 | Clear filters (disabled when none; keeps search, resets sort); no inline Clear all; chips are their glyphs (Brand Soft), each removes itself | src/components/questions/FilterControls.tsx:375-421 | The sheet's destructive "Clear filters" row; glyph chips | Same, in the popover | 1 | built |
| Q-21 | Filters menu keyboard nav (arrows, submenus, Escape restores focus) | src/components/questions/FilterControls.tsx:114-201 | n/a (sheet) | The web's own keys (arrows, submenus, Escape restores focus) on a custom panel, not the system menu | 1 | built |
| Q-22 | Concept filter "Testing: <concept>" from Progress, removable | src/components/questions/QuestionBank.tsx:180,390-399 | Chip with goal icon | Same | 1 | built |
| Q-23 | Row content: number, text, tier label, "Yours", difficulty, last score dot, "Your note" | src/components/questions/QuestionRow.tsx:74-119 | List row | Same row, the web's desktop layout (number column, marks at right) | 1 | built |
| Q-24 | Inline answer reveal in list (one at a time; Escape closes) | src/components/questions/QuestionRow.tsx:51-91,186-207 | Tap row expands Ideal answer + note inline | Same; Escape closes | 1 | built |
| Q-25 | "N wordings" chip expands the other wordings (no "Also asked as" heading) | src/components/questions/QuestionRow.tsx:110-127; src/components/questions/MetaIcons.tsx:254-330 | Disclosure in row | Same | 1 | built |
| Q-26 | Row marks Mastered, Star, Weak (exclusive tags; star independent; never score) | src/components/questions/QuestionRow.tsx:130-171; src/data/progress.ts:728-746 | The web's visible crown, star, triangle and Open chevron on the row's number line; plus leading/trailing swipe actions and context menu | The same visible buttons at the row's right with tooltips; context menu as an extra | 1 | built |
| Q-27 | Open question (chevron "Open question ACC-12"), records scroll | src/components/questions/QuestionRow.tsx:172-182 | NavigationLink push | Opens the question page in the workspace, as the web at Laptop L (not beside the list) | 1 | built |
| Q-28 | Scroll position and page restored on return | src/components/questions/QuestionBank.tsx:149-155 | NavigationStack keeps list | List and scroll kept on return | 1 | built |
| Q-29 | Pagination (50–500 per page, range, prev/next, numbers), page size remembered | src/components/questions/QuestionBank.tsx:222-255,879-1012 | One continuous lazy List with a count of matching questions at the top; no page buttons, no page-size setting (owner decided 2026-10-15, see Device fit) | Same | 1 | built |
| Q-30 | Empty: "No starred questions yet. Star a question to save it here." | src/components/questions/QuestionBank.tsx:520-575 | The web's empty text: centered title and line | Same | 1 | built |
| Q-31 | Empty: "No questions marked Mastered or Weak yet…" | src/components/questions/QuestionBank.tsx:520-575 | The web's empty text: centered title and line | Same | 1 | built |
| Q-32 | Empty filtered/search: message + "Search all questions" / "Clear filters" | src/components/questions/QuestionBank.tsx:520-575 | The web's empty text with "Search all questions" / "Clear filters" buttons | Same | 1 | built |
| Q-33 | My questions: Add question over the list (no count line); empty: an icon and "No questions of your own yet"; steps only within Mine | src/components/questions/QuestionBank.tsx:671-711,741-760 | Mine scope list + Add question | Same | 1 | built |
| Q-34 | My questions empty: "No questions of your own yet" + Add question | src/components/questions/QuestionBank.tsx:671-711 | The web's empty text with an Add question button | Same | 1 | built |
| Q-35 | Own questions with a topic also listed in that topic ("Yours", after bank) | src/components/questions/QuestionBank.tsx:74-81,157-169 | Same | Same | 1 | built |
| Q-36 | Add/edit own question (Question ≤500, Answer ≤8000, ≤5 key points, Difficulty, Topic) | src/components/questions/MyQuestionDialog.tsx:24-234 | Sheet Form | Sheet | 1 | built |
| Q-37 | Own question validation errors, focus first invalid, clear on edit | src/components/questions/MyQuestionDialog.tsx:43-72,104-115 | Inline field errors, `@FocusState` | Same | 1 | built |
| Q-38 | Key points bullet editor (Enter new bullet, paste splits, bullets stripped on save) | src/components/questions/MyQuestionDialog.tsx:9-22,74-96 | One field per key point, uncapped while typing; Return adds a point; paste splits lines; save shows 'Up to 5 key points, one per bullet.' | Same | 1 | built |
| Q-39 | Single submit; stays open until write completes; next MY-n number | src/components/questions/MyQuestionDialog.tsx:43-66; src/data/progress.ts:840-863 | Save disabled while saving | Same | 1 | built |
| Q-40 | Edit/Delete own question in … menu; "Delete MY-n?" cascade | src/components/questions/QuestionDetail.tsx:739-794; src/data/progress.ts:879-905 | More menu + confirmationDialog | Same | 1 | built |
| Q-41 | Sets list newest first ("N questions · Made by the Coach", relative date); New set, Make a set with AI | src/components/questions/StudySets.tsx:150-202 | Sets scope list + toolbar actions | Same | 1 | built |
| Q-42 | No study sets yet (explainer; Make a set with AI) | src/components/questions/StudySets.tsx:152-156 | The web's empty text with Make a set with AI | Same | 1 | built |
| Q-43 | New set dialog (Name ≤60; blank ignored; opens set) | src/components/questions/StudySets.tsx:38-44,210-259 | Alert with TextField | Same | 1 | built |
| Q-44 | One set: All sets back, name, count, Practice in order, Set actions | src/components/questions/StudySets.tsx:77-147 | Set detail list | Same | 1 | built |
| Q-45 | Empty set: "No questions in this set yet" + Browse questions | src/components/questions/StudySets.tsx:122-132 | The web's empty text with Browse questions | Same | 1 | built |
| Q-46 | Missing set: "This set no longer exists" | src/components/questions/StudySets.tsx:89-90 | The web's empty text | Same | 1 | built |
| Q-47 | Rename set (prefilled) | src/components/questions/StudySets.tsx:46-53 | Set actions › Rename… alert | Same | 1 | built |
| Q-48 | Delete set confirm; returns to sets list | src/components/questions/StudySets.tsx:54-66 | confirmationDialog | Same | 1 | built |
| Q-49 | Practice a set in order ("Set: name", N of M within set; missing ids skipped) | src/components/questions/QuestionBank.tsx:446-455,480-486 | Stepping follows set order | Same | 1 | planned |
| Q-50 | Make a set with AI (prompt ≤1000, 10/20/30, Mix; busy "Making your set..."; abort on close) | src/components/questions/StudySets.tsx:354-505 | Sheet; needs gateway | Same | 2 | built |
| Q-51 | AI set failures (unreachable, unavailable, rate limited, too few, stale catalog, unreadable) | src/components/questions/StudySets.tsx:340-395 | Inline alert in sheet; nothing saved | Same | 2 | built |
| Q-52 | Add to set dialog (checkbox per set, immediate; New set field) | src/components/questions/StudySets.tsx:261-326 | Sheet with a row per set (its name, its count, a checkmark while the question is in it), from the card's "…" menu | Same on iPad; system checkboxes on the Mac | 1 | built |
| Q-53 | "< Questions" back (history back from list, else navigate to its list) | src/components/questions/QuestionDetail.tsx:237-246 | Nav back button | Same: the system back button (⌘[ on the Mac) with its long-press history; the bar's title is the question's number, the topic the Mac's subtitle | 1 | built |
| Q-54 | Question page Filters popover (Browsing line + filters; narrows stepping list) | src/components/questions/QuestionDetail.tsx:1146-1228 | Toolbar Filters → same filters sheet with Browsing line | Popover | 1 | built |
| Q-55 | Browsing line ("Browsing: scope", chips, "N of M", Show all in scope; none for sets/Mine) | src/components/questions/QuestionDetail.tsx:1072-1134 | Header of filters sheet | Same | 1 | built |
| Q-56 | Contents drawer (all questions, stars, current highlighted, topic select, find, starred only) | src/components/questions/QuestionDetail.tsx:916-1070 | Contents sheet (detents) with search, from the bar's Filters and Contents menu | The web's Contents drawer, 420 pt, sliding in from the right edge | 1 | built |
| Q-57 | Contents empty: "No starred questions in this list yet." / "No question matches that." | src/components/questions/QuestionDetail.tsx:916-1070 | Empty rows | Same | 1 | built |
| Q-58 | Breadcrumb: topic button, session section, number, difficulty (no score on card) | src/components/questions/QuestionDetail.tsx:267-302 | The deck card's top line: number · topic (opens its list) · difficulty; the section is not shown | Same | 1 | built |
| Q-59 | Focus on heading at open; step closes answer, only text fades | src/components/questions/QuestionDetail.tsx:157-165,189-204 | AccessibilityFocus to question; text transition | Same | 1 | built |
| Q-60 | Reveal/Hide answer (hidden first; 48px full width on phone; reveal logged, deduped 60s) | src/components/questions/QuestionDetail.tsx:315-402; src/data/progress.ts:748-753 | A tap turns the card over between question and answer (cross-fade with Reduce Motion); "Tap to see the answer" button at the closed card's foot; VoiceOver Show/Hide answer actions; Space/Return with a keyboard | Button; Space key | 1 | built |
| Q-61 | Key points + "Watch out:" trap with amber icon | src/components/questions/KeyPoints.tsx:1-35 | Bulleted list after reveal | Same | 1 | planned |
| Q-62 | "Your note" under answer once revealed | src/components/questions/QuestionDetail.tsx:326-333 | Note block | Same | 1 | built |
| Q-63 | "Full answer" chip expands Ideal answer, per question | src/components/questions/QuestionDetail.tsx:334-366 | The web's "Full answer" chip expands the Ideal answer | Same | 1 | built |
| Q-64 | "N wordings" chip on card | src/components/questions/QuestionDetail.tsx:342-374 | The web's "N wordings" chip expands the other wordings | Same | 1 | built |
| Q-65 | Card marks (crown, star, triangle, 44px, exclusive) | src/components/questions/QuestionDetail.tsx:403-443 | The card's icon row: Mastered, Star, Weak (54 pt, the web's marks, toggle trait), with haptic; a pull up past the card's end and VoiceOver's Star action also star | Same buttons on the card's action row; key commands as an extra | 1 | built |
| Q-66 | Ask Coach button opens drill (hides answer; focuses message box if open) | src/components/questions/QuestionDetail.tsx:171-182,444-457 | The Coach mark on the card → the AI Coach chat with the question attached, with Back to the question | Opens inspector drill | 2 | built |
| Q-67 | More (…) menu: note, Add to set, Report a problem (bank) / Edit, Delete (own) | src/components/questions/QuestionDetail.tsx:739-794 | "…" on the card, the web's own menu: Add note, Add to set…, Report a problem; own questions: Edit question, Delete question | The web's … button on the card's action row opening its menu; context menu as an extra | 1 | built |
| Q-68 | Note dialog ("Your note on ACC-5", ≤2000, Delete note; empty removes) | src/components/questions/QuestionDetail.tsx:796-860 | Sheet with TextEditor | Same | 1 | built |
| Q-69 | Back / N of M / Next (names include target; disabled at ends; Next primary after reveal; fixed bottom on phone) | src/components/questions/QuestionDetail.tsx:462-489 | Swipe between peeking cards (view-aligned scroll view, bounce and a note at either end; a one-time nudge and "Swipe for more questions" until the first swipe); "n of N" and the list in the bar's title, whose menu has Previous and Next question; VoiceOver Back/Next actions and three-finger swipe | Back / N of M / Next at the card's foot (Back left, Next right) | 1 | built |
| Q-70 | Card side edges step back/next (pointer only) | src/components/questions/QuestionDetail.tsx:490-515 | Horizontal swipe between questions (the deck) | The web's card edges (32 pt strips, shown on pointer hover); trackpad swipe as an extra | 1 | built |
| Q-71 | Keys: ←/→ step, Space/Enter reveal, Esc closes Coach; suspended while typing, menus, Contents | src/components/questions/QuestionDetail.tsx:206-226 | Hardware keyboard only (← → step, Space/Return reveal) | `.keyboardShortcut` + menu commands | 1 | built |
| Q-72 | Shortcuts popover (hidden <640px) | src/components/questions/QuestionDetail.tsx:862-914 | n/a (no hardware keyboard by default) | iPad ⌘-hold HUD; Mac menu items list keys | 1 | built |
| Q-73 | Which list Back/Next/Contents walk (set, Mine, Your list, topic; open question stays) | src/components/questions/QuestionBank.tsx:441-517 | Same stepping model | Same | 1 | planned |
| Q-74 | ?drill=1 opens with drill in chat mode, never voice | src/components/questions/QuestionBank.tsx:477; src/components/questions/QuestionDetail.tsx:98-130 | Deep link opens drill (chat) | Same | 2 | built |
| Q-75 | "Covered in study session(s)" links (off: SHOW_SESSIONS=false) | src/components/questions/QuestionDetail.tsx:79-81,518-535 | Kept off, as on web | Same | 4 | built |
| Q-76 | Report a problem dialog (reason radios, Note ≤500, Send/"Sending...") | src/components/questions/ReportProblem.tsx:96-204 | Sheet from the card's "…" menu; the reasons are system checkmark rows (inline Picker) | Same on iPad; Mac: the reasons are a system radio group | 1 | planned |
| Q-77 | Report sent: "Report sent. Thanks for flagging ACC-3." + Done (also on duplicate) | src/components/questions/ReportProblem.tsx:77-82,109-123 | Success state in sheet | Same | 1 | planned |
| Q-78 | Report failures (unavailable, 429, 400/422, network/15s) never shown as success | src/components/questions/ReportProblem.tsx:37-94 | Inline alert in sheet | Same | 1 | planned |
| Q-79 | Report idempotency key + per-install pseudonym | src/components/questions/ReportProblem.tsx:23-35,101-134 | Same headers; pseudonym in AppStorage | Same | 1 | planned |
| Q-80 | Paper LBO card (title, New case, timer, difficulty, brief, MOIC/IRR, check/show, solution) | src/components/questions/PaperLbo.tsx:45-497 | Questions › Paper LBO scope | Same | 1 | planned |
| Q-81 | Paper LBO levels Foundation/Standard/Advanced (seeded cases; switch starts new case) | src/components/questions/PaperLbo.tsx:209-234; src/lib/paperLbo.ts:154-250 | The web's Level pill switch (sliding Bankers' Green Soft pill) + blurb | Same | 1 | planned |
| Q-82 | Case brief (EBITDA, multiples, debt, fees, hold, repayment, growth/flat) | src/components/questions/PaperLbo.tsx:273-294 | Tinted brief block | Same | 1 | planned |
| Q-83 | MOIC/IRR fields (decimal pad; "2.5x", "15%", ".5"; errors focus first bad field) | src/components/questions/PaperLbo.tsx:296-322,505-552 | Decimal-pad TextFields with suffix | Same | 1 | planned |
| Q-84 | "Assumptions & scoring" disclosure (±0.10x, ±1 pt) | src/components/questions/PaperLbo.tsx:323-336 | DisclosureGroup | Same | 1 | planned |
| Q-85 | Check answer (grades, stops timer) vs Show solution ("viewed, unscored") | src/components/questions/PaperLbo.tsx:126-138,337-365 | Two buttons; focus to solution | Same | 1 | planned |
| Q-86 | Solution & grade (Within range / Review…; unreadable saved estimates alert) | src/components/questions/PaperLbo.tsx:366-392,554-577 | Solution block | Same | 1 | planned |
| Q-87 | "Show calculations" step-by-step workings | src/components/questions/PaperLbo.tsx:393-482,579-620 | DisclosureGroup | Same | 1 | planned |
| Q-88 | Sensitivity grid 3×3 (exit multiple × debt repaid; base marked; "Outside this model"; Reset) | src/components/questions/PaperLbo.tsx:622-726 | Grid in horizontal ScrollView | Same | 1 | planned |
| Q-89 | Next/New case; "Replace your estimates…?" Keep working / Replace | src/components/questions/PaperLbo.tsx:112-125,244-271 | The system confirmation dialog from New case or the level: Replace (destructive), Keep working (cancel and default action; refocuses the control that asked) | Same; a popover from the control on iPad | 1 | built |
| Q-90 | Practice timer (Start/Pause/Resume; pauses on blur/hidden; stops on solve) | src/components/questions/PaperLbo.tsx:155-205 | TimelineView; pauses on scenePhase change | Same | 1 | planned |
| Q-91 | Paper LBO persistence + cross-tab sync; invalid save → first Standard case | src/components/questions/PaperLbo.tsx:64-76,236-243; src/lib/paperLbo.ts:291-351 | Saved draft; shared across windows | Same | 1 | planned |
| Q-92 | Paper LBO save failed alert ("…couldn't be saved on this device…") | src/components/questions/PaperLbo.tsx:64-76 | Inline alert | Same | 1 | planned |
| Q-93 | Phone toolbar layout (full-width search, wrap, Filters opens from left, touch targets) | src/components/questions/QuestionBank.tsx:741-751 | Search in nav bar; Filters button; chip row | n/a | 1 | built |
| Q-94 | View tabs' underline slides to the selected tab | src/components/questions/QuestionBank.tsx:121-124,600-606 | The web's tab underline slides to the selected tab; none under Reduce Motion | Same | 1 | built |
| Q-95 | Any filter, search, sort or topic change returns the list to its first page (top), replacing the history entry | src/components/questions/QuestionBank.tsx:125-132 | List scrolls to top on a filter change; no push | Same | 1 | built |
| Q-96 | A question opened from another topic's search results browses that topic, with the same search and filters | src/components/questions/QuestionBank.tsx:276-294 | Same stepping model | Same | 1 | built |
| Q-97 | Empty message names what emptied it (your list or topic, the search, each filter on); Clear filters keeps the search | src/components/questions/QuestionBank.tsx:530-575 | The web's empty text built the same way | Same | 1 | built |
| Q-98 | Key points editor: Backspace on an empty bullet removes it; left with only empty bullets, the placeholder returns | src/components/questions/MyQuestionDialog.tsx:74-89,157-163 | Deleting an empty point field removes it | Same | 1 | built |
| Q-99 | Meta icons: tier (red flame always, blue loop usually, dashed circle sometimes), difficulty as three rising bars in level colors, score dot (hollow when not drilled, then red, amber, green), pen for "Yours" | src/components/questions/MetaIcons.tsx:64-114,186-253 | Shared/Design icon set (SF Symbols where they fit) | Same | 1 | built |
| Q-100 | Mark icons: crown and star fill in when on, the triangle stays an outline; a pressed mark grows a little; tooltips "Mark as …" / "Unmark …", "Star" / "Unstar" | src/components/questions/MetaIcons.tsx:116-185; src/components/questions/QuestionRow.tsx:130-171 | Filled symbol variants; scale on press (none under Reduce Motion); accessibility labels | Same; `.help()` | 1 | built |
| Q-101 | Ideal answer shown one paragraph per line of the data, with space between | src/components/questions/AnswerText.tsx:1-15 | Answer text view splits paragraphs | Same | 1 | planned |
| Q-102 | All topics in the bank: an All choice first in the topic tabs (with its count) lists every topic under its heading; the question page steps through them all | src/components/questions/QuestionBank.tsx:770-785; src/components/home/ChapterTabs.tsx | First topic choice "All" | Same | 1 | built |
| Q-103 | Row and card meta as icons: tier, difficulty and score ring (hollow, a third, two thirds, filled with a check) with their words as tooltips and VoiceOver labels; the note as an icon; mark toggles Mastered, Starred, Weak at every width | src/components/questions/QuestionRow.tsx; src/components/questions/MetaIcons.tsx | Icons with labels | Same, with tooltips | 1 | built |
| Q-104 | Question page: the crumb drops the section and wraps; difficulty as its icon; last result as its ring and band; Back and Next round chevrons; Shortcuts, Filters and Contents as icons; the Browsing line as glyphs and a count | src/components/questions/QuestionDetail.tsx | Same | Same | 1 | built |
| Q-105 | Sets: a set's meta is the list icon and count (Coach mark when AI-made); "Mock interview" runs the set as a mock from a list; the empty state is its icon | src/components/questions/StudySets.tsx | Same | Same | 1 | built |
| Q-106 | Copy removed: own question's footnote, Paper LBO's Difficulty title and IRR hint, Brain Teasers' intro, blurbs and the Order Up instruction | src/components/questions/MyQuestionDialog.tsx; src/components/questions/PaperLbo.tsx; src/components/teasers/ | Same | Same | 1 | built |

## Drill

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| D-01 | Coach panel docked (≥1024px, non-modal) or full-screen modal; one dialog across resize | src/components/questions/QuestionDetail.tsx:595-600,617-737 | fullScreenCover drill | Docked at the right edge beside the card, full height, non-modal, the web's panel look (card stays usable); full screen in compact width; the page holds the one drill model, so crossing compact and regular keeps the conversation | 2 | built |
| D-02 | Docked panel resize (340px to 60%; arrows, Home/End, reset; remembered) | src/components/questions/QuestionDetail.tsx:601-645,691-733 | n/a | The web's drag handle on the panel's left edge (340 pt to 60%; arrows, Home/End, reset), remembered | 2 | planned |
| D-03 | Header: Coach mark, number, Open in AI Coach (bank only), Close; "Study session" label | src/components/questions/DrillPanel.tsx:556-596 | The web's panel header | The web's panel header (Coach mark, number, Open in AI Coach, Close) | 2 | built |
| D-04 | Opens with a wording picked to avoid last one; rotation remembered | src/components/questions/DrillPanel.tsx:96-104; src/data/progress.ts:773-795 | Logic port | Same | 2 | built |
| D-05 | Start mode remembered (voice default when supported; legacy type/dictate = chat) | src/lib/drillMode.ts:1-27 | `@AppStorage` drill mode | Same | 2 | planned |
| D-06 | Chat answering ("Coach is thinking"; per-question draft; focus on open) | src/components/questions/DrillPanel.tsx:477-483,532-542,671-702 | Bottom composer | Same | 2 | built |
| D-07 | Dictation into message box (send stops; error ends) | src/components/questions/DrillPanel.tsx:126-134,520-531 | Composer mic (on-device speech) | Same | 2 | built |
| D-08 | Voice conversation (orb: speaking/listening/thinking; 2.5s pause or tap orb ends turn; missed; transcript on finish) | src/components/questions/DrillPanel.tsx:390-518; src/components/questions/Orb.tsx:1-41 | Voice view with orb (on-device speech + spoken replies) | Same | 2 | built |
| D-09 | Mute (mic only) and End voice (words to draft, focus box) | src/components/questions/DrillPanel.tsx:428-475 | Voice controls | Same | 2 | built |
| D-10 | Typed answer during voice cuts current line and ends turn | src/components/questions/DrillPanel.tsx:406-427 | Same | Same | 2 | built |
| D-11 | Voice unavailable → chat; "Voice isn't available right now. You can keep typing." | src/lib/drillMode.ts:19; src/components/shared/AIComposer.tsx:350-355 | Dimmed voice button with explanation | Same | 2 | built |
| D-12 | Non-answer: re-ask in new wording, then teach, score capped at 4 | src/components/questions/DrillPanel.tsx:177-196 | Drill engine port | Same | 2 | built |
| D-13 | Fragment nudge: "Give me the full answer from the top" | src/components/questions/DrillPanel.tsx:198-206 | Drill engine port | Same | 2 | built |
| D-14 | One coached retry; at most two scored attempts (app-enforced) | src/components/questions/DrillPanel.tsx:56-72,208-214 | Drill engine port | Same | 2 | built |
| D-15 | Scoring (AI or rules) saved to drill history (feeds Last score, filters, Progress) | src/components/questions/DrillPanel.tsx:148-235 | Gateway `/api/drill` + local fallback | Same | 2 | built |
| D-16 | Score out of 10 from key points (hit/partial/missed; watch-out unscored) | src/data/drill.ts:12-21,70-76 | Logic port + parity test | Same | 2 | planned |
| D-17 | Taught (helped) answers capped at 4; concepts count as missed | src/data/drill.ts:13-18; src/data/focus.ts:56-60 | Logic port | Same | 2 | built |
| D-18 | Verdict thresholds ready ≥85%, almost ≥50%, else needs-work | src/data/drill.ts:104-112 | Logic port | Same | 2 | planned |
| D-19 | Rules scoring fallback (keyword share) + "Scored without AI…" footnote | src/data/drill.ts:23-48; src/components/questions/DrillPanel.tsx:815-820 | Logic port; footnote on result | Same | 2 | built |
| D-20 | AI per-point scoring with trap flag, takeaway; wrong point count rejected | src/data/drill.ts:50-102 | Response validation in APIClient | Same | 2 | planned |
| D-21 | Result card: Score N/10, First try, capped note, What you missed, stronger version (<10), next actions | src/components/questions/DrillPanel.tsx:721-823 | Result card, score counts up, haptic | Same | 2 | built |
| D-22 | Try again ("Sure. From the top: …"; returns to voice if last used) | src/components/questions/DrillPanel.tsx:452-462 | Result action | Same | 2 | built |
| D-23 | Next question from drill (panel stays, same mode; hidden at end) | src/components/questions/QuestionDetail.tsx:571-579 | Result action | Same | 2 | built |
| D-24 | Follow-up chat after result (explain, redirect, handoff, retry request) | src/components/questions/DrillPanel.tsx:236-256,646-661 | Composer stays active | Same | 2 | built |
| D-25 | Study session in place ("Study the concepts" / handoff; conversation saved) | src/components/questions/DrillPanel.tsx:273-388 | Drill switches to study mode in place | Same | 4 | built |
| D-26 | Practice a different question (composer + menu → picker; same list stays open) | src/components/questions/DrillPanel.tsx:689-716 | Composer + menu → picker sheet | Form sheet (the web's centered dialog) | 2 | built |
| D-27 | Late results discarded after reset or own-question delete | src/components/questions/DrillPanel.tsx:152-158,326-367 | Generation guard | Same | 2 | built |
| D-28 | Messages fade in, newest kept in view; no animation on open/return from voice | src/components/questions/DrillPanel.tsx:106-110,544-554 | ScrollViewReader, `defaultScrollAnchor(.bottom)` | Same | 2 | built |
| D-29 | "Open in AI Coach" hands question and answer-shown state to Coach | src/components/questions/DrillPanel.tsx:556-596 | Switches to Coach tab thread | Same | 4 | built |
| D-30 | Try again asks in another of the question's wordings when it has them | src/components/questions/DrillPanel.tsx:638-643 | Wording rotation on retry (D-04 logic) | Same | 2 | built |
| D-31 | A drill that opens talking puts focus on the orb once; voice started from the composer keeps focus on End voice | src/components/questions/DrillPanel.tsx:113-116,601 | AccessibilityFocusState to the orb | Same; keyboard focus too | 2 | built |
| D-32 | Hints: "Get a hint" over the composer (or asking for one) gives the next key point's hint, then "No more hints"; a hinted attempt scores at most 9/10 and is stored `hinted: true` | src/components/questions/DrillPanel.tsx; src/data/drill.ts | Hint pill over the composer | Same | 2 | built |
| D-33 | Asked once before the first drill: "How do you want to answer?" Speak out loud / Type in chat (the default), remembered | src/components/questions/DrillModeAsk.tsx | System alert | Same | 2 | built |
| D-34 | Result card: Needed help / Used a hint cap lines, three icon options (study, next, retry), the rules behind a bulb; Open in AI Coach as its icon | src/components/questions/DrillPanel.tsx | Same | Same | 2 | built |

## AI Coach

Live voice (GPT-Live) rows are phase 4 and outside this session; they wait on plan §8 item 5 (WebRTC dependency or on-device speech plus spoken replies).

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| C-01 | Start screen: "AI Coach" + Coach mark, Chat/Study switch, role picker; tabpanel | src/components/coach/CoachStart.tsx:148-158 | Coach tab root: the "AI Coach" large title, the web's Chat/Study switch at the top of the page, New conversation in the bar; the role is set in Profile and settings (clemente, 2026-10-15) | The bar: title "AI Coach", the Chat/Study switch as its centre item, New conversation trailing; at accessibility sizes or in a narrow window the switch is the page's first row; the role is set in Profile and settings (clemente, 2026-10-15) | 4 | built |
| C-02 | Chat/Study switch (arrows, Home/End, sliding pill) | src/components/coach/CoachSwitch.tsx:5-52 | The system's segmented control (Chat, Study), full width, tinted Bankers' Green, with a selection haptic; arrows from the system | The bar's centre item (in the page at accessibility sizes) | 4 | built |
| C-03 | Remembered tab and session type; Back returns there | src/lib/coachMode.ts:50-79 | `@AppStorage` | Same | 4 | built |
| C-04 | Mode greeting copy (Chat, Study, Mock with role line), crossfade | src/lib/coachMode.ts:14-48 | Greeting header | Same | 4 | built |
| C-05 | Action rows rise in once, then crossfade | src/components/coach/CoachStart.tsx:60-61,161-168 | Same; crossfade under Reduce Motion | Same | 4 | built |
| C-06 | Chat suggestions: Build a prep plan, Quiz a weak area, Run a mock drill | src/components/coach/CoachStart.tsx:140-146,174-187 | Three lines stacked just above the composer, icon then title, as ChatGPT's starters (clemente, 2026-10-16); titles wrap; staying on the composer with the keyboard up | Same | 4 | built |
| C-07 | Chat send opens Coach chat with message + files (Send disabled empty; "Ask Coach") | src/components/coach/CoachStart.tsx:97-116 | Bottom composer → Chat conversation | Same | 4 | built |
| C-08 | Send attached question alone (answerShown passed) | src/components/coach/CoachStart.tsx:105-108 | sendEmpty with attachment | Same | 4 | built |
| C-09 | Attached question + text ("{number} · {question}" then text) | src/components/coach/CoachStart.tsx:109-114 | Same | Same | 4 | built |
| C-10 | + menu: Add files, Attach question (Chat/Study); Browse all interviews (Mock) | src/components/coach/CoachStart.tsx:255-266 | Composer + Menu | Same | 4 | built |
| C-11 | Add text files (≤3, .txt/.md/.csv/.json ≤12 KB; hidden in Mock) | src/lib/coachBridge.ts:18-56 | `.fileImporter`, file chips | Same; drag and drop | 4 | planned |
| C-12 | File/limit notices (too many, type/size, unreadable, over 8,000 chars; cleared on edit) | src/lib/coachBridge.ts:27-56 | Composer status line | Same | 4 | planned |
| C-13 | Attach question popover (rises from composer; Escape/outside closes; focus to +) | src/components/session/QuestionPicker.tsx:46-102 | Sheet with detents | Popover | 4 | built |
| C-14 | Question chooser: search, Topic, Difficulty; first 50; live count; never the answer | src/components/session/QuestionPicker.tsx:104-205 | The web's chooser: search field, Topic and Difficulty selects, question rows | Same | 4 | built |
| C-15 | Chooser empty: no search match / no filter match | src/components/session/QuestionPicker.tsx:197-201 | Empty messages | Same | 4 | built |
| C-16 | Attached question chip (Show/Hide answer, Full answer/Key points, remove; marks shown) | src/components/session/QuestionPicker.tsx:207-304 | Chip above field | Same | 4 | built |
| C-17 | Disclaimer "AI Coach can make mistakes. Double-check important answers." | src/components/coach/CoachStart.tsx:320-322 | Footnote under composer | Same | 4 | built |
| C-18 | Dictation on start screen (transcript to draft; errors) | src/components/coach/CoachStart.tsx:80,229,248-254 | Composer mic | Same | 4 | built |
| C-19 | Chat voice in place: orb + "Voice transcript"; tab switch ends voice | src/components/coach/CoachStart.tsx:62-74,212-224 | Voice opens a new chat; orb above the composer, turns saved as messages (web-fixes.md, AI Coach, voice) | Same | 4 | built |
| C-20 | Voice controls Mute/End + status ("About 2 minutes left…") | src/components/coach/CoachStart.tsx:236-241 | Composer voice controls: Mute, Brand End, status line | Same | 4 | built |
| C-21 | Voice not set up: "Voice isn't set up on this server." typing continues | src/components/coach/CoachStart.tsx:238-239 | Status line | Same | 4 | planned |
| C-22 | Session type picker (Chat, Study, Mock interview; keyboard) | src/components/coach/ModePicker.tsx:11-153 | The web's session type pill on the composer (18 pt icon, name, chevron; the icon alone at accessibility sizes) opening a menu of Study and Mock interview, shown only on Study and Mock; no Chat, unlike the web (clemente, 2026-10-15) | Same | 4 | built |
| C-23 | Picker pill stable width; "Mock" short label | src/components/coach/ModePicker.tsx:86-109 | Fixed-width label | Same | 4 | built |
| C-24 | Jump back in / For you / A good place to start (named for VoiceOver only): three rows, the first of each kind (in progress, a weak spot's session with Target, a new one with Compass; Mock: suggestions with a clock and their length), See all in Brand at the last row's end; a Study search shows the three best matches, or nothing | src/components/coach/SessionLists.tsx:29-139 | Lines stacked just above the composer, as ChatGPT's starters (clemente, 2026-10-16); staying on the composer with the keyboard up | Same | 4 | built |
| C-25 | Study suggestions (icon and title; no concept count) | src/components/coach/SessionLists.tsx:65-79; src/data/forYou.ts:17-51 | Rows | Same | 4 | built |
| C-26 | Mock suggestions ("20 min · Standard") open setup | src/components/coach/SessionLists.tsx:80-91 | Rows | Same | 4 | built |
| C-27 | Study live search while typing ("Matching sessions", ≤4; no match copy; waits while dictating) | src/components/coach/SessionLists.tsx:43-63 | List replaces suggestions | Same | 4 | built |
| C-28 | Jump back in loading skeleton "Loading sessions" | src/components/coach/CoachStart.tsx:190-198 | `.redacted` placeholder | Same | 4 | planned |
| C-29 | Study send opens best match; else Coach answers; empty → "Type a topic…" | src/components/coach/CoachStart.tsx:120-139 | Same | Same | 4 | built |
| C-30 | Study send with files or question → new conversation (?c=new) | src/lib/coachMode.ts:94-107 | Navigation payload | Same | 4 | built |
| C-31 | Study voice: session in voice, else Coach voice in place | src/components/coach/CoachStart.tsx:120-134,242-247 | Same | Same | 4 | planned |
| C-32 | Mock send/voice opens setup with first turn | src/components/coach/CoachStart.tsx:117,246 | Same | Same | 4 | built |
| C-33 | Coach chat (/ask) with breadcrumb; inactive when hidden | src/components/coach/CoachWorkspace.tsx:14-35,87-178 | Native Chat conversation (via `/coach-api/coach`) | Same; separate window on Mac | 4 | planned |
| C-34 | Coach loading skeleton "Loading Coach" | src/components/coach/CoachWorkspace.tsx:95-107 | Loading placeholder | Same | 4 | built |
| C-35 | Coach not connected (15s; Reconnect; local workspace link) | src/components/coach/CoachWorkspace.tsx:56-61,108-160 | Gateway-unreachable state with Retry | Same | 4 | built |
| C-36 | Coach direct-file mode | src/components/coach/CoachWorkspace.tsx:16-20,117-128 | Not applicable (no file mode) | Same | 4 | planned |
| C-37 | Unsent message kept while offline ("Not sent yet…"), sent on reconnect | src/components/coach/CoachWorkspace.tsx:36-55,130-139 | Pending message bubble, auto-send | Same | 4 | built |
| C-38 | Requests to Coach delivered exactly once (ask, question, thread, pin) | src/lib/coachBridge.ts:7-99 | In-process navigation, no resend | Same | 4 | planned |
| C-39 | Theme and role sync to Coach | src/components/coach/CoachWorkspace.tsx:22-35,62-84 | Shared environment | Same | 4 | built |
| C-40 | Coach mock starter routes to Mock setup | src/components/coach/CoachWorkspace.tsx:69-72 | Same | Same | 4 | built |
| C-41 | Coach capabilities: history, memory, draft, import/export, stop/retry, rich responses, data controls | coach/README.md:7-9 | Chat feature set | Same | 4 | planned |
| C-42 | Coach recorder (Cancel restores draft; send while recording) | coach/README.md:11 | Shared composer recorder | Same | 4 | planned |
| C-43 | Coach GPT-Live voice (one session per app; spoken turns saved) | coach/README.md:10 | Voice button (§8 item 5) | Same | 4 | planned |
| C-44 | Coach web search (Brave sources, or says it couldn't look it up) | coach/README.md:25 | Sources list under reply | Same | 4 | planned |
| C-45 | Coach student context (≤3,000 chars; "this question" = attached) | src/lib/coachContext.ts:13-28; src/lib/coachBridge.ts:58-71 | Context builder port | Same | 4 | planned |
| C-46 | How coaching works popover (2 steps) | src/components/home/HowCoachingWorks.tsx:1-84 | Help button → sheet | Popover | 4 | planned |
| C-47 | Build your own session panel (field, disabled arrow) — switched off on web | src/components/home/BuildSessionPanel.tsx:15-102; src/App.tsx:59-63 | Kept off, as on web | Same | 4 | built |
| C-48 | Build session: "This may already be covered" suggestions (off) | src/components/home/BuildSessionPanel.tsx:34,132-161 | Kept off | Same | 4 | planned |
| C-49 | Build session: strong-match confirm (off) | src/components/home/BuildSessionPanel.tsx:36-44,104-131 | Kept off | Same | 4 | planned |
| C-50 | Start session button label/expanded (off) | src/components/home/StartSessionButton.tsx:6-37 | Kept off | Same | 4 | planned |
| C-51 | Role priority line + single-select FilterMenu (not imported by any page) | src/components/home/RolePriority.tsx:1-46; src/components/FilterMenu.tsx:1-108 | Not shown, as on web | Same | 4 | planned |
| C-52 | "Run a mock drill" switches to Study with Mock interview picked and focuses the composer (sends nothing) | src/components/coach/CoachStart.tsx:140-146,186 | Same | Same | 4 | built |
| C-53 | Choosing Chat in the session type picker switches to the Chat tab and focuses the composer | src/components/coach/CoachStart.tsx:306-317; src/components/coach/ModePicker.tsx:8-9,129-133 | Not ported: clemente (2026-10-15) removed Chat from the picker, which is only for Study and Mock; the Chat/Study switch reaches the Chat | Same | 4 | removed (owner) |
| C-54 | With a question attached (Chat or Study), the composer placeholder becomes "Ask about this question" | src/components/coach/CoachStart.tsx:228 | Composer placeholder | Same | 4 | built |
| C-55 | Jump back in row: progress (study) or next step (mock), relative day, said to VoiceOver only; See all opens the study library, or All interviews for Mock with nothing in progress | src/components/coach/SessionLists.tsx:93-111 | Row accessibility value; See all at the last row's end | Same | 4 | built |
| C-56 | Start screen: the greeting is the heading alone (no line under it); the + menu shows names only (details to VoiceOver); the Chat / Study switch has no brand tint | src/lib/coachMode.ts; src/components/coach/CoachStart.tsx; src/components/shared/AIComposer.tsx | Same | Same | 4 | built |

## Study session

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| S-01 | Library page "Study sessions" (breadcrumb, role picker; overview only without search/filter) | src/App.tsx:299-328 | Coach › Study › All sessions | The bar title "Study sessions"; overview only without search or filter; the role is set in Profile and settings (clemente, 2026-10-15) | 4 | built |
| S-02 | Library overview loading skeleton | src/App.tsx:311-326 | Placeholder | Same | 4 | planned |
| S-03 | In progress (kind icon, title, next step, meter, day; 3 then Show all; hidden when empty), For you (lesson icon and title), Finished (kind icon, title, shaky count, score and day, arrow; the whole row opens it) | src/components/coach/SessionLists.tsx:123-200 | Section | Same | 4 | built |
| S-04 | Pick up empty: "Sessions you start show up here." | src/components/coach/SessionLists.tsx:123-200 | Empty row | Same | 4 | built |
| S-05 | For you (≤4 cards) / empty "Nothing to suggest right now." | src/components/coach/SessionLists.tsx:130-148,201-207 | Section | Same | 4 | built |
| S-06 | Finished (study and mocks; Open / Review N shaky / See feedback) | src/components/coach/SessionLists.tsx:208-228 | Section | Same | 4 | built |
| S-07 | Finished empty: "Sessions you finish show up here." | src/components/coach/SessionLists.tsx:208-228 | Empty row | Same | 4 | built |
| S-08 | Session status derivation | src/data/sessionStatus.ts:6-44 | Logic port | Same | 4 | built |
| S-09 | All sessions search (?q=), current topic first | src/App.tsx:98-99,330-333 | `.searchable` | The web's search box | 4 | built |
| S-10 | Topic tabs with counts (?topic=, default Accounting) | src/App.tsx:93-94,334-341 | The web's phone "Topic" select with counts | Topic chips | 4 | built |
| S-11 | Status filter (In progress, Not started, Done; chip; legacy ?show=) | src/App.tsx:109-116,342-371 | Filter menu + chip | Same | 4 | built |
| S-12 | Section cards ("X of Y complete"; duotone icons; status shapes; 1–2 columns) | src/components/home/CurriculumSections.tsx:92-220 | Sectioned list | Grid of 2 columns | 4 | built |
| S-13 | Search results across topics, and the library's All choice (opens on All) | src/components/home/CurriculumSections.tsx:22-90 | Sectioned results | Same | 4 | built |
| S-14 | Empty: "No sessions here match that filter." / "No session covers "q" yet." | src/components/home/CurriculumSections.tsx:112-125 | The web's centered empty line | Same | 4 | built |
| S-15 | Session route params (focus, from, c, new, m); each open fresh | src/App.tsx:95-107,131-138 | Navigation value | Same | 4 | built |
| S-16 | Breadcrumb "AI Coach / Study / {title}"; Back to Study tab | src/components/session/SessionView.tsx:459-461 | Nav bar | Same: the system bar | 4 | built |
| S-17 | Tutor opening (AI): typing mark only until opening lands | src/components/session/SessionView.tsx:65-68,158-172,342-362 | Transcript with typing indicator; a failed opening shows the Chat's failed-reply row with Retry response, not the web's scripted opener (differs from the web by owner decision 28) | Same | 4 | built |
| S-18 | Scripted fallback when AI unavailable (seeded opener, 4 canned replies) | src/data/sessions.ts:31-45,106-146 | Not ported, differs from the web by owner decision 28: when the Coach doesn't answer the Chat's readiness check (no gateway, or the gateway down) the session shows the Chat's not-connected state (Coach mark, "Coach is not connected", the Chat's copy, the start screen's held message, Reconnect) and sends and saves nothing (no progress or conversation, so no In progress status, Search or Recent entry); connected, a failed tutor reply shows the Chat's failed-reply row with Retry response | Same | 4 | built |
| S-19 | Focus Areas start (concept first; added if outside syllabus) | src/components/session/SessionView.tsx:93-100,144-152 | Same | Same | 4 | built |
| S-20 | From a drill (last score + takeaway; always new conversation) | src/components/session/SessionView.tsx:110-113,226-252 | Same | Same | 4 | built |
| S-21 | Concept quick checks saved (understood/shaky; nudge to move on) | src/components/session/SessionView.tsx:254-301 | Same | Same | 4 | built |
| S-22 | Concept standing sent to tutor (not drilled / solid / needs work) | src/data/focus.ts:98-123 | Logic port | Same | 4 | built |
| S-23 | Saved conversations and resume (saved once student speaks; latest unfinished resumes) | src/components/session/SessionView.tsx:56-60,108-133,303-340 | Conversation saved in ProgressStore (the web's JSON file) | Same | 4 | built |
| S-24 | Open at a message from search (centered, highlighted until reply) | src/components/session/SessionView.tsx:84-86,214-224 | ScrollViewReader to message | Same | 4 | built |
| S-25 | Transcript (left/right; fade in; live region; exact text, no markup run) | src/components/session/SessionView.tsx:464-509 | Message list | Same | 4 | built |
| S-26 | Composer "Your response" / "Answer in your own words"; fixed "Study" mode label | src/components/session/SessionView.tsx:511-568 | Shared composer | Same | 4 | built |
| S-27 | Draft per conversation (survives navigation) | src/lib/composerDraft.ts:1-31 | Persisted draft (survives app kill) | Same | 4 | planned |
| S-28 | Session + menu (Add files, Attach question; tutored only) | src/components/session/SessionView.tsx:541-545 | Composer + Menu | Same | 4 | built |
| S-29 | "Attach a question" picker (session questions first; full screen ≤700px) | src/components/session/QuestionPicker.tsx:29-44,104-125 | Sheet | Popover/sheet | 4 | built |
| S-30 | Attached question goes with one turn only | src/components/session/SessionView.tsx:386-393,414-421 | Same | Same | 4 | built |
| S-31 | Files go with one turn; transcript keeps "Attached: names" only | src/components/session/SessionView.tsx:386-393,408-421 | Same | Same | 4 | built |
| S-32 | Handoff from start screen sent as opening turn, consumed once | src/components/session/SessionView.tsx:119-129,321-327 | Same | Same | 4 | built |
| S-33 | Session voice (GPT-Live; auto-start from handoff once) | src/components/session/SessionView.tsx:69-70,185,191-202 | Voice view (§8 item 5) | Same | 4 | planned |
| S-34 | Session dictation (editing stops it; errors) | src/components/session/SessionView.tsx:516-531 | Composer mic | Same | 4 | built |
| S-35 | "In this session" rail (meter; "N of M understood · K shaky", "Shaky, we'll come back to it" and "Started … · N conversations" said to VoiceOver only; marks; current highlighted) | src/components/session/SessionRail.tsx:95-162,205-249 | Concept sheet (S-37) | The inspector's trailing column (320 pt, the web's rail), shown on open | 4 | built |
| S-36 | Rail conversations list + New conversation (after student spoke) | src/components/session/SessionRail.tsx:163-199 | In concept sheet | In the rail | 4 | built |
| S-37 | Concept sheet "Concept X of Y" (bottom sheet on phones) | src/components/session/SessionRail.tsx:35-90 | Toolbar button → the inspector as a sheet with detents | Toolbar button at every width, showing and hiding the inspector column | 4 | built |
| S-38 | Rail only for tutored lessons | src/components/session/SessionView.tsx:100,444-456 | Same | Same | 4 | built |
| S-39 | Reliability: abort on leave, reset wins, double submit sends one | src/components/session/SessionView.tsx:171-177,364-406 | Task cancellation + guards | Same | 4 | built |
| S-40 | Custom session build steps and plan (dormant; switched off) | src/components/session/SessionView.tsx:583-668; src/App.tsx:59-63 | Kept off, as on web | Same | 4 | built |
| S-41 | In voice, a turn with an attached question or files goes to the tutor in writing, not through voice | src/components/session/SessionView.tsx:418-420 | Same | Same | 4 | planned |
| S-42 | New conversation keeps how each concept stands (saved apart from the conversations) | src/components/session/SessionView.tsx:437-441; src/components/session/SessionRail.tsx:17 | Same | Same | 4 | built |
| S-43 | The tutor is told whether an attached question's answer was ever shown | src/components/session/SessionView.tsx:283-288; src/lib/coachMode.ts:94-96 | Same flag in the request | Same | 4 | built |
| S-44 | Concept marks: understood (filled check), shaky (half-filled), current (ring with a dot), not started (ring), each named; the current highlight slides on as the tutor moves; a change crossfades | src/components/session/SessionRail.tsx:108,137,205-249 | Symbols with accessibility labels; animated selection | Same | 4 | built |
| S-45 | A tutor going in circles on one concept is told to move on (replies counted per concept) | src/components/session/SessionView.tsx:133-136 | Logic port | Same | 4 | built |
| S-46 | The first save puts the conversation's id in the URL, so a reload reopens that conversation | src/components/session/SessionView.tsx:303-305 | Conversation id in the restorable navigation path | Same | 4 | built |
| S-47 | Library search matches a session's title or intro, or every session in a section whose name matches; sections keep their color while searching; the Status filter applies to results | src/components/home/CurriculumSections.tsx:22-42 | Logic port | Same | 4 | built |

## Mock interview

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| M-01 | All interviews page (suggested first, then catalog) | src/components/mock/MockHome.tsx:11-59 | Coach › Mock › All interviews | The bar title "All interviews"; the role is set in Profile and settings (clemente, 2026-10-15) | 4 | built |
| M-02 | Loading skeleton "Loading interviews" | src/App.tsx:279-290 | Placeholder | Same | 4 | planned |
| M-03 | Find an interview search | src/components/mock/MockHome.tsx:18-21,32-55 | The web's in-page "Find an interview" box | The web's "Find an interview" search box | 4 | built |
| M-04 | No results: "No interviews match "q". Try a topic or interview type." | src/components/mock/MockHome.tsx:32-55 | The web's line under the list | Same | 4 | built |
| M-05 | Interview row (title, detail, time · difficulty) opens prefilled setup | src/components/mock/MockHome.tsx:61-74 | Row | Same | 4 | built |
| M-06 | Personalized suggestions (weak areas, tune-up, starred ≤40, untried always-asked) | src/components/mock/suggestions.ts:22-114 | Logic port | Same | 4 | built |
| M-07 | Role catalog (six roles; formats with presets) | src/data/mockCatalog.ts:4-334 | Bundled data | Same | 4 | built |
| M-08 | Setup routes (new, ?start, legacy ?source) | src/components/mock/MockInterviews.tsx:9-54 | Navigation values | Same | 4 | built |
| M-09 | Unfinished setup kept while elsewhere (draft, open card; shortcuts off while hidden) | src/components/mock/MockInterviews.tsx:21-34 | State retained in Coach tab | Same | 4 | built |
| M-10 | Coordinator opening for custom setup | src/components/mock/MockCoordinator.tsx:160-189 | Setup screen | Same | 4 | built |
| M-11 | Suggested interview goes straight to "Ready to begin?" | src/components/mock/MockCoordinator.tsx:106,121-133 | Same | Same | 4 | built |
| M-12 | Question card (numbered or multi-select, tags, disabled reasons, Something else, Skip, Done) | src/components/mock/QuestionCard.tsx:6-208 | Card docked above composer | Same | 4 | built |
| M-13 | Card keys: ↑/↓ wrap, Enter, 1–9 | src/components/mock/QuestionCard.tsx:56-87 | Hardware keyboard only | `.keyboardShortcut` | 4 | built |
| M-14 | Card busy (dimmed, inert) | src/components/mock/QuestionCard.tsx:89-98 | Disabled + progress | Same | 4 | built |
| M-15 | Setup steps: mix, topics, difficulty, confirm, adjust, role, length, source | src/components/mock/MockCoordinator.tsx:41-104,509-562; src/data/mock.ts:58-107 | Card per step | Same | 4 | built |
| M-16 | Empty source disabled with reason | src/data/mock.ts:86-107 | Disabled option + reason | Same | 4 | built |
| M-17 | Skip takes the default ("Skipped: …") | src/components/mock/MockCoordinator.tsx:348-364 | Skip button | Same | 4 | built |
| M-18 | Confirmation sentence + top-up note + held-feedback line | src/components/mock/MockCoordinator.tsx:108-119; src/data/mock.ts:261-282 | Coordinator message | Same | 4 | built |
| M-19 | Setup thread (answered questions as small cards) | src/components/mock/MockCoordinator.tsx:667-698 | Transcript | Same | 4 | built |
| M-20 | Type instead / Show choices swap on phones | src/components/mock/MockCoordinator.tsx:583-641 | Toggle between card and composer: the card's "Something else" opens the composer, "Show choices" in its + menu (or sending) brings the card back | n/a (both shown) | 4 | built |
| M-21 | Free-text setup via AI coordinator; start directly when decided | src/components/mock/MockCoordinator.tsx:371-477 | Composer → `/api/interview` coordinator | Same | 4 | built |
| M-22 | Coordinator fallback "I couldn't follow that…" | src/components/mock/MockCoordinator.tsx:411-415 | Message + same card | Same | 4 | built |
| M-23 | Typing indicator "Setting up your {role} interview" | src/components/mock/MockCoordinator.tsx:607 | Typing indicator | Same | 4 | built |
| M-24 | Coordinator composer ("Describe the mock you want"; + Adjust interview setup) | src/components/mock/MockCoordinator.tsx:642-661 | Shared composer | Same | 4 | built |
| M-25 | Interview-only role (doesn't change app role) | src/components/mock/MockCoordinator.tsx:38-39,160 | Same | Same | 4 | built |
| M-26 | Start interview (saved; replaces route; focus answer box) | src/components/mock/MockCoordinator.tsx:287-294 | Start replaces the setup with the runner, pushed in the AI Coach tab (the web's navigate(replace: true)); focus answer box | Runner page in the workspace (web's breadcrumb), replacing setup | 4 | built |
| M-27 | First message from start screen sent on open | src/components/mock/MockCoordinator.tsx:479-487 | Same | Same | 4 | built |
| M-28 | Setup voice (browser speech; once from start screen) | src/components/mock/MockCoordinator.tsx:202-210,488-497 | On-device speech + spoken replies | Same | 4 | built |
| M-29 | Setup pause keeps dictation as draft | src/components/mock/MockCoordinator.tsx:215-226 | Same | Same | 4 | built |
| M-30 | Setup scroll management (card brought into view) | src/components/mock/MockCoordinator.tsx:227-243 | ScrollViewReader | Same | 4 | built |
| M-31 | Setup race safety (reset; resolved while away) | src/components/mock/MockCoordinator.tsx:191-196,410,467 | Generation guard | Same | 4 | built |
| M-32 | Breadcrumb AI Coach / Study / Mock / page; Back to Study with Mock | src/components/shared/Breadcrumb.tsx:5-88 | Nav bar | Same: the system bar (Back with long-press history, the page as title and the round counter as subtitle; no Mock chip) | 4 | built |
| M-33 | Missing interview: "This mock interview isn't here." | src/components/mock/InterviewRunner.tsx:60-64 | The web's muted line | Same | 4 | built |
| M-34 | Runner header: Round X of Y, N of total, End (disabled while busy) | src/components/mock/InterviewRunner.tsx:289-312 | Nav bar: the setup line as title, "Round X of Y · N of total" as its second line, End as the bar's action (disabled while busy) | Same; on the Mac the counter is the window subtitle | 4 | built |
| M-35 | Interviewer opening and question flow (tier weighting, difficulty, behavioral slots) | src/data/mock.ts:150-225,284-342 | Logic port | Same | 4 | built |
| M-36 | No scores, hints or coaching while running | src/components/mock/InterviewRunner.tsx:41-44 | Same | Same | 4 | built |
| M-37 | Answer scoring (AI, rules fallback), saved as drill; interviewer reply | src/components/mock/InterviewRunner.tsx:175-262; src/lib/interviewAI.ts:11-40 | Same | Same | 4 | built |
| M-38 | Follow-up questions (Advanced / Adaptive hard; score only rises) | src/components/mock/InterviewRunner.tsx:193-251 | Same | Same | 4 | built |
| M-39 | Adaptive difficulty (≥8 up, ≤4 down) | src/data/mock.ts:169-187 | Logic port | Same | 4 | built |
| M-40 | Show/Hide interview setup disclosure (round one) | src/components/mock/InterviewRunner.tsx:333-345 | DisclosureGroup | Same | 4 | built |
| M-41 | "Interviewer is thinking" indicator | src/components/mock/InterviewRunner.tsx:98-102,363 | Typing indicator | Same | 4 | built |
| M-42 | Runner composer "Your answer" (dictation, no + actions, draft per interview) | src/components/mock/InterviewRunner.tsx:80,366-404 | Shared composer | Same | 4 | built |
| M-43 | Interview voice (GPT-Live; question said first) | src/components/mock/InterviewRunner.tsx:46-49,85-97 | Voice view (§8 item 5) | Same | 4 | planned |
| M-44 | Interview voice not set up message | src/components/mock/MockActivity.test.tsx:129-150 | Status line | Same | 4 | planned |
| M-45 | Pause when inactive (voice ends, draft kept, no focus theft) | src/components/mock/InterviewRunner.tsx:111-131 | scenePhase / tab change handling | Same | 4 | built |
| M-46 | Superday round break (round average, next interviewer, Start round / End here) | src/components/mock/InterviewRunner.tsx:411-464 | Interstitial view | Same | 4 | built |
| M-47 | End early → summary | src/components/mock/InterviewRunner.tsx:276-287 | End button, no confirm (as on the web) → summary | Same | 4 | built |
| M-48 | Interview race safety (reset/replace beats in-flight score) | src/components/mock/InterviewRunner.tsx:138-140,161-186 | Generation guard | Same | 4 | built |
| M-49 | Results: "Mock interview results", average, per-round breakdown | src/components/mock/InterviewRunner.tsx:466-495 | Results view | Same | 4 | built |
| M-50 | AI summary (overall, went well, work on) or scores only | src/components/mock/InterviewRunner.tsx:496-509 | Results sections | Same | 4 | built |
| M-51 | No answers: "No questions were answered." | src/components/mock/InterviewRunner.tsx:556-567 | Empty results | Same | 4 | built |
| M-52 | Each question review (score, takeaway; opens question) | src/components/mock/InterviewRunner.tsx:511-545 | Rows → Questions tab | Same | 4 | built |
| M-53 | New mock interview button | src/components/mock/InterviewRunner.tsx:546-551 | Results action | Same | 4 | built |
| M-54 | Mock activity in session lists (in progress / finished; titles) | src/data/sessionItems.ts:60-82 | Same lists | Same | 4 | built |
| M-55 | Mock from a list: `/mock-interviews/new?name=&q=` (and a set's "Mock interview") opens the setup on its confirmation with exactly those questions, stored as `setup.list` | src/components/mock/MockCoordinator.tsx; src/data/mock.ts | Same | Same | 4 | built |
| M-56 | Setup copy: "Feedback comes at the end."; no difficulty recommendation line; What to practice with no details; sources show "(n)"; a suggestion opens with one sentence; a fresh setup opens on its question alone | src/components/mock/MockCoordinator.tsx:53-140,200-210 | Same | Same | 4 | built |
| M-57 | Setup card: option numbers and ↵ only with a keyboard or pointer (always on the Mac); an unchecked box is an outline | src/components/mock/QuestionCard.tsx:130-165 | Same | Same | 4 | built |
| M-58 | All interviews card: title, a clock and its length (and question count for a format), the band ring once tried, and the pass in words (Passed in Progress green); no detail, no arrow | src/components/mock/MockHome.tsx:60-114 | Same | Same | 4 | built |

## Search

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| SR-01 | Open search (⌘K toggle, even over modals; sidebar Search) | src/App.tsx:119-130,173-193; src/components/shared/Modal.tsx:46-48 | Search tab (role `.search`); ⌘K with keyboard | Sidebar Search + ⌘K (Mac menu command) | 1 | built |
| SR-02 | Questions searchable from Search (native merge of list search into Search) | src/data/questions.ts:27-36; src/components/shared/ListSearch.tsx:1-38 | Search tab "Questions" section | Same | 1 | planned |
| SR-03 | Recent (empty query): 8 latest sessions, mocks, chats | src/components/search/SearchDialog.tsx:111-136 | Search tab suggestions; the two newest also on Home under Recent, with See all | Same | 4 | built |
| SR-04 | Grouped results (Study sessions, Mock interviews, Chats) with counts; empty groups hidden | src/components/search/SearchDialog.tsx:71-110,223-240 | Sectioned results | Same | 4 | built |
| SR-05 | Session title and conversation-message matches (opens at message) | src/data/historySearch.ts:84-115; src/App.tsx:131-138 | Row → session at message | Same | 4 | built |
| SR-06 | Mock transcript matches (opens mock) | src/data/historySearch.ts:117-146 | Row → mock | Same | 4 | built |
| SR-07 | Coach chat title matches (opens thread) | src/data/historySearch.ts:148-154 | Row → chat | Same | 4 | built |
| SR-08 | Match rules (phrase or all words), 48-char snippets, every word highlighted | src/data/historySearch.ts:61-82; src/components/search/SearchDialog.tsx:326-347 | AttributedString highlights | Same | 4 | built |
| SR-09 | Keyboard/pointer nav (arrows wrap, Home/End, Enter, Esc; combobox) | src/components/search/SearchDialog.tsx:138-187,241-256 | n/a (touch list) | A system selection list: Tab from the search field, then the arrow keys, Home and End move the selection (no wrap, the system's), Return opens it (a double click on the Mac, a tap on iPad); Return in the field opens the first row | 4 | built |
| SR-10 | Nothing yet: "Nothing to search yet" | src/components/search/SearchDialog.tsx:205-215 | The web's centered empty text | Same | 4 | built |
| SR-11 | No matches: "No matches for "q"" + hint | src/components/search/SearchDialog.tsx:205-215 | The web's centered empty text with its hint | Same | 4 | built |
| SR-12 | Result count announced | src/components/search/SearchDialog.tsx:202-204 | VoiceOver announcement | Same | 4 | built |
| SR-13 | Phone/touch layout (44px Close; hints and meta hidden; height cap) | src/components/search/SearchDialog.tsx:149-200,267-309 | Full Search tab (no palette chrome) | No palette: the sidebar's Search row shows the list in the detail column under the system search field in the toolbar; rows show the topic or role (web-fixes) | 4 | built |
| SR-14 | Result dates (Today, Yesterday, Oct 6, year if not this year) | src/components/search/SearchDialog.tsx:349-361 | Relative date formatter | Same | 4 | built |
| SR-15 | Search from phone menu (closes menu first; focus back on close) | src/components/sidebar/Sidebar.test.tsx:86-128 | Search tab (no menu) | n/a | 1 | planned |
| SR-16 | Result row: kind icon, title, topic (study) or role (mock), date; the matching snippet under it | src/components/search/SearchDialog.tsx:63-136,255-284 | Row with subtitle and snippet | Same | 4 | built |
| SR-17 | Footer key hints (↑ ↓ navigate, ↵ open, esc close), hidden on phones and touch screens | src/components/search/SearchDialog.tsx:293-310 | n/a | n/a: the Mac's menus show the shortcuts, and the list's keys are the system's (SR-09) | 4 | built |

## Settings & data

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| SD-01 | Profile button (initials, name, role; "profile and settings") | src/components/sidebar/ProfileMenu.tsx:46-70,176-188 | The initials alone at the trailing edge of every tab root's bar (Home, Questions, AI Coach, Explore), labelled "{name}, {role}: profile and settings", open the profile sheet | The initials in the sidebar's bar: on iPad they open the profile card in a popover (`ProfileBarItem(inSidebar: true)`), its AI connection pushing the Gateway settings inside the card; on the Mac the Settings window, whose first tab is Profile and settings (⌘, too) | 1 | built |
| SD-02 | Identity: the name, or "Student" when skipped (the greeting leaves it out), initials, joined month; no made-up school | src/lib/student.ts:1-31 | The profile sheet's first section | Same | 1 | planned |
| SD-03 | Profile details: Preparing for role · depth, interview line, Joined, school | src/components/sidebar/ProfileMenu.tsx:88-101 | The profile sheet's first section | Same | 1 | planned |
| SD-04 | Role setting (six roles, default Investment Banking; live everywhere; roleChosen) | src/components/sidebar/ProfileMenu.tsx:102-126; src/lib/role.ts:16-69 | The profile sheet's "Preparing for": the six roles as system checkmark rows, the sub line as the section footer; also Home's role card | iPad profile popover: the same rows; Mac: a system radio group (sidebar card, Settings) | 1 | built |
| SD-05 | Depth setting Focused / Comprehensive with descriptions | src/components/sidebar/ProfileMenu.tsx:127-153; src/lib/role.ts:6-14 | The profile sheet's Depth: system checkmark rows with descriptions | iPad: the same rows; Mac: a system radio group | 1 | built |
| SD-06 | Dark theme switch (system default until chosen; no flash) | src/components/sidebar/ProfileMenu.tsx:154-159; src/lib/theme.ts:1-28 | The profile sheet's "Dark theme": the system toggle (system default until chosen) | Profile card: the system toggle | 1 | built |
| SD-07 | Theme crossfade (instant under reduced motion) | src/lib/theme.ts:12-19 | `preferredColorScheme` change with animation | Same | 1 | planned |
| SD-08 | Profile card open/close (focus to checked role; Escape; exit slide) | src/components/sidebar/ProfileMenu.tsx:32-45 | n/a (the profile sheet, SD-09) | The system popover from the sidebar bar's initials (iPad), focus on the checked role; the Settings window (Mac) | 1 | planned |
| SD-09 | Profile full-screen sheet on phones (Close profile) | src/components/sidebar/ProfileMenu.tsx:79-87 | A system sheet at the large detent, "Profile and settings", with the system close button ("Close profile"): the web's sections, then AI connection (Gateway, pushed) and About (the web's two notices) | n/a | 1 | built |
| SD-10 | Role picker on pages (same single setting) | src/components/shared/RolePicker.tsx:1-31 | Not on pages: the one role setting is chosen in Profile and settings (the profile sheet; the profile on iPad, Settings on the Mac) and from Home's role card, clemente 2026-10-15 | Same | 1 | built |
| SD-11 | Name and interview date in settings | src/lib/learner.ts:1-48; src/lib/goals.ts:7-42 | Native only (clemente 2026-10-16; the web changes these in Welcome and Edit goals): Profile and settings › Edit in the bar or a tap on the name (Edit in the Mac card), then a Name field (24 characters) and the interview date (Edit goals' own date field), Cancel and Save; Save needs a name, keeps it as Welcome does and the date as Edit goals does (a new date rebuilds the plan) | Same | 3 | built |
| SD-12 | Progress actions menu (Download backup, Restore…, Reset…) | src/components/report/ProgressMenu.tsx:17-48 | Profile and settings › Your progress (no … on Home, owner 2026-10-21) | Same | 3 | built |
| SD-13 | Download backup JSON (wsp-interview-prep-progress-YYYY-MM-DD.json; kind, v1, savedAt) | src/components/report/ProgressMenu.tsx:20-27; src/data/progress.ts:808-812 | ShareLink / `fileExporter`, same format | Same; Mac save panel | 3 | built |
| SD-14 | Restore file picker (.json; same file again; cancel does nothing) | src/components/report/ProgressMenu.tsx:28-36,49-59 | `fileImporter` | Same | 3 | built |
| SD-15 | "Restore this backup?" with backup date or "an earlier date" | src/components/report/ProgressMenu.tsx:60-70,91-94 | confirmationDialog | Same | 3 | built |
| SD-16 | Restore error "Couldn't restore" (not a backup) | src/components/report/ProgressMenu.tsx:82-86 | Alert with OK | Same | 3 | built |
| SD-17 | Partially corrupt backup keeps valid records | src/data/progress.ts:813-824; src/data/progress.test.ts:53-84 | Same parser | Same | 3 | planned |
| SD-18 | "Reset your progress?" (clears all; beats queued writes and in-flight AI) | src/components/report/ProgressMenu.tsx:71-81; src/data/progress.ts:805-806 | Destructive confirmationDialog | Same | 3 | built |
| SD-19 | Confirm dialog (title, line, Cancel + action, or OK only; focus restore) | src/components/report/ProgressMenu.tsx:98-137 | System alert / confirmationDialog | Same | 3 | built |
| SD-20 | Demo progress menu for reviewers (hidden by VITE_HIDE_DEMO) | src/components/sidebar/DemoMenu.tsx:1-63 | Profile › Demo progress (debug/TestFlight builds only; see Device fit) | Same | 3 | planned |
| SD-21 | Load demo progress (deterministic student; confirm when progress exists) | src/components/sidebar/DemoMenu.tsx:30-76; src/data/demo.ts:14-181 | Same menu | Same | 3 | planned |
| SD-22 | Reset to a fresh start (disabled when nothing saved) | src/components/sidebar/DemoMenu.tsx:77-89 | Same menu | Same | 3 | planned |
| SD-23 | Stored: starred | src/data/progress.ts:35,728-735 | ProgressStore (the web's JSON file) | Same | 1 | planned |
| SD-24 | Stored: tags (mastered/weak) | src/data/progress.ts:36-37,738-746 | ProgressStore (the web's JSON file) | Same | 1 | planned |
| SD-25 | Stored: notes (≤2,000; empty removed; sent to AI as context) | src/data/progress.ts:51-52,826-837 | ProgressStore (the web's JSON file) | Same | 1 | planned |
| SD-26 | Stored: mine (own questions; cross-tab numbering lock; delete cascade) | src/data/progress.ts:79-94,839-904 | ProgressStore (the web's JSON file), single-writer numbering | Same | 1 | planned |
| SD-27 | Stored: sets (name ≤60, ordered unique items, by ai; logged) | src/data/progress.ts:91,906-934 | ProgressStore (the web's JSON file) | Same | 1 | planned |
| SD-28 | Stored: activity log (500 cap; reveal deduped 60s) | src/data/progress.ts:57-77,222-234 | ProgressStore (the web's JSON file) | Same | 1 | planned |
| SD-29 | Stored: drills (verdict, asked wordings, last 6 attempts) | src/data/progress.ts:20-38,771-795 | ProgressStore (the web's JSON file) | Same | 2 | planned |
| SD-30 | Stored: focus (student-added Focus Areas until ready) | src/data/progress.ts:39-40,755-758 | ProgressStore (the web's JSON file) | Same | 3 | planned |
| SD-31 | Stored: placement (role, items, finished, byRules) | src/data/progress.ts:96-105,344-355 | ProgressStore (the web's JSON file) | Same | 3 | planned |
| SD-32 | Stored: plan (weeks, role, date, by; invalid dropped) | src/data/progress.ts:106-115,356-375 | ProgressStore (the web's JSON file) | Same | 3 | planned |
| SD-33 | Stored: sessions concept checks | src/data/progress.ts:41-42,760-769 | ProgressStore (the web's JSON file) | Same | 4 | planned |
| SD-34 | Stored: conversations (origin labels; resumable within a week) | src/data/progress.ts:148-161,939-974 | ProgressStore (the web's JSON file) | Same | 4 | planned |
| SD-35 | Stored: mocks (setup, rounds, scores, summary; legacy values load) | src/data/progress.ts:117-146,976-1000 | ProgressStore (the web's JSON file) | Same | 4 | planned |
| SD-36 | Storage key/versioning (v:1, _sync; legacy migrate; corrupt records dropped) | src/data/progress.ts:176,377-427 | The web's v:1 JSON in ProgressStore, same migrations and drops | Same | 1 | planned |
| SD-37 | Storage blocked/full: memory-only, console warning, no user notice (see U5) | src/data/progress.ts:402-406,531-534 | Save error logged; in-memory state continues | Same | 1 | planned |
| SD-38 | Multi-tab merge rules (Web Locks; deletes/resets win; live updates) | src/data/progress.ts:505-548,550-716 | One store shared by every window (live updates); no sync, so no cross-device merge | Same; multiple windows | 3 | planned |
| SD-39 | In-flight AI result guard (reset/delete wins, any tab) | src/data/progress.ts:1008-1028 | Generation token in store | Same | 2 | planned |
| SD-40 | Other preferences (goals, learner, joined, theme, drill-mode, coach-tab, session type, panel width, Paper LBO, next-step cache, report pseudonym) | src/lib/goals.ts:7-42; src/lib/coachMode.ts:50-72 | `@AppStorage`, defaults when unreadable | Same | 1 | built |
| SD-41 | Tab-session state (welcomed, last-place, composer drafts, chunk-reload) | src/lib/lastPlace.ts:5-45; src/lib/composerDraft.ts:3-31 | SceneStorage; drafts persisted | Same per window | 0 | planned |
| SD-42 | Coach chats store (owned by Coach; read titled, non-archived; erasure flag) | src/data/coachChats.ts:1-70 | ChatStore (`coach-chats.json`) | Same | 4 | planned |
| SD-43 | Per-origin storage caveat; export/import moves data | docs/CURRENT_STATE.md:280-283 | One store per device (no sync); export/import kept | Same | 3 | planned |

## Resume Builder / Networking / Books

Plan §8 item 6 is decided (2026-10-16, clemente: "connect resume builder and build the mobile version of it as well"): Resume Builder goes native (RB-15 on), with the engine's routes for render, export, review, import and AI; Networking was first planned as the gateway's editor in a web view (RB-02 to RB-11); it is native now (RB-11, NW rows). Resume Builder is routed natively; the first time its library opens, it brings over the library, saved jobs and Coach chats the web view held (RB-33), so no resume seems to vanish (reviewer, 2026-10-16). Listed so none is lost.

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| RB-01 | Resume Builder nav item | src/data/nav.ts:49-54 | Explore › Resume Builder | Sidebar item | 5 | planned |
| RB-02 | Embedded editor at /resume-builder/ (mic allowed; kept mounted; active state posted) | src/components/resume/ResumeBuilder.tsx:23-68,202-218 | The gateway's editor in a web view (plan §6 item 6 still open) | Same | 5 | planned |
| RB-03 | Opening state "Opening Resume Builder…" / "Opening Networking…" | src/components/resume/ResumeBuilder.tsx:140-152 | Loading state | Same | 5 | built |
| RB-04 | Trusted ready handshake (own origin and frame only) | src/components/resume/ResumeBuilder.tsx:85-92 | Applies only if web view chosen | Same | 5 | built |
| RB-05 | Unavailable after 15s, startup failure or wrong page | src/components/resume/ResumeBuilder.tsx:79-84,107-109 | Error state with Retry | Same | 5 | built |
| RB-06 | Hosted recovery ("couldn't finish opening", Reconnect, Open editor directly) | src/components/resume/ResumeBuilder.tsx:146-197 | Error state | Same | 5 | built |
| RB-07 | Local recovery ("is not connected", launcher instructions) | src/components/resume/ResumeBuilder.tsx:161-196 | Shown when the gateway is on this device or not set: Reconnect re-probes it | Same | 5 | built |
| RB-08 | Opened as a file (no frame) | src/components/resume/ResumeBuilder.tsx:166-172 | Not applicable (no file mode) | Same | 5 | planned |
| RB-09 | Theme sync with editor | src/components/resume/ResumeBuilder.tsx:33-38,69-77 | Shared environment | Same | 5 | planned |
| RB-10 | Job moved to Interviewing sets Progress interview date and bank (validated) | src/components/resume/ResumeBuilder.tsx:11-21,93-106 | Find jobs › Saved: Interviewing offers Set interview date, saved to the goals (ResumeJobsSheet) | Same | 5 | built |
| RB-11 | Networking: own nav item and URL | src/components/resume/ResumeBuilder.tsx:44-55,110-125; src/data/nav.ts:55-60 | Explore › Networking, native (`Apple/Features/Networking`, the web's crm.mjs records in its JSON) | Sidebar item | 5 | built |
| RB-12 | Resume Coach live voice (screen delegate) | src/lib/liveVoice.ts:382-459 | Per §8 items 5 and 6 | Same | 5 | planned |
| RB-15 | Library "Your resumes": Base resumes / Job tailored with counts, search on title, role and company with the result line, the web's order (examples last, default first, latest edit) | resume-builder/app/app.js:663-710 | Explore › Resume Builder: the design prototype's page tiles in two columns (one at accessibility sizes), segmented picker, system search field | Same tiles, as many columns as fit | 5 | built |
| RB-16 | Library tile: page thumbnail, Default badge, title, target, Example or "Edited {date}" | resume-builder/app/app.js:639-700 | Tile (ResumePageSketch, system serif in place of Garamond); one 12 pt rhythm from search to New resume (full width) to the switch, 16 pt column and 28 pt row gaps, titles wrap in full, footers line up per row (design "Library spacing") | Same | 5 | built |
| RB-17 | Library actions: Duplicate (confirm, Don't show again), Set as default, Delete resume (confirm), keep at least one, library limit message, status messages | resume-builder/app/app.js:823-880, 6770-6805 | "…" menu and context menu; confirm sheet with the toggle; alert; toast | Same | 5 | built |
| RB-18 | New resume: optional name, Create blank resume, opens it | resume-builder/index.html:560-584 | Alert with the name field | Same | 5 | built |
| RB-19 | Library storage in the web's format: migration, size limit, recovery (Download original data, Retry recovery, Reset library) | resume-builder/app/state.mjs | One file in the app's folder; recovery page with the share sheet | Same | 5 | built |
| RB-20 | Editor sections: hide/show, rename, delete (confirm, Don't ask again), reorder, contact first | resume-builder/app/app.js:470-500, 5600-5650 | Resume tab level 1: a "Sections" list with Edit beside it, each row with what it holds ("Harrowgate Partners +2"), swipe actions, context menu, Edit mode; the bar shows the person's name with the web's save status under it (Saving…, Saved, Saving needs attention; "Not saved on this device" when there is no file) | Pushed page; drag to reorder on the Mac | 5 | built |
| RB-21 | Editor items and fields: contact, experience, education (details), skills rows, transaction groups; add, hide, delete, reorder | resume-builder/app/app.js:510-604 | Levels 2 and 3: item list, then a Form of the web's fields | Same | 5 | built |
| RB-22 | Bullets: type, Add bullet, Copy bullet, Duplicate bullet, Move into transaction experience, Add transaction experience, hide, delete, reorder; formatting kept while typing | resume-builder/app/app.js:518-546; state.mjs:614-631 | Rows typed in place with a "…" menu, context menu and swipe actions | Same | 5 | built |
| RB-23 | Resume actions: Undo, Redo, Rename resume, Duplicate resume, Save version, Delete resume, and their messages | resume-builder/app/app.js:5590-5600, 7290-7305; index.html:77-95 | Navigation bar "…" menu, Undo/Redo/Rename as one control group | Same | 5 | built |
| RB-24 | Paste or upload / import a resume, unread-section notices | resume-builder/app/app.js:761-820, 600-625, 5915-6060, 6125-6190 | New resume sheet (paste, the system file picker, name), from New resume and Paste or upload; an upload opens in the editor with the web's toast, and Review shows what wasn't read (the web's separate import report folds into Review) | Same, plus drop (drop comes with the iPad and Mac pass) | 5 | built |
| RB-25 | Find jobs, Tailor for job, Check job match: firm openings (All jobs / Investment banking / Private equity / Saved jobs; company, location and seniority filters; search; Refresh openings; New badges; View job), saved jobs with application stages and Set interview date (saved to the goals with the company), the job form (Save job, Tailor and open copy with the web's progress, AI-off note), the tailored copy opened with the web's toast | resume-builder/app/app.js:5080-5520, 7373-7460; saved-jobs.mjs | Sheet from the library bar (Find jobs, own resume only), the card menu (Tailor for job, AI on) and Resume actions; menu Pickers, system search, pushed form; Check job match opens Review's Skill match. Saved jobs in one file in the web's two formats | Same | 5 | built (the web's 10-second openings-watch poll is read on open and on Refresh) |
| RB-26 | Library Preview (quick view, Download PDF / Word, Actual size / Fit width, Edit now) | resume-builder/app/app.js:903-990, 6730-6755; index.html:506-528 | Tile menu → sheet with the engine's page (PDFKit), the web's footer in a bottom bar; a download refused when the resume changed since the preview opened | Same | 5 | built (the web's pre-download audit of an import against its source text needs the source text, which the app doesn't keep) |
| RB-27 | Add section (presets, title, layout) and Move to another section / job (targets by path, the web's descriptions) | resume-builder/app/app.js:5650-5690, 6815-6830, 7493-7509 | Sheets with a Form: inline pickers, menu destination picker | Same | 5 | built |
| RB-28 | Bullet format bar (bold, italic, underline, strike, link, alignment, clear) and transaction bullet Level | resume-builder/app/bullet-editor.mjs, app.js:518-525, 7111-7114 | Keyboard toolbar while a bullet is typed in (toggles for the marks, Add or edit link alert, Alignment menu, Clear formatting), on the selected words; the field is plain text, so a formatted bullet shows how the page sets it under the field; Level (Main / Sub-bullet) in a transaction bullet's actions, sub-bullets indented | The bar sits under the focused field | 5 | built |
| RB-29 | Version history (the note, Save named version, saved versions newest first with their date, Restore with the web's confirm and messages) | resume-builder/index.html:627-637; app.js renderVersions, 7300-7318 | Sheet from Resume actions: a List, the name in an alert, Restore asks in an alert | Same | 5 | built |
| RB-30 | Download PDF / DOCX (the engine's file, export failed message) | resume-builder/app/app.js:6063-6110 | Download menu in the editor bar, then the system save panel | Same | 5 | built |
| RB-31 | Coach's proposals (review, apply, undo) and saved chats | resume-builder/app/app.js:2690-2960 | Coach tab: the permission menu (Ask before changes, Full control, Read only) above the composer; under a reply, its changes with Toggles, Before/After, "Why this change", Check selected changes, Preview changes (the engine's page images), Apply selected changes through the engine's validation and the web's candidate checks, Undo; Full control applies at once and opens the editor's tabs, Version history and Jobs; New chat and Chat history (open, delete), each resume's chats saved on the device in the web's archive shape and named by the engine | Same | 5 | built (New chat and History wait while Coach works; Full control's other views (document, contacts, firms, follow-ups, settings, history, download) answer unavailable) |
| RB-36 | Coach tab: conversation through the engine's coach run (start, step, Stop cancels), the web's starters as 2 × 2 chips, dictation | resume-builder/app/app.js:2980-3330 | Coach tab with the shared composer; Coach's permission and proposals are RB-31 | Same | 5 | built |
| RB-37 | Review tab mark: the web's review glyph in place of the score ring; VoiceOver keeps the score | design/notes/improvements-resume.md "No '100' rings, no focus chip" | Editor tab bar, `Image(icon: "web.rb-review")` | Same | 5 | built |
| RB-38 | Review page: the web's review checks in cards at iOS sizes (body 17, secondary 15, titles 20), nothing clipped at first load ("Review rethought") | resume-builder/app/app.js renderAnalysis; design/notes/improvements-resume.md "Review rethought" | Review tab | Same | 5 | built (Fix resume with AI built with RB-31; the checks' Edit field and Go to field, Import details and the web's page-presentation consistency findings still to come) |
| RB-43 | Review score card: Resume score / Skill match as a segmented Picker, its band ("Almost There", 40 pt), never the number, with an 8 pt meter in its tone and the web's caption; Checklist view (Format & structure / AI content & layout) and "Judged as" as menu Picker rows; "Add a job description" without one | resume-builder/app/app.js renderScoreHeader; same design note | Review tab | Same | 5 | built |
| RB-44 | Review AI card: Assess resume with AI (Coach's grade run, read-only) with its help line; the AI checklist and "AI assessment: <band>" while the grade is current | resume-builder/app/app.js syncReviewAssessmentControl, assessCurrentResume, latestReviewGrade | Review tab; the grade lasts while the editor is open | Same | 5 | built |
| RB-45 | Review details: Analysis (content checks with status dots and counts, then how the score adds up with a meter per part, then the ATS read-back) / Guidance (the web's six tips, one card each) / Consistency (the engine's findings, Apply change, Apply all, What's checked) | resume-builder/app/app.js renderAnalysis, renderConsistency, applyConsistencyFindings | Review tab | Same | 5 | built |
| RB-46 | Review skill match: the target fields in one card, the explanation as intro text, missing keywords as capsules, requirements with their status in its tone | resume-builder/app/app.js renderJobMatch | Review tab | Same | 5 | built |
| RB-47 | Resume score (banker's block): `/api/analyze`'s optional `banker` is the Review headline "Resume score: <band>" (the Preview pill too), with a band row per component (Experience, Education, Structure, Polish, Skills, Readable by ATS) and its findings under it, each with Edit field; a ceiling reads as one plain line ("Held at Almost There until this is fixed: …"); the ATS read-back stays below | runtime/resume/banker_score.py | Review tab, Preview pill; a gateway without the block keeps today's ATS view | Same | 5 | built (bands only, never points; Fix with AI still works from the ATS read-back and quality findings only) |
| RB-39 | Preview's score pill: the Review glyph and "Resume score n", no ring | same design note | Preview tab, opens Review | Same | 5 | built |
| RB-40 | Coach focus from the editor: the section, item or bullet last opened or typed in goes with each message, and the field names it ("Ask about Harrowgate Partners…") | resume-builder/app/app.js:3240-3262; same design note | Coach tab | Same | 5 | built |
| RB-41 | Coach settings: "Focus on a bullet" reads "Bullet length" | resume-builder/app/app.js coach settings; same design note | Coach settings | Same | 5 | planned |
| RB-42 | Coach settings "Resume focus" picker | resume-builder/app/app.js coach settings | — | — | 5 | removed (owner, clemente 06:47Z: "I would also remove the focus"); explicit pick replaced by the editor selection |
| RB-35 | Design tab: the web's seven groups (Typography, Vertical and Horizontal spacing, Personal information, Work experience, Education, More typography), template name, Templates gallery, Reset formatting | resume-builder/app/app.js:1099-1290; design.json; presentation.mjs | Form of collapsible groups: menu and segmented Pickers, Steppers with the exact value (spacing in inches), Toggles, swatches with the system ColorPicker; pinned header with the engine's page render; Templates sheet rendering each template | Same | 5 | built |
| RB-34 | Editor tab bar and Preview (the page with Zoom: Fit page, Fit width, 75% to 200%) | resume-builder/index.html:250-262 | Editor tab bar; Preview is the engine's PDF in PDFKit's view | Same, under the bar | 5 | built |
| RB-32 | Library & workspace (Back up library, Restore backup, Reset workspace layout) and Edit document | resume-builder/index.html:95-110 | Resume actions → Library & workspace: Back up library (share sheet), Restore backup (file picker; the engine's /api/validate-backup, then the library's checks). Reset workspace layout resets the web's resizable panes, which the app doesn't have (the system sizes the split view) | Same | 5 | built (a backup holding Docs documents is refused until Edit document is decided; Edit document, the web's SuperDoc Word editor, awaits clemente's call) |
| RB-33 | Move to the native Resume Builder: import the web view's library (its local storage) through the native restore, once, before routing Resume Builder natively | resume-builder/app/state.mjs storage | `ResumeWebImport`: the first time the library is ready with a gateway set, a hidden web view on the gateway's origin reads the web's local storage; the library comes in through Restore backup's checks when the app holds only the examples (otherwise each missing resume is added), saved jobs and stages when the app has none, each resume's chats when it has none, then a toast; resumes that can't come over (one the rules refuse, a full library, a complete Docs document) are named in the toast with the reason, and the next opening tries again until only already-reported ones are left; the web's copy is left as it was, and with no gateway nothing is marked done. `NativeResumeBuilder` is routed in every build (the DEBUG `-NativeResumeBuilder` flag is gone) | Same | 5 | built (the web's older `wsp-resume-coach:v1:<id>` chats aren't imported, only v2; complete Docs documents wait for Edit document, RB-32) |
| RB-13 | Books: "No books loaded" / "Your book library is empty." | src/App.tsx:292-298; src/data/nav.ts:61-66 | Explore › Books: the system empty state "No books loaded" with the book icon; the blurb is Explore's Books row (web-fixes) | Sidebar item, the same empty state with the blurb under it | 5 | built |
| RB-14 | Placeholder page "Coming soon" for unbuilt pages | src/components/home/PlaceholderPage.tsx:1-28 | No native page is unbuilt, so only Books uses it: the system empty state (`ContentUnavailableView`) in place of the dashed card | Same | 5 | built |
| RB-48 | Rewrite with AI on a bullet: the original as a quote, the suggestion (editable) with its version "‹ 2 of 3 ›", Replace bullet (⌘/Ctrl+Enter, checked by /api/validate-proposal) and Try another, Facts to clarify, View reason; while it writes a pulsing status with Cancel | resume-builder/app/app.js `openBulletCoach`, `generateProposals`, `acceptProposal`; embedded.mjs:366-537 | Bullet's actions menu and a leading swipe (Prep Cyan, the one filled action) open a sheet; /api/proposals | Same; ⌘↩ on the Mac and hardware keyboards | 5 | built (Rewrite to fit, Add as new bullet and the Bullet Coach settings stay on the web) |
| RB-49 | Quick refinements: chips Shorter, More impact, Add a number, More formal send at once; "Describe a change" (Enter sends); after replacing, the dialog closes and a toast "Bullet replaced · Undo" shows 8 s | embedded.mjs:366-537 (32c386be) | In the sheet; the editor's toast with Undo (the editor's undo) | Same | 5 | built |
| RB-50 | ATS parts: a 6 px bar under each part, cyan, green once every point is earned; the line under Assess resume with AI only for news | ats-score.mjs; embedded.css `#panel-score` (dc960daa) | Review tab | Same | 5 | built |
| NW-01 | Networking: contacts, firms, follow-ups, history, drafts, data (backup, restore, CSV) in the web's records | resume-builder/app/crm.mjs, crm-state.mjs | `Apple/Features/Networking`, native list and detail | Two columns | 5 | built |
| NW-02 | Empty states as Questions' (2026-10-28): a 40 px icon, the title, Import contacts before Add contact; the line under the title for screen readers only | resume-builder/embedded.css `.crm-empty` | System empty state, the line as VoiceOver text | Same | 5 | built |
| NW-03 | Less small text: form and field hints (required fields, the firm directory line, Export and Import notes) for screen readers only; Restore's warning stays | resume-builder/embedded.css `.crm-form-hint`, `.crm-field-hint` | VoiceOver hints on their controls | Same | 5 | built |

## Applications

The application tracker (`/applications`), Trackr's layout as the web's since 2026-10-24 (rebuilt
native 2026-10-29): `Apple/Features/Applications/`, the store
`Apple/Shared/Persistence/ApplicationsStore.swift`, the feed `JobFeeds.swift`; checked by
`ApplicationsStoreTests` and `ApplicationsLogicTests` (the web tests' vectors).

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| AP-01 | Applications nav item | src/data/nav.ts `PAGES` | Explore › Career tools › Applications | Sidebar item | 5 | built |
| AP-02 | Heading "Applications Tracker" | Applications.tsx:436-438 | The bar's title | Same | 5 | built |
| AP-03 | One tab per program (Summer Analyst 2027 … Insight Programs) | applications.ts `PROGRAMS`; Applications.tsx:441-470 | System menu picker with the full names (as Questions' view tabs) | The web's pills (`pill`, `pill-on`) | 5 | built |
| AP-04 | Every listed bank in four ranked tiers (Bulge Bracket, Elite Boutique, Middle Market, Regionals); black tier bands that fold, plus turning to minus | src/data/firms.ts; Applications.tsx:544-575, 592-649 | Plain list, a band row per tier | The table, the band across it | 5 | built |
| AP-05 | The table: My status, Company name, Program name, Opens, Closes, Latest stage, Locations, Last year, Materials, Notes; navy heading pinned while the rows scroll; striped rows, hairline cells | Applications.tsx:94-345; PinnedHeader.tsx | Each firm a row between hairlines: star, firm and status, then the other columns as words (DESIGN.md: dense tables become rows) | One scroll view both ways, heading pinned, status column pinned at the left | 5 | built |
| AP-06 | Star before the status: a followed bank (its dates on Home) | Applications.tsx:230-239; applications.ts `toggleStar` | Star button | Same | 5 | built |
| AP-07 | My status: the 13 stages in process order, set in the row, colored (Prep Cyan while in play, green Offer, red Rejected and Not Applied, muted Not Interested); Not Applied with nothing else written removes a listed firm's entry | StatusMenu.tsx; Applications.tsx:205-211 | System menu with checkmark, the web's colored label | Same | 5 | built (Not Applied isn't italic: the bundled Inter has no italic) |
| AP-08 | Program name: the student's, else the newest posting's, shortened ("Summer Analyst · FIG · London"), linked to the posting; "Not open" when the boards were read and nothing is posted | Applications.tsx:77-144, 268-276; programName.ts | Link to the browser; full title for VoiceOver | Same | 5 | built |
| AP-09 | Dates "23 Oct 26": Opens green while open, blue and semibold in its first week; Closes green while open, muted once closed | applications.ts `openStatus`, `recentlyOpened`, `dayLabel` | "Opens …" and "Closes …" in the fills | Cell fills | 5 | built |
| AP-10 | Several postings at a firm fold under its row (▶ and count) | Applications.tsx:249-284, 315-342 | Disclosure in the row | Rows under it | 5 | built |
| AP-11 | Search "Firm or program"; filters My status, Open status, Location, Cover letter | Applications.tsx:473-513; Filters.tsx | System search field; the bar's Filters menu (lists stay open while ticking), its icon filled while one is on | Same | 5 | built |
| AP-12 | The view in the address (/applications?program=&status=&open=&loc=&cover=&q=) | Applications.tsx:59-70, 351-361 | Router `applicationsView`, read from links | Same | 5 | built |
| AP-13 | Nothing matches: "Nothing matches "…"" / "Nothing in {program} matches these filters" | Applications.tsx:579-587 | System empty state | Same | 5 | built |
| AP-14 | Banks' own postings: GET /api/tracker (POST /api/jobs on an older gateway), programs, US places, dates, deadlines; the last good feed kept (`job-feeds`); retries 10 s doubling to 5 min, 20 s while the gateway warms | src/data/jobFeeds.ts, usLocations.ts; resume-builder/tracker_feeds.py | `JobFeedStore` through the gateway client | Same | 5 | built |
| AP-15 | Saved under `applications` as `{ v: 2, items }` (v1 entries migrate: first program, next date into notes), checked item by item, 500 at most, unreadable text kept | src/data/applications.ts | UserDefaults, same JSON | Same | 5 | built |
| AP-16 | Home's dates read and write the tracker (starred banks, opens and closes) | src/lib/applicationDates.ts | `ApplicationsStore.setDate` / `clearDate` (Home's port) | Same | 5 | store built; Home's Upcoming is the Home port's |
| AP-17 | Add application, details dialog, Your firms, Show and Sort | removed on the web (3f5b8a76) | — | — | 5 | removed, as the web |

## Cross-cutting & accessibility

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| X-01 | 1,852 questions, 10 topics, 26 sections, 1,026 concepts, 107 study sessions | docs/CURRENT_STATE.md:210-213 | Bundled JSON via `sync-content.sh`; content test | Same | 0 | planned |
| X-02 | Locked content: prompts, answers, IDs, classifications; aliases resolve old numbers | PRODUCT.md:78-79; src/data/questionMeta.ts:5-28 | ContentStore alias index; never edited | Same | 0 | planned |
| X-03 | Six roles, Investment Banking default; Wealth Management absent (open decision) | src/data/curriculum.ts:19-26; src/lib/role.ts:36,51-58 | Role enum | Same | 1 | planned |
| X-04 | Depth Focused/Comprehensive drives Questions, plan, Progress, levels | src/lib/role.ts:6-14,37-49 | Environment value | Same | 1 | planned |
| X-05 | Role and depth persisted, applied everywhere live; visit-only when blocked | src/lib/role.ts:16-35,60-69 | `@AppStorage` observed by all features | Same, all windows | 1 | planned |
| X-06 | Per-role tiers (always/usually/sometimes/never); own questions unrated | src/data/relevance.ts:15-31; src/data/questionMeta.ts:40-49 | Logic port + parity test | Same | 1 | planned |
| X-07 | Your list composition per role and depth (topics without list questions dropped) | src/data/relevance.ts:49-68 | Logic port + parity test | Same | 1 | planned |
| X-08 | Topic priority per role (high/medium/low/varies) orders topics | src/data/curriculum.ts:28-41,161-170 | Bundled data | Same | 1 | planned |
| X-09 | Concept and session tiers derived from questions | src/data/relevance.ts:70-99 | Logic port | Same | 1 | planned |
| X-10 | Locked marks: Mastered/Weak exclusive, Starred independent, Flag = report | src/data/progress.ts:728-746; PRODUCT.md:80-81 | Marks model | Same | 1 | planned |
| X-11 | Study data on device with input limits (note 2000, prompt 500, answer 8000, 5×200, names 60) | src/data/progress.ts:94,176 | Validation in models | Same | 1 | planned |
| X-12 | Shared topic chips / phone topic select (roving tabs, counts, optional All) | src/components/home/ChapterTabs.tsx:4-81 | Phone topic select component (the web's bordered field) | Chip row component | 1 | planned |
| X-13 | Shared list search box (Escape/× clears; full width on phones) | src/components/shared/ListSearch.tsx:1-38 | `.searchable` | The web's list search box | 1 | planned |
| X-14 | Tooltips (150ms; edge-aware; toolbar ones linked as descriptions) | src/components/questions/MetaIcons.tsx:17-62 | Accessibility labels/hints; context menu titles | `.help()` | 1 | built |
| X-15 | Modal dialog (focus first field, trap, scroll lock, exit animation, ⌘ keys pass) | src/components/shared/Modal.tsx:1-80 | `.sheet` | Sheet; drawer variant = the web's right-edge drawer | 0 | planned |
| X-16 | Dialog card (title, 44px Close, scrolls; Enter submits forms) | src/components/shared/Modal.tsx:82-128 | Sheet with NavigationStack toolbar | Same; Return = default action | 0 | planned |
| X-17 | … action menu (arrows, Escape, More tooltip) | src/components/shared/ActionMenu.tsx:1-106 | Toolbar `Menu` | Same | 0 | planned |
| X-18 | Loading skeletons (labelled; content fades in over them) | src/components/shared/Skeleton.tsx:1-29 | `.redacted(reason: .placeholder)` with label | Same | 0 | planned |
| X-19 | Button styles: primary, brand, secondary, quiet; 36px / 44px touch; disabled | src/components/shared/buttons.ts:1-15 | ButtonStyle set in Shared/Design | Same; Mac sizes | 0 | planned |
| X-20 | Safe areas edge to edge; scroll lock derived from what's open | src/index.css:140-149 | System safe areas | Same | 0 | planned |
| X-21 | iOS keyboard keeps header and composer in view | src/main.tsx:29-40 | Keyboard avoidance + `safeAreaBar` composer | Same | 0 | built |
| X-22 | Stale build reload once per deploy | src/main.tsx:7-27 | Not applicable (bundled build) | Same | 0 | planned |
| X-23 | AI composer field (grows to min(192px, 25dvh); Enter sends, Shift+Enter newline, IME safe) | src/components/shared/AIComposer.tsx:115-170,247-263 | Shared composer (TextField axis vertical, lineLimit) | Return sends, ⇧Return newline | 2 | built |
| X-24 | Send state (text, or sendEmpty with attachment; disabled busy) | src/components/shared/AIComposer.tsx:193-196,365-373 | Same | Same | 2 | built |
| X-25 | Per-surface label and placeholder (default "Ask Coach") | src/components/shared/AIComposer.tsx:121-126 | Composer parameters | Same | 2 | built |
| X-26 | Dictation start + unsupported notice | src/components/shared/AIComposer.tsx:329-346 | Mic button; notice when speech unavailable | Same | 2 | built |
| X-27 | Recorder mode (Cancel restores, Stop keeps words, Send; "Listening" sr-only) | src/components/shared/AIComposer.tsx:171-190,225-299 | Composer recorder state | Same | 2 | built |
| X-28 | Recorder waveform (mic level or word fallback; steps under reduced motion) | src/lib/waveform.ts:1-40 | Canvas waveform from audio level | Same | 2 | planned |
| X-29 | Speech recognition (continuous, auto-restart, late results ignored) + error copy | src/lib/speech.ts:1-121 | SpeechAnalyzer/SFSpeechRecognizer; same error copy | Same | 2 | planned |
| X-30 | Voice button and unavailable state (dimmed, explained, typing works) | src/components/shared/AIComposer.tsx:347-364 | Same | Same | 2 | built |
| X-31 | Composer while voice on (Mute aria-pressed, End voice, same slots) | src/components/shared/AIComposer.tsx:264-326 | Same | Same | 2 | built |
| X-32 | Pause to send after 3.5s silence (study and setup) | src/components/shared/AIComposer.tsx:106-110,197-204 | Same | Same | 4 | built |
| X-33 | Browser voice loop (reply read, mic reopens, mute, late reply blocked) | src/components/shared/AIComposer.tsx:521-627 | Speech loop controller | Same | 4 | built |
| X-34 | Spoken replies: OpenAI voice via /api/voice (gpt-4o-mini-tts), else system voice; 2.5s watchdog; newer line cuts | src/lib/speech.ts:123-259 | `/api/voice` audio or AVSpeechSynthesizer | Same | 2 | planned |
| X-35 | + menu (rows rise; arrows wrap; dimmed when busy; hidden without actions) | src/components/shared/AIComposer.tsx:397-501 | Composer `Menu` | Same | 2 | built |
| X-36 | Attach question action | src/components/shared/AIComposer.tsx:35-42,224 | + menu row | Same | 4 | built |
| X-37 | Add files action (chips with Remove; refusals in status line) | src/components/shared/AIComposer.tsx:44-104 | + menu row, `.fileImporter` | Same | 4 | built |
| X-38 | Composer status line (role=status, fades) | src/components/shared/AIComposer.tsx:190-214 | Status text, announced | Same | 2 | built |
| X-39 | Mode chip and popover slots (hidden while recording) | src/components/shared/AIComposer.tsx:115-120,266-267 | Composer accessory slots | Same | 4 | built |
| X-40 | Narrow composer layout (≤480px field on own row) | src/components/shared/AIComposer.css:349-389 | The field on its own row, + left, mode and controls right | Same at every width, as ChatGPT (clemente, 2026-10-16) | 2 | built |
| X-41 | Typing/working indicator (three dots; still under reduced motion) | src/components/shared/AIComposer.tsx:503-519 | PhaseAnimator indicator | Same | 2 | built |
| X-42 | Composer drafts per key (mock, drill, study), cleared when emptied | src/lib/composerDraft.ts:1-31 | Persisted drafts (survive kill) | Same | 2 | planned |
| X-43 | Voice orb + caption view (levels every 100ms; cues; shrinks on short screens) | src/components/shared/VoiceView.tsx:1-107 | Voice view component | Same | 2 | planned |
| X-44 | Orb as "I'm done answering" button while listening | src/components/shared/VoiceView.tsx:37-72 | Same | Same | 2 | planned |
| X-45 | Live voice start (WebRTC via gateway, no key in client; one per tab; "Connecting voice…") | src/lib/liveVoice.ts:1-11,181-285 | Per §8 item 5 (out of this session) | Same | 4 | planned |
| X-46 | Live voice states and orb mapping | src/lib/liveVoice.ts:13-14,83-84,461-475 | Per §8 item 5 | Same | 4 | planned |
| X-47 | Live voice errors (mic, not configured 60s off, busy, network, provider, dropped, ICE timeout, no WebRTC) | src/lib/liveVoice.ts:45-64,200-284,520-551 | Per §8 item 5 | Same | 4 | planned |
| X-48 | Live voice limits (75 min, 2-minute notice, 5-minute idle, ends on hide) | src/lib/liveVoice.ts:62-72,544-549 | Per §8 item 5 | Same | 4 | planned |
| X-49 | Ending live voice ("Ending voice…", 15s fallback, pagehide) | src/lib/liveVoice.ts:306-317,585-592 | Per §8 item 5 | Same | 4 | planned |
| X-50 | Live voice mute, typed turns (≤1,500), transcript tags stripped | src/lib/liveVoice.ts:86-98,287-304,343-355 | Per §8 item 5 | Same | 4 | planned |
| X-51 | Live voice delegation (chat via gateway; screens answer typed path; failure lines) | src/lib/liveVoice.ts:382-459 | Per §8 item 5 | Same | 4 | planned |
| X-52 | No-AI fallbacks everywhere (rules scoring, scripted replies, rules plan, system voice) | src/lib/aiTransport.ts:4-34; docs/CURRENT_STATE.md:167-169 | APIClient returns nil → fallback; study sessions have none and show "not connected" (owner decision 28, S-18) | Same | 2 | planned |
| X-53 | Client AI timeouts (drill 25s, session 30s, mock 30s, next 30s, plan 80s, voice 5s/25s) | src/lib/drillAI.ts:30-31; src/lib/aiTransport.ts:40-70 | APIClient per-endpoint timeouts | Same | 2 | planned |
| X-54 | Interview API endpoints (/api/drill, session, interview, plan, plan/next, voice, status, healthz, version) | server/http.ts:14-30,72-74 | APIClient | Same | 2 | planned |
| X-55 | API error responses (403/404/405/400/413/415/502/503 + Retry-After; requestId) | server/http.ts:54-135; server/request.ts:51-155 | Typed errors; 502/503 → fallback | Same | 2 | planned |
| X-56 | DeepSeek call contract (server side: JSON schema, one retry) | server/deepseek.ts:4-183 | Unchanged server; no provider keys in app | Same | 2 | planned |
| X-57 | AI kill switch, per-IP bucket, daily budget (clients see unavailable) | server/request.ts:11-12,83-86 | Treated as unavailable → fallback | Same | 2 | planned |
| X-58 | Owner key header (`X-WSP-Owner` from hand-set key) | src/lib/ownerFetch.ts:1-28 | Gateway access for native clients (§8 item 2) | Same | 2 | planned |
| X-59 | Theme light/dark token twins, applied before first paint | src/lib/theme.ts:1-28; DESIGN.md:125-134 | Color assets with dark variants | Same | 0 | planned |
| X-60 | Accessibility commitments (light/dark, 320px to large, 200% zoom, keyboard, 2px focus ring, 44px targets, reduced motion, announcements, contrast) | PRODUCT.md:118-121; DESIGN.md:164-174 | Dynamic Type to AX5, VoiceOver, Reduce Motion, 44pt, `performAccessibilityAudit` | Plus full keyboard, focus ring, pointer | 0 | planned |
| X-61 | AI disclosure today (AI Coach label, Coach disclaimer) | docs/CURRENT_STATE.md:526-531; src/components/coach/CoachStart.tsx:310 | Same labels | Same | 4 | built |
| X-62 | Honesty: no readiness claims; levels name practice; always "Wall Street Prep" | PRODUCT.md:102-116; src/data/readiness.ts:22 | Copy rules in review checklist | Same | 0 | planned |
| X-63 | No accounts; data local | PRODUCT.md:68-71; src/lib/student.ts:3-9 | On-device store, no sign-in; no sync | Same | 0 | planned |
| X-64 | Dialog dismissal: Escape, a backdrop click or a Close button plays the exit, then focus returns to what opened it | src/components/shared/Modal.tsx:6-9,25-34,64-75 | `.sheet` dismissal; focus restored | Same | 0 | planned |
| X-65 | Orb look: blue sphere with drifting clouds and a slow breath, swelling with the mic level; still under reduced motion | src/components/questions/Orb.tsx:1-41; src/components/questions/Orb.css:1-105 | Orb view (TimelineView); static under Reduce Motion | Same | 2 | planned |
| X-66 | Live voice caption is the line actually spoken (off in chat, where the transcript shows it); connecting shows as thinking | src/components/shared/LiveVoice.tsx:1-37 | Per §8 item 5 | Same | 4 | planned |
| X-67 | Coach response actions: Regenerate response (last response; versions with Previous/Next and "{current} of {total}") and Branch in new chat | coach/index.html (bundle `jK` response actions, `regenerateResponse`, `branchThreadAtMessage`) | Action row under the response and its More menu, as Copy, Share and Read aloud | Same | 4 | built |
| X-68 | Coach response action icons are the bundle's own (copy, check, share, more, read, stop, regenerate, branch, chevrons) | coach/index.html (bundle `kK` icons) | The bundle's glyphs as `web.*` symbols (web.copy, web.check, web.share, web.regenerate, web.more, web.read, web.stop, web.branch); version chevrons web.chevron-left/right | Same | 4 | built |

## System features (native only)

Not web features: Apple system integrations clemente approved (2026-10-15), built once the screens were green on the Mac. Each opens the app through its own links (DeepLinks.swift), so nothing here is reachable only from outside the app.

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| SYS-01 | Spotlight: every bank question found by number, wording or another wording; a result opens the question | n/a (SpotlightIndex.swift) | Core Spotlight index of the bundled bank, written once per bank; the student's own questions and progress stay out | Same; Mac Spotlight | 6 | built |
| SYS-02 | Quick actions: AI Coach, Questions, Study sessions, New mock interview from the app icon; Share backup… beside Download backup | n/a (QuickActions.swift, WSPPrep-Info.plist, ProgressMenu.swift) | Touch and hold the app icon (static items, each opening its in-app address like a link, behind the welcome if it's up); the backup file through the share sheet | iPad same; Mac: Share backup… only (no Home Screen) | 6 | built |
| SYS-03 | Shortcuts and Siri: Open AI Coach, Open Questions, Open study sessions, Start a mock interview (App Shortcuts with phrases), and Open question by number | n/a (AppShortcuts.swift) | App Intents that open the app at the same in-app address as the link, behind the welcome if it's up | Same; Mac Shortcuts | 6 | built |
| SYS-04 | Question of the day widget: one bank question a day (small and medium); a tap opens it | n/a (Widgets/DailyQuestionWidget.swift, scripts/sync-widget-content.sh) | Home Screen widget; the day's pick runs through the bank in order by date, from a question list built into the extension; shows no progress (the widget can't read the app's store) | iPad same; Mac later | 6 | built |

## Not built on web yet

Pending approvals on web (`docs/CURRENT_STATE.md:589-603`) and open decisions. Listed so they are not lost; native status is "not in scope" until the user approves the web change.

| ID | Feature or state | Web source | Native home (iPhone) | iPad / Mac | Phase | Status |
|---|---|---|---|---|---|---|
| U-01 | Privacy, Terms, AI use, Affiliation, Licenses, Contact links; link to Coach policy screen | docs/CURRENT_STATE.md:593 | Profile › About (the web's two notices; the rest waits for owner question H3) | Mac About/Help menu | — | not in scope |
| U-02 | First-interaction AI notice in drills, mocks, study sessions | docs/CURRENT_STATE.md:594 | Would sit in drill/session/mock first open | Same | — | not in scope |
| U-03 | Microphone explanation before the prompt (naming providers) | docs/CURRENT_STATE.md:595 | Would precede the system mic prompt; `NSMicrophoneUsageDescription` still required | Same | — | not in scope |
| U-04 | Report a problem notice; correct "Private to you" note copy | docs/CURRENT_STATE.md:557-559,596 | Copy carried as on web until approved (Q-68, Q-76) | Same | — | not in scope |
| U-05 | Erase all local data, storage-full notice, history caps | docs/CURRENT_STATE.md:597 | Would join Profile › Progress data | Same | — | not in scope |
| U-06 | Crash, offline, not-found and noscript states | docs/CURRENT_STATE.md:23-24,598 | Offline fallbacks exist (X-52); dedicated screens pending | Same | — | not in scope |
| U-07 | Skip link and accessibility statement | docs/CURRENT_STATE.md:551-554,599 | Skip link not applicable; statement would go in Profile › About | Same | — | not in scope |
| U-08 | Hide demo menu in production build | docs/CURRENT_STATE.md:414,600 | Native analog in SD-20 (ask user) | Same | — | not in scope |
| U-09 | Correct hosted Coach message pointing to local launcher | docs/CURRENT_STATE.md:601 | Not applicable unless web view chosen | Same | — | not in scope |
| U-10 | Version in UI (/version exists) and HTML 404 page | docs/CURRENT_STATE.md:602 | Version would show in Profile › About | Same | — | not in scope |
| U-11 | Link-preview tags, theme color, favicon set | docs/CURRENT_STATE.md:603 | Not applicable (app icon set is phase 0 work) | Same | — | not in scope |
| U-12 | Idea: "Answer out loud" opens the voice coach on this question | DESIGN.md:579-581 | Would be a drill entry (phase 2) | Same | — | not in scope |
| OD-01 | Open decision: Wealth Management role (no content) | PRODUCT.md:16-19,85-86 | Role enum ready to extend | Same | — | not in scope |
| OD-02 | Open decision: behavioral answers as advice vs first-person samples | PRODUCT.md:85-86 | Content follows web | Same | — | not in scope |
| OD-03 | Open decision: Progress trend | PRODUCT.md:85-86 | P-50 follows web | Same | — | not in scope |
| OD-04 | Open decision: resume-based mock questions | PRODUCT.md:85-86 | Depends on §8 item 6 | Same | — | not in scope |
| OD-05 | Open decision: past drill attempts per question | PRODUCT.md:85-86 | Data kept (last 6, SD-29) | Same | — | not in scope |
| OD-06 | Open decision: keep or remove Gemini (ADR-0001; the voice is OpenAI's now) | docs/adr/0001-gemini-and-elevenlabs.md:1-30 | X-34 falls back to system voice either way | Same | — | not in scope |
| OD-07 | Open decision: remaining one-version merge waves | docs/unified-version-plan.md | Feature map updated when waves land | Same | — | not in scope |

## Device fit

Only real fit questions. Items marked **ask** need the user's sign-off before the native app ships them that way.

| Feature | Concern | Proposed handling |
|---|---|---|
| Q-29 pagination and page size | Pages and a 50–500 page-size setting are a web pattern; native lists scroll lazily | One continuous list with a count at the top on all devices; the page-size preference is dropped. **Decided** by the owner on 2026-10-15 ("One list"). |
| SH-37, C-36, RB-07, RB-08, X-22 (file mode, launcher, stale-build reload) and RB-04 handshake | Web delivery mechanics with no native equivalent | Treat as not applicable. **Ask** to confirm these are delivery details, not features. |
| SD-20 to SD-22 demo progress | An App Store build shouldn't show reviewer tools (mirrors U-08) | Keep in debug and TestFlight builds, hide in App Store builds. **Ask.** |
| Hover-only behavior (X-14 tooltips, P-13 day label, SH-23 hover …, Q-70 card edges) | iPhone has no hover | Tap, long-press, swipe and context menus on iPhone; on iPad and Mac hover works with a pointer, and on iPad touch the web's touch rule applies (SH-23's … button always shows). Nothing lost. |
| Keyboard shortcuts (Q-71, Q-72, M-13, SR-09, W-17, P-14, P-52) | Phones usually have no hardware keyboard | Touch equivalents on iPhone; shortcuts on iPad and Mac (and iPhone with a keyboard). |
| D-02 panel resize, SH-08 rail collapse | Only meaningful beside other content | iPad and Mac only; iPhone drill is full screen, as on the web phone layout. |
| Multiple windows (SD-38) | iPhone is single-window | Multiple windows on iPad and Mac only. |
| RB-01 to RB-12 Resume Builder and Networking | A full document editor may not suit iPhone | Decided under plan §8 item 6; if iPhone is too small, keep it on iPad and Mac. **Ask.** |
| Live voice (C-19, C-20, C-43, S-33, M-43, X-45 to X-51) | Needs WebRTC or WebSocket client (new dependency) | Phase 4 decision, plan §8 item 5; until then on-device speech plus spoken replies (X-29, X-34). **Ask** (already open). |
| Apple Watch, widgets, Vision Pro | Not web features; runtimes not installed this session | Phase 5: Watch gets next step, streak and a one-question spoken drill (no browsing); Vision uses iPad views. |
| Apple TV | Typing- and speech-heavy product | Excluded (plan §1); confirm under §8 item 7. |

**Owner questions: web patterns with no workable native match (2026-10-15)**

None found: under the per-platform shell model every row has a workable native home.
