# Web fixes in the native app

The native app matches the web app screen by screen (see `swift-architecture.md` sections 1
and 7). The one exception: where the web is actually broken at its reference size (Mobile
375 px for iPhone, Laptop L 1440 × 900 for iPad and Mac), such as clipped or overlapping
content, tap targets under 44 pt, or text that wraps badly, the native screen fixes it with the
smallest change that keeps the look. Every such fix is listed here for the owner to review.
Anything that looks different for any other reason is a bug.

| Screen | Web file:line | Size | Reference shot | What breaks on the web | What the native app does | Native file |
| --- | --- | --- | --- | --- | --- | --- |
| Question page | src/components/questions/QuestionDetail.tsx:118 | Any size | laptop-l/*/23-question-ACC-1.png, mobile/*/23-question-ACC-1.png | A link to a question outside its linked topic (for example /questions/ACC-5?topic=valuation) gives index -1, and the page breaks. | Walks that question alone: "1 of 1", with Back and Next off. | Apple/Features/Questions/QuestionDetailView.swift:642 |
| Questions list, view tabs | src/components/questions/QuestionBank.tsx:599-606 | Mobile 375 | mobile/*/20-questions.png | The five tabs are meant to fit one line, but Paper LBO wraps onto a second line under Your list. | Keeps the tabs on one line; they scroll sideways only when they can't fit (accessibility sizes). | Apple/Features/Questions/QuestionBankView.swift:594 |
| Questions list, toolbar | src/components/questions/QuestionBank.tsx:752 | Mobile 375 at 200% zoom | mobile/*/20-questions.png | Mastered, Weak and Starred are one group that never wraps, so at 200% zoom on a phone it runs past the screen's edge. | Each toggle wraps on its own, with the Filters button after them. | Apple/Features/Questions/QuestionBankView.swift:879 |
| Question page, Filters panel | src/index.css:2252-2263, 2281 | Laptop L (iPad, touch) | laptop-l/*/23-question-ACC-1.png | The .filter-options groups stay 30 px tall with overflow hidden while touch buttons are 44 px, so the buttons are clipped and their labels sit off-center. | The groups are 44 pt tall on iPad; 30 pt on the Mac. | Apple/Features/Questions/FilterControls.swift:1055 |
| AI Coach Sessions lists (Jump back in, Study sessions library) | src/data/sessionItems.ts:62; src/data/mock.ts:38 | Any size | laptop-l/*/30-coach.png, laptop-l/*/32-sessions.png, mobile/*/30-coach.png, mobile/*/32-sessions.png | A stored mock whose length is not quick, interview or superday throws, and the whole list fails to render. | Reads such a mock with the default length (Interview, 15 questions) and lists it. | Apple/Shared/Logic/SessionItems.swift:107 |
| Mock run, Superday | src/components/mock/InterviewRunner.tsx:153-157 | Any size | none | After a round's last answer the web checks the round that just ended for a question, which is always used up, so every Superday ends after round one. The round break and rounds 2 to 4 can't be reached. | Checks whether the next round has a question, so the break shows and all rounds run. | Apple/Features/Mock/InterviewRunnerView.swift:268 |
| Mock run, interview setup | src/index.css:535-541 | Mobile 375 | none | The "Show interview setup" summary is 36 px tall, under 44. | 44 pt on iPhone and iPad; 36 on the Mac. | Apple/Features/Mock/InterviewRunnerView.swift:631 |
| Progress, By topic | src/components/report/ReportCard.tsx:289-295 | Mobile 375 and any touch screen | mobile/*/10-progress.png | "N of M concepts understood" is a span about 14 px tall. The touch rule covers only buttons, selects and inputs, so it stays under 44. | The line gets a 44 pt tall tap area on iPhone and iPad, with the same look and layout. The Mac keeps the line's height. | Apple/Features/Progress/ReportCardView.swift:977 |
| Placement test results, Every answer | src/components/report/PlacementTest.tsx:517 | Mobile 375 | none | The summary is not a button, so the touch rule skips it and it stays 36 px tall. | 44 pt on iPhone and iPad; 36 on the Mac. | Apple/Features/Progress/PlacementTestView.swift:769 |
| Study session, no AI and failed tutor reply | src/components/session/SessionView.tsx:144, 351-352, 397-398; src/data/sessions.ts:31-45, 106-146 | Any size | none | With no AI, the web plays a scripted opener (lesson acc-fsa-1 also seeds a student line) and answers each turn with one of four canned coach replies. It saves these as a real conversation, so the lesson shows In progress and appears in Search and Recent. A failed tutor call also falls back to a canned line. | Owner decision 28: with no gateway set, the session shows the Chat's not-connected state (Coach mark, "Coach is not connected", the Chat's copy, the start screen's held message, Reconnect) and sends and saves nothing. With a gateway set, a failed tutor call (the opening or a reply) shows the Chat's failed-reply row ("Coach could not complete this request.") with Retry response, which sends the same turn again. | Apple/Features/Study/SessionView.swift:694 |

Reference shots are in `/mnt/project-files/web-reference/` (`*` is `light` or `dark`). They were
taken for a new student with no progress, so a shot shows the screen, not always the broken state.

Not listed: buttons, selects and inputs that the web's touch rule (`src/index.css:2251-2262`)
already makes 44 px at 700 px and below and on any touch screen. Native follows that rule: 44 pt
on iPhone and iPad, the web's own size on the Mac.

## Navigation changes

clemente (2026-10-15): "The idea is to have the web app as a mobile app, that means that the
features should be the same. However, if the navigation is different because Apple iOS guide and
it improves the flow of the app you should do that." So the features are the web's, and where
Apple's guidelines call for a different way to move through them, the native app takes it. Every
web feature stays reachable. Each change is listed here and in its screen file's header.

| Where | On the web | In the native app | Why it flows better | Native file |
| --- | --- | --- | --- | --- |
| iPhone, whole app | A top bar with a menu button; the sidebar slides in over the page | A bottom tab bar: Progress, Questions, AI Coach, Search, More | The destinations are one tap away within thumb reach, as in every iPhone app (HIG tab bars) | Apple/Platform/AppShell.swift |
| iPhone, Search | The ⌘K search dialog over the page, opened from the menu | Its own tab, with Pinned and History under the field; the field sits in the bottom glass bar, focused as the tab opens | Search is a destination on iOS (the tab bar's search tab), within thumb reach; the chats it finds are listed there too | Apple/Platform/AppShell.swift, Apple/Features/Search/SearchView.swift |
| iPhone, Resume Builder, Networking, Books | Rows in the slide-in menu | Rows at the top of the More tab, then the profile and settings | Five tabs at most; the rest goes under More, as iOS does | Apple/Platform/AppShell.swift |
| iPhone, More | Closing the menu forgets the page | More reopens on the page left open; tapping More again returns to its list | Tabs keep their place on iOS, and a second tap goes back to the top | Apple/Platform/AppShell.swift |
| iPhone, AI Coach pages | The in-page breadcrumb ("AI Coach / Chat") | The navigation bar: Back and the page title, with swipe back | The system back button and edge swipe are how iPhone users go back | Apple/Shared/Components/Breadcrumb.swift |
| iPhone, AI Coach Back | Back always jumps to the AI Coach start screen ("Back to Study") | The system back button at every depth: it pops one level (a study session to the Study library, a mock to Mock interviews), its long-press lists the stack, and the edge swipe works (owner question 15, changed) | Apple's guidelines: let people swipe back; one level per Back is what the bar shows | Apple/Shared/Components/Breadcrumb.swift |
| Mac and iPad keyboard | The sidebar's rows, by pointer or Tab | Also ⌘1 to ⌘6 in a View menu, in the sidebar's order | The standard Mac way to reach a window's sections; the same destinations | Apple/App/WSPPrepApp.swift |
| iPhone, New conversation | In the phone top bar on AI Coach pages | A toolbar button on every AI Coach screen | The same place, in the system's bar | Apple/Platform/AppShell.swift |
| iPhone, Paper LBO | A tab that swaps the page below the tabs | Pushed as its own screen from the tab, with Back to the list | A tool with its own steps reads as a screen; Back returns to the list where it was | Apple/Features/Questions/QuestionBankView.swift |
| iPhone, Filters, Contents, dialogs | Menus and dialogs over the page | Sheets with detents; a sheet's actions sit in its toolbar | Sheets are iOS's way to show a task over a page and dismiss it with a swipe (owner questions 8 and 10) | Apple/Features/Questions/ |
| iPhone, Progress order | The 13-week practice grid comes first | Recommended next step and This week come first, then the grid (clemente chose it on the reviewer's card, 2026-10-15); iPad and Mac keep the web's order | The primary action sits on the first screen, not under the tab bar | Apple/Features/Progress/ReportCardView.swift |
| Placement test, Retake | Opens the start page over the results; Back shows the results again | The start page replaces the results; Back goes to Progress (owner question 32) | No second copy of the test waits under the new one | Apple/Features/Progress/PlacementTestView.swift |
| Paper LBO, New case with estimates typed | An inline group in the card: "Replace your estimates with a new case?", Keep working, Replace | A system alert with the same question and buttons; Keep working is its cancel (Escape on a keyboard) and gives focus back to the button that asked | Confirmations are system alerts in the native app; the card's content no longer shifts down to make room | Apple/Features/Questions/PaperLboView.swift |
| AI Coach, Study session type picker | A menu of Chat, Study and Mock interview; Chat switches to the Chat tab | A menu of Study and Mock interview | clemente (2026-10-15): the picker chooses a session type, and the Chat/Study switch above it is the way to the Chat | Apple/Features/Coach/ModePicker.swift |
| Welcome, interview date | A date input, empty until the student types or picks a day; Continue waits for it | The system calendar shown inline, from today on; nothing is saved until the student picks a day, so Continue still waits | SwiftUI's date picker always shows a day, so the step writes only the student's own pick; today itself is picked by choosing another day first | Apple/Features/Welcome/WelcomeView.swift |
