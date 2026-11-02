# Wall Street Prep Interview Prep: web structure checklist (for the SwiftUI skeleton review)

The iPhone shell is a native bottom tab bar (clemente, 2026-10-15), so section 1.4 is the reference for what the phone shell must still offer (Search, Pinned, History, New conversation, profile, Demo), not for its layout. iPad and Mac follow section 1.5.
Source: `/home/claude/wall-street-prep-native-app/src` (read-only). Line numbers are per file.
Screenshots: `/mnt/project-files/web-reference/{mobile,laptop-l}/{light,dark}/NN-name.png`.
"375" = web Mobile (shell breakpoint `(max-width: 900px)`, Sidebar.tsx:358-360). "1440" = Laptop L.
Other breakpoints that change structure: 1100px, 1024px, 700px, 640px, 600px, 480px, 430px, 400px
(listed per screen below).

---

## 1. Shell

### 1.1 Boot order

- `main.tsx`: `<Welcome><App/></Welcome>`: the Welcome flow (section 2.1) wraps the whole app.
- Lazy pages show a Skeleton with an sr-only label while loading (App.tsx): "Loading questions"
  (208-212, 249-261), "Loading progress" (268-273), "Loading interviews" (281-286), "Loading sessions"
  (313-322).
- Global shortcut: Cmd+K / Ctrl+K toggles the Search palette (App.tsx:121-130).

### 1.2 Routes (lib/routes.ts, App.tsx:232-389)

| Path                                                                                                                                  | Screen                                    | Sidebar item lit |
| ------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------- | ---------------- |
| `/progress` (also `/`, unknown paths, `/focus-areas`, `/report-card`)                                                                 | Progress (ReportCard)                     | Progress         |
| `/progress?plan`                                                                                                                      | Progress + "Your plan" dialog open        | Progress         |
| `/progress/test`                                                                                                                      | Placement test                            | Progress         |
| `/questions` (+ `list`, `set`, `topic`, `tier`, `q`, `difficulty`, `score`, `tag`, `starred=1`, `concept`, `sort`, `page`, `drill=1`) | Question Bank / question page             | Questions        |
| `/paper-lbo`                                                                                                                          | Question Bank, Paper LBO tab              | Questions        |
| `/practice-tools`                                                                                                                     | redirects to `/questions` (App.tsx:78-80) | Questions        |
| `/coach`                                                                                                                              | AI Coach start (Chat / Study tabs)        | AI Coach         |
| `/ask`                                                                                                                                | Chat (iframe Coach)                       | AI Coach         |
| `/sessions` (`?topic=&q=&status=`)                                                                                                    | Study sessions library                    | AI Coach         |
| `/sessions/<id>` (`?focus=&from=&c=&m=`)                                                                                              | One study session                         | AI Coach         |
| `/mock-interviews`                                                                                                                    | Mock home "All interviews"                | AI Coach         |
| `/mock-interviews/new` (`?start=`)                                                                                                    | Mock setup (coordinator)                  | AI Coach         |
| `/mock-interviews/<id>`                                                                                                               | Mock run / results                        | AI Coach         |
| `/resume-builder`                                                                                                                     | Resume Builder (iframe)                   | Resume Builder   |
| `/networking`                                                                                                                         | Networking (same iframe, other view)      | Networking       |
| `/books`                                                                                                                              | Placeholder                               | Books            |
| AI pages map to sidebar "AI Coach"; paper-lbo/practice-tools map to "Questions" (App.tsx:71-75).                                      |
| Topic slugs: accounting, ev, valuation, ma, lbo, modeling, markets, brainteasers, industry, behavioral.                               |

Kept-mounted (state survives switching away): MockInterviews hidden div (App.tsx:199-219),
ResumeBuilder (220-225), CoachWorkspace for /ask (231).

### 1.3 Primary nav entries, in order (data/nav.ts, PAGES)

1. Progress (icon ChartColumnIncreasing)
2. Questions (LibraryBig)
3. AI Coach (custom CoachMark icon)
4. Resume Builder (FileText)
5. Networking (UsersRound)
6. Books (BookOpen)

Nav click behaviour (App.tsx:168): AI Coach always opens `/coach` start; every other entry resumes
the last place visited on that page (`goToPage`).

### 1.4 375 (web Mobile) shell (Sidebar.tsx; screenshot mobile/*/26-menu.png)

- Top bar, 52px (index.css 2069-2106):
  - Left: menu toggle, aria "Menu" (open state "Close navigation") (Sidebar.tsx:531-537).
  - Logo button "Wall Street Prep, go to Progress" -> Progress (596-606).
  - Right, only on AI Coach pages: "New conversation" (SquarePen icon) (608-617).
- Menu panel = full-screen dialog "Navigation", focus trapped, Escape closes (383-415). Contents in
  order:
  1. The 6 nav entries (627-662), active one highlighted in brand color.
  2. Divider, then "Chats" group (669-718):
     - Search (no kbd hint on mobile) (684-696). New conversation is NOT in the mobile menu (677-683
       wide only).
     - "Pinned" label + up to 3 rows, only if any pinned chats exist (700-717).
     - "History" label + up to 3 rows, only if any exist.
  3. Footer: ProfileMenu button + Demo flask (if demo enabled) (323-330, 721).

### 1.5 1440 (Laptop L) shell (screenshots laptop-l/*/40-resume-builder.png etc.)

- Left sidebar, expanded:
  - Header: toggle "Collapse sidebar" (expand state "Expand sidebar") (531-537) + logo.
  - Nav: the 6 entries.
  - Divider, then Chats group:
    - "New conversation" (677-683) -> /coach, remount, focus composer (App.tsx:142-148).
    - "Search" with kbd hint "⌘K" / "Ctrl K" (684-696).
    - "Pinned" and "History" rows: the label itself is a button opening a flyout; matching chat rows
      listed beneath (History up to 8 rows, fitted to available height) (458-469, 700-717).
      Pinned/History labels show even when empty (screenshot 40).
  - Footer: ProfileMenu (avatar initials, name "John Doe", role truncated "Investment...", chevron)
    - flask "Demo progress".
- Collapsed rail (56px, index.css 1802-1867): icon-only nav with hover tooltips; New conversation,
  Search, Pinned, History as icons; Pinned/History open flyouts (697-698).
- Chat row (ListRow, Sidebar.tsx:174-284): icon + title; pin icon if pinned; "…" button aria
  "More for <title>" -> menu "Pin" / "Unpin".
- Pinned / History flyout (ChatPanel, wide only, 99-168; 320px, index.css 1900-1917): dialog titled
  "Pinned" or "History"; groups "Study sessions", "Mock interviews", "Chats" with counts; rows icon +
  title + relative day. Empty: "No pinned chats yet." / "No study sessions, mock interviews or chats
  yet." (450-457).

### 1.6 Global dialogs and menus

- **Search palette** (SearchDialog.tsx): Modal "Search your study history", opens near top (15vh;
  phones pt-4).
  - Input placeholder "Search your history"; "esc" kbd on desktop; Close X on phones/coarse pointer
    (154-200).
  - Empty query: "Recent" = 8 newest study/mock/chat items (111-136).
  - Query: groups "Study sessions", "Mock interviews", "Chats" with counts; matched snippet
    highlighted (71-110, 223-290). Row = icon + title + meta (topic/role; hidden on phones) + date
    "Today"/"Yesterday"/short date.
  - Empty states (205-215): "Nothing to search yet" / "Your study sessions, mock interviews and chats
    will show up here."; "No matches for “q”" / "Try a topic, a session title or a word from one of
    your answers."
  - Footer hint (hidden on phones) "↑↓ navigate ↵ open esc close" (293-309).
  - Open target: lesson -> /sessions/<id>, conversation -> `?c=&m=` (jumps to message), mock ->
    /mock-interviews/<id>, chat -> /ask (App.tsx:173-193).
- **Profile card** (ProfileMenu.tsx 72-160): button aria "<name>, <role>: profile and settings"
  (48-70). Card "Profile and settings":
  - Phones: full-screen sheet with Close X "Close profile" (index.css 1986-2021).
  - Large avatar + name. Details: "Preparing for {role} · {Focused|Comprehensive}", interview line
    (only if a date is set), "Joined {Mon YYYY}", "Wall Street Prep University".
  - Section "Preparing for", sub "Questions, your plan and Progress follow this role.", radio list of
    6 roles.
  - Section "Depth": radio "Focused" ("Always- and usually-asked questions for your role.") /
    "Comprehensive" ("Adds the questions that sometimes come up.").
  - "Dark theme" switch.
  - Placeholder name "John Doe" when none given (lib/student.ts:6).
- **Demo menu** (DemoMenu.tsx): flask button "Demo progress"; menu text "For reviewers: see the app
  partway through preparing for {role}."; "Load demo progress"; "Reset to a fresh start" (disabled
  without progress); confirm "… This replaces the progress saved in this browser." Hidden when
  `VITE_HIDE_DEMO=true`.
- **Report a problem** is NOT global: only from a question's "…" menu (section 2.7).
- Shared primitives: `Modal` = native modal dialog, Esc/backdrop close, focus trap and restore
  (shared/Modal.tsx:10-80). `DialogCard` = small card, title + Close X, width min(480, 100vw-32)
  (84-128). `ActionMenu` = "…" button (tooltip "More"), arrow-key menu (shared/ActionMenu.tsx).
- Roles (curriculum.ts:78-85): Investment Banking, Private Equity, Restructuring, Hedge Fund /
  Equity Research, Corporate FP&A, Sales & Trading.
- `RolePicker` ("Preparing for" + select "Role") appears in page headers: Progress, Questions, AI
  Coach start, Study library (hidden ≤600), Mock home (hidden ≤600). Text "Preparing for" hidden
  ≤1100 on Coach header (index.css 638-643).
- `Breadcrumb` (AI pages): back chevron "Back to Chat|Study" -> /coach on that tab; "AI Coach"
  (hidden ≤700) / place ("Chat" or "Study"); mock mode adds "/" + chip "Mock" (label sr-only ≤430);
  current page title (truncates). Study mode has no "/" before current (screenshot reads "Study All
  sessions").

---

## 2. Screens

### 2.1 Welcome / setup (components/Welcome.tsx)

Shown once per tab when landing on `/` or `/progress` without query (22-30). New user (no name,
role, goals or progress) -> Landing -> Setup; otherwise Return.

- **Landing** (159-177): h1 "Welcome to Wall Street Prep Interview Prep."; "Get started →".
- **Setup** top bar: logo + 3-segment progress "N of 3" (206-228). Actions sticky at bottom.
  1. Name (272-315): "What should we call you?", text input (max 24), hint "Saved on this device
     only. You can change it here on the welcome screen next time.", "Continue" (disabled empty),
     "Skip", "Back" (label hidden ≤400).
  2. Role (318-382): "What are you preparing for?", "It shapes your question list and your level. You
     can change it any time.", 6 radio cards (2 columns ≥sm), "Continue", "Back". Enter on a radio
     continues.
  3. Date (386-436): "When is your interview?", "Progress counts down to it, and the placement test
     plans your weeks around it.", date input (min today), "Continue", "Not sure yet", "Back". Saves
     goals and rebuilds plan.
  4. Done (438-469): "You’re set[, Name]." + "Preparing for {role}. Interview on {date}." + "Go to
     Progress →" + "Back".
- **Return** (474-578): "Welcome back[, Name]." / "Preparing for {role}."; buttons "Let’s go →",
  "Change role", "Change name" (or "Add your name"). Enter/Escape enter the app. If role never chosen:
  role view without Back, Esc blocked. Name view has "Cancel".

### 2.2 Progress (`/progress`; components/progress/ReportCard.tsx; shots 10-progress)

Outline:

1. Header row: RolePicker + ProgressMenu "…" (64-69).
   - ProgressMenu (ProgressMenu.tsx), aria "Progress actions": "Download backup", "Restore from
     backup…", "Reset progress…". Confirms: "Restore this backup?" (Restore); "Reset your progress?"
     ("This clears your drills, marks, notes, your own questions, study sessions and mock interviews
     from this browser. Download a backup first to keep a copy.", Reset); error "Couldn’t restore"
     (OK). Confirm = DialogCard 440 with Cancel + action.
2. h1 "Welcome, {first}" (first visit) / "Welcome back, {first}" + "Start with the next step below."
   / "Pick up where you left off." (70-79).
3. **Practice** (Practice.tsx, ReportCard:83): h2 "Practice"; tabs "Overview" / "Topics"; range "7
   days" / "30 days" (default) / "All time"; figures "Questions answered", "Concepts studied",
   "Active days", "Streak" (or "Last practice"); ActivityGrid (52 weeks; 26 at ≤820 container; 13 at
   ≤430) with Mon/Wed/Fri + month labels, tooltip "{Mon d} — n", arrow keys. Topics view: rows topic +
   "n questions answered · n concepts studied" + % bar. Empty: "Every question you answer and concept
   you study shows up here, one square per day." (no tabs/figures); "No practice yet" / "No practice
   in the last {range}."
4. Grid (lg: 3 cols) (84-90):
   - **Next step** (lg span 2; 167-192): title, detail, optional "· Picked by AI", primary button
     (e.g. "Start drill →").
   - **This week** (Dashboard.tsx:60-132): "Edit goals"; "{done} of {goal} questions and concepts";
     bar; "{left} to go by Saturday." / "Weekly goal reached."; interview line or link "Add your
     interview: role, bank and date"; PlanLine (below).
     - GoalsForm (137-214): "Interviewing for" (role select), "Bank" (Optional, placeholder "e.g.
       Goldman Sachs"), "Interview date", "Weekly goal" ("{n} a week"); "Cancel"/"Save"; Esc cancels.
     - PlanLine (StudyPlan.tsx; only if interview date set and not past, :36): "Building your plan…"
       | "Week {w} of {n} · {focus}" + "View plan" | "Finish the placement test ({a} of {n})" | "Plan
       the days to your interview" | "Plan it: take the placement test" (-> /progress/test).
5. **Your level** panel (93-133) + info button -> HowItWorks popover (355-434: levels and thresholds,
   Analyst 25%/6+, Associate 60%/7.5+, Managing Director …/8.5+): level name; ladder Intern /
   Analyst / Associate / Managing Director; "Goal: Managing Director." + goal text; gauges "Coverage"
   (% + "{n} of {t} always- and usually-asked questions") and "Strength" (x.x or "—", "Average latest
   score on them"). md: 2 columns.
6. Row (135-138): **Score trend** (lg span 2; ScoreTrend.tsx: aside "Average drill score by week",
   12 weekly columns, scale 0/5/10, every 4th label + "Now", live line "This week|Week of …: average x
   across n answers"; empty "Your weekly average shows up here after your first scored drill, so you
   can see whether you're improving.") + **Mock interviews** (Dashboard.tsx:251-307: "{n} completed";
   "Latest · {rel}", title, "{x.x}/10 average" (button -> that mock); empty "A realistic interview for
   your role, with feedback at the end."; button "Resume your mock interview" / "Start a mock interview
   →").
7. **Weak spots** (195-223): non-empty "Ideas you've missed on more than one question. Study them
   with the tutor." rows concept + "Study it →" -> /sessions/<id>; empty "Ideas you miss on more than
   one question show up here, each with the study session that teaches it."
8. **By topic** (142-161; TopicRow 234-352): "Each topic on your list and its next step toward
   Managing Director."; columns Topic / Level / Avg / To goal / Next step. Row: topic button (-> Your
   list on that topic); level or "Not graded"/"Not tested"; "{p} of {t} practiced" or "{x} of {y}
   sometimes asked"; tooltip "{u} of {t} concepts understood"; Avg; bar "% to goal"; action button or
   "✓ Done".

- 375: header column labels hidden, topic rows stack (container ≤701, index.css 2395-2447); RolePicker
  full width with "…" beside; activity grid 13 weeks (screenshot).
- Dialog "Your plan" (PlanDialog, `?plan`; full-screen ≤700): "Your plan to {date}"; "{n} weeks at {g}
  a week · made {date} · planned by AI" (or "planned by rules (the AI planner wasn’t available)");
  Close; summary; weeks "Week i", focus, " · this week", "{d} of {n} done" / "n sessions · n
  questions"; current week items (6 shown, "Show {n} more"/"Show fewer"), each row number + title or
  "Study: {lesson}" -> session or question `?drill=1`; footer "Retake the test", "Update plan"
  ("Updating…"), "Done".

### 2.3 Placement test (`/progress/test`; PlacementTest.tsx)

- Back "‹ Progress" (63-70).
- Start (93-189): h1 "Placement test" (ClipboardCheck icon); intro (days to date, or "Then, with your
  interview date set on Progress, …"); facts list: n questions + per-topic counts, "About an hour",
  "Out loud or typed", "Scored at the end", "Stop whenever you like" (stacks ≤700); "Start the test →"
  or "Start again" + "This replaces your test from {date}…".
- Runner (200-403): "Question {i} of {n}" (or "Scoring your last answers"), "Stop for now", progress
  bar; card "{topic short} · Always|Usually asked", timer m:ss, question h2, "Your answer" textarea
  ("Say it the way you would in the interview."), "Dictate" / "Listening · Stop", "I don’t know",
  "Submit answer →" (Cmd/Ctrl+Enter); footer "Answers save as you go. Results and your plan come at the
  end."
- Results (434-571): "Placement test results", meta line, summary card right/partly/wrong + split bar,
  plan status + "See your plan →" / "Build my plan", "By topic" rows (stopped-early note), details
  "Every answer" (rows -> question), "Retake the test", "Back to Progress".

### 2.4 Question Bank (`/questions`; QuestionBank.tsx; shots 20-questions)

Header (589-595): h1 "Questions" + RolePicker.
Tabs (599-649), in order: "Your list", "All questions" (short "All" ≤480), "My questions" ("Mine"
≤480), "Sets", "Paper LBO". 375: tabs wrap (Paper LBO on second line).

- **Your list / All questions** (list view):
  - ChapterTabs (716-739): Your list = "All topics" + topics in role order with counts; All questions
    = all topics with counts. ≤700: replaced by select "Topic" (e.g. "Accounting (65)").
  - Toolbar (746-814): ListSearch ("Search your list" / "Search all questions"); tag toggles
    "Mastered", "Weak" (with tooltips), "Starred" ("Your saved questions"); FilterMenu "Filters" +
    count badge (FilterControls.tsx): facets Frequency (Always / Usually / Sometimes only at
    Comprehensive), Difficulty (Easy / Medium / Hard), Score (Not drilled / <5 / 5–7 / 8–10); "Sort by"
    (8 options); "Clear all"; active chips with remove, "Clear all" link when >1. ≤1100 submenus open
    inline.
  - List (816-877): grouped by section; search shows topic h2 + counts, "No matches in {topic}.",
    "Also in other topics".
  - Row (QuestionRow.tsx): number, question text; meta (frequency icon+label, "Yours", difficulty),
    "Last score n/10" + dot, "Your note", "N wordings" chip (expands wordings); actions Mastered
    (crown), Star, Weak (triangle), "Open question" chevron (all 44px). Tapping the row toggles an
    inline "Ideal answer" + "Your note". ≤700: number + actions on top line, question below (index.css
    ~2318-2350).
  - Empty messages (520-575): "No starred questions yet. Star a question to save it here."; "No
    questions marked … yet. Mark one from its row in the list."; "No questions{where} match …" with
    links "Search all questions", "Clear filters".
  - Pager (925-1012): "Show [50/100/150/250/500] per page", "a–b of n", Prev / page numbers / Next.
- **My questions** (682-711): empty "No questions of your own yet" + copy + "Add question"; else "{n}
  questions, private to you" + "Add question" + list.
  - MyQuestionDialog: "Add a question" / "Edit {num}": Question, Answer, Key points (optional,
    bulleted), Difficulty, Topic (optional, "No topic"); note "Private to you and saved on this device.
    With a topic, it’s also listed there."; "Cancel" / "Add question" | "Save"; validation e.g. "Write
    the question."
- **Sets** (StudySets.tsx):
  - List (150-203): empty "No study sets yet" + copy + "Make a set with AI"; else "New set", "Make a
    set with AI", rows name + "{n} questions · Made by the Coach · {rel}".
  - Set view (77-147): "‹ All sets", h2 name, "{n} questions · Made by the Coach", "Practice in
    order", ActionMenu "Set actions": "Rename…", "Delete…"; empty "No questions in this set yet" +
    "Browse questions" + "Open any question and choose Add to set from its ⋯ menu."; missing "This set
    no longer exists".
  - Dialogs: "New set"/"Rename set" (Name, placeholder "e.g. Before Friday’s superday", Cancel/Save);
    "Delete “name”?" ("The set goes; its questions, and your marks and notes on them, stay.");
    "Add {num} to a set" (checkboxes with counts, "New set" input "Name it" + Add, Done) (263-326);
    "Make a set with AI": "What do you want to practice?" (placeholder "e.g. LBO basics for a
    first-round interview"), Questions 10/20/30, Mix "Technical" / "Full interview" / "Behavioral &
    fit", error states (unreachable / unavailable / rate limited / insufficient / stale), "Cancel",
    "Make set" ("Making your set…").
- **Paper LBO** (653-661; PaperLbo.tsx) under the same header + tabs: card h2 "Paper LBO"; timer
  "Practice time m:ss" + Running/Paused/Stopped, "New case", "Start timer"/"Pause timer"/"Resume
  timer"; "Difficulty" segmented Foundation / Standard / Advanced + blurb; save-failed alert; confirm
  "Replace your estimates with a new … case?" ("Keep working" / "Replace"); case paragraph; form
  "Estimated MOIC ×", "Estimated IRR %", hint; details "Assumptions & scoring"; "Check answer", "Show
  solution". Solution: "Solution · viewed, unscored", MOIC + Annual IRR figures, grade "Within range"
  or review, details "Show calculations" (Entry capital structure / Exit and returns tables +
  formulas), "See returns sensitivity" table (selectable cells, "Reset to base case"), "Next case".
  ≥sm: 2 columns.

### 2.5 Question page + drill (`/questions?...` open question; QuestionDetail.tsx; shots 23-question-ACC-1)

1. Top bar (237-258): "‹ Questions" (back to list); "Filters" (label hidden <640; count badge;
   popover: BrowsingLine "Browsing: scope chips — i of n · Show all in {scope}" + filter buttons +
   "Clear all"); "Contents" (label hidden <640).
2. Card:
   - Breadcrumb line: topic link / section / number; difficulty (own line at 375); "Shortcuts"
     popover (hidden <640: ←→, Space, Esc) (267-302).
   - h1 question.
   - Answer area once revealed (315-377): "Key points to remember", "Your note", chips "Full
     answer", "N wordings", "Ideal answer".
   - Action row (382-460): "Reveal answer" / "Hide answer" (full width on phones), Mastered, Star,
     Weak, "Ask Coach" (CoachMark), "…" More actions: "Leave a note" / "Edit your note", "Add to set…",
     "Report a problem"; own questions also "Edit question", "Delete question" (742-794).
   - Nav: "Back" / "i of n" / "Next" (Next turns brand-colored after reveal). <640: fixed bottom bar
     (index.css 2598-2621). Card-edge chevrons (hidden ≤700). Keys ←/→, Space/Enter, Esc.
3. Contents drawer (917-1070): "Contents", topic select, BrowsingLine, "Find a question or number",
   Starred toggle, list with topic labels, empty messages.
4. Dialogs: Note "Your note on {num}" (placeholder "What to remember, a mistake you made, how you'd
   say it…", hint, "Delete note", "Cancel", "Save"); "Delete {num}?" (own questions); Report a problem
   (ReportProblem.tsx: "Report a problem with {num}", "What’s wrong?" Incorrect answer / Unclear
   explanation / Typo or formatting / Something else, "Note (optional)" 500 chars "Leave out names
   and anything confidential.", "Cancel"/"Send" ("Sending…"), error "Couldn’t send the report. …";
   sent "Report sent. Thanks for flagging {id}." + "Done"); Add to set (2.4).
5. Coach panel / drill (CoachPanel 599-737; DrillPanel.tsx): opened by "Ask Coach" or `?drill=1`
   (autostart).
   - ≥1024: docked right, non-modal, resizable 340px..60vw (separator "Coach width"). <1024: modal
     full screen.
   - Header (565-596): CoachMark "Coach" + number (hidden <360) + "Open in AI Coach ↗" (bank
     questions only) + Close "Close Coach".
   - Messages (or VoiceView); typing "Coach is thinking".
   - Result card (723-822): "Score: n/10", "First try: n/10", debrief, help-capped note, "What you
     missed", "A stronger version would sound like:", "What do you want to do next?" -> "Try again" /
     "Study the concepts" / "Next question"; rules note "Scored without AI…". Handoff "Continue as
     study session: {lesson}".
   - Composer (AIComposer.tsx): placeholder "Type your answer…"; "+" menu "Attach question — Choose a
     different question" -> QuestionPicker "Practice a different question"; mic "Start dictation";
     "Start voice conversation" (dimmed + "Voice isn't available right now. You can keep typing." when
     off); "Send". Recording: "Cancel dictation", waveform, "Stop dictation", "Send". Voice: "Mute
     microphone", "End voice".

### 2.6 AI Coach start (`/coach`; CoachStart.tsx; shots 30-coach)

1. Header (150-157): h1 CoachMark + "AI Coach" (mark hidden ≤400); tab switch "Chat" | "Study"
   (CoachSwitch.tsx:5-8); RolePicker ("Preparing for" text hidden ≤1100). ≤700: title + role on row
   1, switch full width on row 2 (index.css 933-983).
2. Greeting h2 + p (lib/coachMode.ts):
   - Chat: "What can I help you with?" / "Ask about any question or concept. Attach a question from
     the bank so your coach sees it."
   - Study: "What do you want to learn?" / "Your tutor teaches one concept at a time and checks you
     understood it before moving on."
   - Mock (picked inside Study composer): "Practice for the real conversation." / "A realistic mock
     for {role}. Focused feedback when you finish."
3. Chat tab: suggestions (174-187) "Build a prep plan", "Quiz a weak area", "Run a mock drill"
   (switches to Study + Mock).
4. Study tab: JumpBackIn (188-208; SessionLists.tsx:31-115): while typing a query, "Matching
   sessions" rows "{n} concepts" or "No study session matches. Send it and the Coach will answer.";
   otherwise title "Jump back in" / "For you" / "A good place to start", action "See all" (-> /sessions
   or /mock-interviews), up to 3 in-progress rows (progress/next · rel) + 2 suggestions ("For you · n
   concepts" or "{time} · {difficulty}").
5. Composer (AIComposer): label "{mode} message", placeholder "Ask Coach" / "Name a topic, like
   terminal value" / "Describe the mock you want"; "+" actions: Chat/Study "Add files — Upload from
   computer", "Attach question — Choose from Questions"; Mock "Browse all interviews" (->
   /mock-interviews); attachment chips; Study tab shows SessionPicker pill (menu Chat / Study / Mock
   interview); notice "Type a topic to study, or pick a session above."
6. Footnote "AI Coach can make mistakes. Double-check important answers." (320-322).

- Send routing (98-139): Chat -> /ask; Study -> matching session or Coach; Mock -> /mock-interviews/new
  with the message.
- Tab and mode remembered in localStorage.
- 375: top bar shows New conversation icon.

### 2.7 Chat (`/ask`; CoachWorkspace.tsx; shots 31-ask)

- Breadcrumb "AI Coach / Chat" (375: back chevron + "Chat") (App.tsx:226-230).
- Body: iframe `${origin}/coach/?view=coach` (frozen Coach bundle). The chat UI inside is NOT in
  `src/` (coach/index.html + embedded.js).
- Loading: skeleton "Loading Coach".
- Offline (no origin or no ready after 15s) (95-161): CoachMark, h1 "Coach is not connected", "Open
  “Start WSP Workspace.command” in the interview folder, then reconnect. Your saved work stays on this
  computer." (file:// variant differs); pending ask "Not sent yet. It goes to the Coach when it
  reconnects:" + text; "Reconnect"; "Open the full local workspace".
- Coach can request a mock -> /mock-interviews/new.

### 2.8 Study sessions library (`/sessions`; App.tsx:300-388; shots 32-sessions)

1. Breadcrumb study "All sessions" + RolePicker (hidden ≤600) (301-305).
2. h1 "Study sessions" (306).
3. SessionsOverview (only with no query/status; SessionLists.tsx:126-231):
   - "Pick up where you left off" (aside "{n} in progress"): rows badge Study/Mock, title, next,
     progress meter, when, arrow (hidden ≤600); "Show all n"/"Show fewer"; empty "Sessions you start
     show up here."
   - "For you, from your drills and mocks": cards title, "{n} concepts", intro; empty "Nothing to
     suggest right now."
   - "Finished": check, title, meta, action ("Review n shaky concepts" / "Open" / "See feedback");
     empty "Sessions you finish show up here."
4. Toolbar: h2 "All sessions" + ListSearch "Search all sessions" (330-333).
5. ChapterTabs with counts (335-340).
6. FilterMenu facet "Status": In progress / Not started / Done; chip; Clear (343-371).
7. CurriculumSections: section title + "{c} of {n} complete"; LessonCards (icon, title, 2-line intro,
   status icon In progress/Complete, none for Not started); 2 columns at 3xl container. Empty "No
   sessions here match that filter." / "No session covers “q” yet."; search: "No matches in
   {topic}.", "Also in other topics".

### 2.9 One study session (`/sessions/<id>`; SessionView.tsx; shots 33-session-acc-fs-1)

- Breadcrumb study, current = session title; <1100: SessionSheetButton "Concept n of m" (459-461).
- Transcript: coach/student bubbles; `m` param highlights a message; typing "Coach is typing";
  custom sessions show BuildingSteps / PlanCard.
- Composer: label "Your response", placeholder "Answer in your own words" / "Ask about this
  question"; "+" actions (Add files, Attach question) only when tutored; mode label "Study"; voice.
- SessionRail (SessionRail.tsx): ≥1100 right rail 320px; <1100 side sheet 360px; ≤600 bottom sheet.
  "In this session", "{u} of {n} understood · {s} shaky", meter, concept list (current shows goal;
  shaky "Shaky, we’ll come back to it"; marks Understood / Shaky / Current / Not started), footer
  "Started {date} · n conversations", conversations list (if >1) "{date} · n messages · open", "New
  conversation" (only after the student spoke).

### 2.10 Mock interviews

- **Home** (`/mock-interviews`; MockHome.tsx; shot 34-mock-home): Breadcrumb mock "All interviews" +
  RolePicker (hidden ≤600); h1 "All interviews"; search "Find an interview"; grid of cards (title,
  detail, "{time} · {difficulty}", arrow; 2 columns at 1440) -> setup `?start=id`; empty "No
  interviews match “q”. Try a topic or interview type."
- **Setup** (`/mock-interviews/new`; MockCoordinator.tsx): Breadcrumb "Setup"; sr-only h1 "Set up a
  mock interview"; opening "Let’s set up your {role} mock interview." Chat-style steps, each a
  question card:
  - Practice: Full interview / Technical-heavy / Behavioral-heavy / Focus on specific topics (62-79);
    topics multi-select "(n always asked)" + Done.
  - Difficulty: Adaptive (recommended) / Standard / Advanced.
  - Length: Quick round / Standard length / Superday.
  - Source: Your list / What needs work / Starred / Not tried yet (disabled with reason when 0).
  - Confirm: "Start interview" / "Adjust setup" (ADJUST list 80-87).
  - QuestionCard: numbered options (keys 1-9, ↑↓, Enter), "Something else", "Skip"/"Done". Answered
    turns show "question / answer" or "Skipped: …". Busy: "Setting up your {role} interview".
  - Composer "Message the coordinator", placeholder "Describe the mock you want", "+" "Adjust
    interview setup", mode label Mock. ≤700: question card replaces the composer, toggle "Type
    instead" / "Show choices" (index.css 1347-1374).
  - Suggested start (`?start=`) jumps to confirm.
- **Run** (`/mock-interviews/<id>`; InterviewRunner.tsx): missing "This mock interview isn’t here.";
  Breadcrumb current = setup line + "Round r of R · i of n" + "End interview" ("End" ≤430) (294-312);
  details "Show interview setup"/"Hide interview setup" (round 1); transcript; "Interviewer is
  thinking"; voice view; composer "Your answer" / "Answer the interviewer" (no "+"), mode Mock.
  Superday RoundBreak: "Round r of R done", avg, "Average score across n questions", "Next up:
  {interviewer}, round …", "Start round n", "End here and see results".
- **Results** (467-554): Breadcrumb "Results"; h2 "Mock interview results"; "{date} · {role} ·
  {setupLine}"; card avg + "Average across n questions · Round i: x"; summary + "What went well" /
  "What to work on" (2 cols ≥sm) or "No questions were answered."; "Each question" rows score / asked
  / takeaway / number -> question page; "New mock interview →".

### 2.11 Resume Builder and Networking (`/resume-builder`, `/networking`; resume/ResumeBuilder.tsx; shots 40, 41)

- One iframe `${origin}/resume-builder/?theme=…` for both; view switched by postMessage (48-55). The
  editor UI is NOT in `src/` (resume-builder/ frontend); this checklist does not cover its insides.
- Status overlay (140-201), icon FileText:
  - Loading: "Opening {Resume Builder|Networking}…".
  - Unavailable (15s timeout or failure): local "{title} is not connected" + "Open “Start WSP
    Workspace.command” in the interview folder, then reconnect. Your saved resumes remain on this
    computer."; hosted (https) "{title} couldn’t finish opening" + "The editor did not finish
    opening. Retry, or open it directly. Your saved work is unchanged."; file:// variant. Buttons
    "Reconnect" + link "Open the full local workspace" / "Open editor directly". (Networking reuses
    "saved resumes" copy, screenshot 41.)
- Cross-feature: a job moved to Interviewing in the Resume Builder sets Progress interview date +
  bank (11-21, 93-106).

### 2.12 Books (`/books`; PlaceholderPage.tsx; App.tsx:293-298)

- h1 icon + "Books"; dashed card with icon, "No books loaded", blurb "Your book library is empty."

---

## 3. Easy to miss

1. New conversation lives in the 1440 sidebar and in the 375 top bar only on AI Coach pages; the 375
   menu has no New conversation.
2. 375 menu shows Pinned/History only when non-empty, max 3 rows each; 1440 always shows them as
   flyout buttons (History up to 8 inline rows).
3. Chat rows have a "…" Pin/Unpin menu; pinned rows get a pin icon.
4. Sidebar footer: profile card holds role, Depth (Focused/Comprehensive) and Dark theme; the Demo
   flask (load/reset demo progress) is beside it.
5. Cmd/Ctrl+K search palette covers sessions, mocks and chats with "Recent" when empty.
6. Progress "…" menu: backup download/restore and reset.
7. "Your plan" dialog is URL-addressable (`/progress?plan`); PlanLine only appears when an interview
   date is set.
8. Placement test is a separate route (`/progress/test`) with Start / Runner / Results.
9. Question Bank has 5 tabs including Paper LBO; tab short names ≤480; Topic select ≤700.
10. My questions + Sets (with AI set maker and Add to set from the question "…").
11. Report a problem only in the question "…" menu.
12. Question rows expand inline answers; question page has Contents drawer, Filters popover,
    Shortcuts, fixed bottom nav on phones.
13. Coach drill panel: docked + resizable ≥1024, full-screen modal below; `?drill=1` autostarts.
14. AI Coach has 2 tabs (Chat, Study); Mock is a mode inside the Study composer pill, not a tab.
15. Study breadcrumb lacks "/" before the current title; mock breadcrumb has it.
16. /ask, Resume Builder and Networking are iframes with "not connected" offline states and a
    Reconnect action.
17. Study library: Overview blocks disappear when searching or filtering.
18. Session rail: right rail ≥1100, side sheet <1100, bottom sheet ≤600, opened via "Concept n of m".
19. Mock setup on phones swaps the composer for the choice card ("Type instead"/"Show choices").
20. Superday mocks have round breaks; results link each question to its question page.
21. Welcome flow shows once per tab on `/` or `/progress`; Return view lets the user change role/name.
22. Resume Builder can set the Progress interview date and bank.
23. Switched-off features exist in code (App.tsx:59-63: Build your own session, RolePriority,
    HowCoachingWorks) and `SHOW_SESSIONS=false` on the question page: do not port them.
