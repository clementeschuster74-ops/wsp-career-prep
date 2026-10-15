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
| Questions list, view tabs | src/components/questions/QuestionBank.tsx:599-606 | Mobile 375 | mobile/*/20-questions.png | The five tabs are meant to fit one line, but Paper LBO wraps onto a second line under Your list. | Keeps the tabs on one line; they scroll sideways only when they can't fit (accessibility sizes). | Apple/Features/Questions/QuestionBankView.swift:578 |
| Question page, Filters panel | src/index.css:2252-2263, 2281 | Laptop L (iPad, touch) | laptop-l/*/23-question-ACC-1.png | The .filter-options groups stay 30 px tall with overflow hidden while touch buttons are 44 px, so the buttons are clipped and their labels sit off-center. | The groups are 44 pt tall on iPad; 30 pt on the Mac. | Apple/Features/Questions/FilterControls.swift:1055 |
| AI Coach Sessions lists (Jump back in, Study sessions library) | src/data/sessionItems.ts:62; src/data/mock.ts:38 | Any size | laptop-l/*/30-coach.png, laptop-l/*/32-sessions.png, mobile/*/30-coach.png, mobile/*/32-sessions.png | A stored mock whose length is not quick, interview or superday throws, and the whole list fails to render. | Reads such a mock with the default length (Interview, 15 questions) and lists it. | Apple/Shared/Logic/SessionItems.swift:107 |
| Mock run, Superday | src/components/mock/InterviewRunner.tsx:153-157 | Any size | none | After a round's last answer the web checks the round that just ended for a question, which is always used up, so every Superday ends after round one. The round break and rounds 2 to 4 can't be reached. | Checks whether the next round has a question, so the break shows and all rounds run. | Apple/Features/Mock/InterviewRunnerView.swift:268 |
| Mock run, interview setup | src/index.css:535-541 | Mobile 375 | none | The "Show interview setup" summary is 36 px tall, under 44. | 44 pt on iPhone and iPad; 36 on the Mac. | Apple/Features/Mock/InterviewRunnerView.swift:631 |
| Progress, By topic | src/components/report/ReportCard.tsx:289-295 | Mobile 375 and any touch screen | mobile/*/10-progress.png | "N of M concepts understood" is a span about 14 px tall. The touch rule covers only buttons, selects and inputs, so it stays under 44. | The line gets a 44 pt tall tap area on iPhone and iPad, with the same look and layout. The Mac keeps the line's height. | Apple/Features/Progress/ReportCardView.swift:977 |
| Placement test results, Every answer | src/components/report/PlacementTest.tsx:517 | Mobile 375 | none | The summary is not a button, so the touch rule skips it and it stays 36 px tall. | 44 pt on iPhone and iPad; 36 on the Mac. | Apple/Features/Progress/PlacementTestView.swift:769 |

Reference shots are in `/mnt/project-files/web-reference/` (`*` is `light` or `dark`). They were
taken for a new student with no progress, so a shot shows the screen, not always the broken state.

Not listed: buttons, selects and inputs that the web's touch rule (`src/index.css:2251-2262`)
already makes 44 px at 700 px and below and on any touch screen. Native follows that rule: 44 pt
on iPhone and iPad, the web's own size on the Mac.
