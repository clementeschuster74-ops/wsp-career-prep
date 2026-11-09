# Port map: every web file to its SwiftUI home

One row per file under `src/` (the web app, the spec). Generated from the source on 2026-10-14 against `career-workspace-release` as copied into this repo; the coordination contract every port follows is `Apple/docs/swift-architecture.md`.

**Kinds:** **port** = one agent rewrites it in Swift; **extend** = phase 1a already ported part of it, the agent adds the rest to the same file; **done** = phase 1a ported it with parity tests; **covered** = another file's port includes it (named); **n/a** = web plumbing with a native system equivalent; **off on web** = present in the repo but switched off on the web, kept off natively (FEATURES.md says so); **deferred** = out of scope this round per `Apple/HANDOFF.md`, still in FEATURES.md.

**Waves:** port and extend files run in three dependency waves, so every file can read the Swift of what it imports: wave 1 = logic, stores and leaf views; wave 2 = views and logic built on them; wave 3 = the screens at the top. Paths are relative to `Apple/`.

## Summary

| Kind | Files |
|---|---|
| port | 90 |
| extend | 4 |
| done (phase 1a) | 5 |
| covered | 10 |
| n/a | 6 |
| off on web | 5 |
| deferred | 6 |
| bundled data (JSON and chapter files, below) | 59 |
| tests (ported with their source file, below) | 58 |

## Shell

| Web file | Lines | Kind | Swift target | Phase | Wave | FEATURES rows | Web tests | Imports (ported) | Note |
|---|---|---|---|---|---|---|---|---|---|
| `src/App.tsx` | 394 | port | `Platform/AppShell.swift` | 0 | 3 | SH-01, SH-05, SH-06, SH-13, SH-33, SH-34 +16 | App.test.tsx | components/home/ChapterTabs, components/home/CurriculumSections, data/sessionStatus, components/questions/FilterControls, data/curriculum, components/coach/CoachWorkspace, components/coach/CoachStart, components/shared/Breadcrumb, components/shared/RolePicker, components/search/SearchDialog, components/session/SessionView, components/sidebar/Sidebar, data/nav, data/sessions, lib/lastPlace, lib/coachMode, lib/coachBridge, lib/router, lib/routes |  |
| `src/assets/wsp-logo-dark.svg` | 106 | covered | App/Assets.xcassets/Logo.imageset (dark appearance) | 0 |  |  |  |  | Ported with wsp-logo.svg by one agent. |
| `src/assets/wsp-logo.svg` | 105 | port | `App/Assets.xcassets/Logo.imageset` | 0 | 1 |  |  |  |  |
| `src/components/home/PlaceholderPage.tsx` | 29 | port | `Shared/Components/PlaceholderPage.swift` | 5 | 3 | RB-13, RB-14 |  |  | Books: "No books loaded" (App.tsx:292-298). |
| `src/components/resume/ResumeBuilder.tsx` | 222 | port | `Features/Resume/ResumeBuilderView.swift` | 5 | 3 | RB-02, RB-03, RB-04, RB-05, RB-06, RB-07 +4 | ResumeBuilder.test.tsx | lib/router, lib/goals, lib/role, data/progress, lib/utils, components/shared/buttons | Resume Builder and Networking: the gateway editor in a web view, or its not-connected state. |
| `src/components/shared/ActionMenu.tsx` | 107 | n/a |  |  |  | X-17 |  | components/questions/MetaIcons, lib/utils | The "…" menu; SwiftUI Menu and context menus. |
| `src/components/shared/CoachMark.tsx` | 27 | port | `Shared/Components/CoachMark.swift` | 0 | 1 | SH-04 |  | lib/utils |  |
| `src/components/shared/ListSearch.tsx` | 39 | n/a |  |  |  | Q-08, SR-02, X-13 |  |  | Search field; `.searchable` in each list. |
| `src/components/shared/Modal.tsx` | 129 | n/a |  |  |  | SR-01, X-15, X-16, X-64 |  | lib/utils | Dialog chrome; SwiftUI sheets and alerts. |
| `src/components/shared/Skeleton.tsx` | 30 | n/a |  |  |  | X-18 |  | lib/utils | Loading bars; `.redacted(reason: .placeholder)` where a view loads. |
| `src/components/shared/buttons.ts` | 16 | port | `Shared/Design/ButtonStyles.swift` | 0 | 1 | X-19 |  |  |  |
| `src/components/sidebar/DemoMenu.tsx` | 95 | deferred |  |  |  | SD-20, SD-21, SD-22 |  | data/progress, lib/role, lib/utils | Loads made-up demo progress for reviewers; the native rules forbid fake data. Needs the owner's sign-off to drop or keep. |
| `src/components/sidebar/ProfileMenu.tsx` | 225 | port | `Features/More/ProfileMenu.swift` | 3 | 1 | SD-01, SD-03, SD-04, SD-05, SD-06, SD-08 +1 |  | data/curriculum, lib/goals, lib/role, lib/student, lib/theme, lib/utils |  |
| `src/components/sidebar/Sidebar.tsx` | 725 | port | `Platform/Sidebar.swift` | 0 | 2 | SH-03, SH-04, SH-07, SH-08, SH-10, SH-11 +22 | Sidebar.test.tsx | components/shared/CoachMark, assets/wsp-logo.svg, data/nav, lib/utils, data/coachChats, data/historySearch, data/progress, lib/coachBridge, lib/coachMode, lib/router, components/sidebar/ProfileMenu, lib/routes |  |
| `src/data/demo.ts` | 182 | deferred |  |  |  | SD-21 | demo.test.ts | data/curriculum, data/drill, data/progress, data/syllabus, lib/utils | Made-up demo progress for reviewers; the native rules forbid fake data. Needs the owner's sign-off. |
| `src/data/lessons.ts` | 29 | covered | `Shared/Content/Content.swift` | 0 |  |  |  |  | Lesson and Section types; Catalog has them. |
| `src/data/manifest.json` | 121 | covered | `Apple/scripts/sync-content.sh` | 0 |  |  |  |  | The content check in the build phase. |
| `src/data/nav.ts` | 68 | port | Platform/Nav.swift (Page is in Platform/Navigation.swift) | 0 | 1 | SH-02, SH-03, RB-01, RB-11, RB-13 |  |  |  |
| `src/data/questionCatalog.ts` | 33 | covered | `Shared/Content/Content.swift` | 0 |  |  |  | data/curriculum | Catalog indexes the bank. |
| `src/data/questionIndex.ts` | 14 | covered | `Shared/Content/Content.swift` | 0 |  |  |  | data/progress | Catalog lookups; own questions come from ProgressStore. |
| `src/index.css` | 2744 | covered | `Shared/Design/Tokens.swift`, `Typography.swift`, `Motion.swift` | 0 |  | SH-08, SH-09, SH-17, P-12, P-63, X-20 |  |  | Tokens, type and motion are ported (phase 0, TokenTests); component styles are rebuilt in each view. |
| `src/lib/dismiss.ts` | 26 | n/a |  |  |  |  |  |  | Outside-click and Escape dismissal; system menus, sheets and popovers do this. |
| `src/lib/lastPlace.ts` | 56 | port | Platform/LastPlace.swift (Router keeps each destination's stack) | 0 | 2 | SH-05, SH-41, SD-41 |  | lib/router, data/nav, lib/routes |  |
| `src/lib/motion.ts` | 113 | covered | `Shared/Design/Motion.swift` | 0 |  |  | motion.test.ts |  | DOM animation helpers; Motion.swift (phase 0) names the same springs, and sliding indicators are matchedGeometryEffect. |
| `src/lib/router.ts` | 47 | port | `Platform/DeepLinks.swift` | 0 | 1 | SH-35, SH-37, SH-38 | router.test.js |  |  |
| `src/lib/routes.ts` | 177 | port | `Platform/Routes.swift` | 0 | 2 | SH-35, SH-36, P-01, Q-04 |  | data/curriculum, data/nav, lib/coachBridge |  |
| `src/lib/theme.ts` | 29 | port | `Shared/Persistence/AppearanceStore.swift` | 0 | 1 | SD-06, SD-07, X-59 |  |  |  |
| `src/lib/workspace.ts` | 11 | n/a |  |  |  |  |  |  | Detects the iframe modules and file:// mode; native reaches the gateway through APIClient. |
| `src/main.tsx` | 52 | port | `App/WSPPrepApp.swift`, `Platform/RootView.swift` | 0 | 3 | X-21, X-22 | main.test.tsx | App, components/Welcome |  |

## Questions

| Web file | Lines | Kind | Swift target | Phase | Wave | FEATURES rows | Web tests | Imports (ported) | Note |
|---|---|---|---|---|---|---|---|---|---|
| `src/components/home/ChapterTabs.tsx` | 82 | port | `Shared/Components/ChapterTabs.swift` | 1 | 1 | Q-06, X-12 |  | data/curriculum, lib/utils |  |
| `src/components/questions/AnswerText.tsx` | 16 | port | `Shared/Components/AnswerText.swift` | 1 | 1 | Q-101 |  | lib/utils |  |
| `src/components/questions/FilterControls.tsx` | 425 | port | `Features/Questions/FilterControls.swift` | 1 | 2 | Q-13, Q-19, Q-20, Q-21 | FilterControls.test.tsx | lib/utils, components/questions/MetaIcons |  |
| `src/components/questions/KeyPoints.tsx` | 36 | port | `Shared/Components/KeyPoints.swift` | 1 | 1 | Q-61 |  |  |  |
| `src/components/questions/MetaIcons.tsx` | 331 | port | `Shared/Components/MetaIcons.swift` | 1 | 2 | Q-14, Q-25, Q-99, Q-100, X-14 |  | data/progress, lib/utils, components/shared/buttons |  |
| `src/components/questions/MyQuestionDialog.tsx` | 235 | port | `Features/Questions/MyQuestionSheet.swift` | 1 | 2 | Q-36, Q-37, Q-38, Q-39, Q-98 |  | components/shared/buttons, data/curriculum, data/progress, lib/utils |  |
| `src/components/questions/PaperLbo.tsx` | 727 | port | `Features/Questions/PaperLboView.swift` | 1 | 1 | Q-80, Q-81, Q-82, Q-83, Q-84, Q-85 +7 |  | lib/paperLbo, components/shared/buttons, lib/utils |  |
| `src/components/questions/QuestionBank.tsx` | 1038 | port | `Features/Questions/QuestionBankView.swift` | 1 | 3 | Q-01, Q-02, Q-03, Q-05, Q-06, Q-07 +24 |  | components/home/ChapterTabs, components/shared/RolePicker, lib/role, components/questions/MetaIcons, components/questions/QuestionDetail, components/questions/QuestionRow, components/questions/StudySets, components/questions/YourList, components/questions/MyQuestionDialog, components/questions/PaperLbo, components/shared/buttons, components/questions/FilterControls, data/curriculum, data/focus, data/progress, lib/router, lib/routes, lib/utils |  |
| `src/components/questions/QuestionDetail.tsx` | 1229 | port | `Features/Questions/QuestionDetailView.swift` | 1 | 3 | Q-40, Q-53, Q-54, Q-55, Q-56, Q-57 +19 | QuestionDetail.test.tsx, QuestionDetail.voice.test.tsx | data/curriculum, data/progress, data/sessions, lib/coachBridge, lib/drillMode, lib/utils, components/shared/buttons, components/questions/AnswerText, components/shared/CoachMark, components/questions/DrillPanel, components/questions/MetaIcons, components/questions/KeyPoints, components/questions/ReportProblem, components/questions/MyQuestionDialog, components/report/ProgressMenu, components/questions/StudySets |  |
| `src/components/questions/QuestionRow.tsx` | 211 | port | `Features/Questions/QuestionRow.swift` | 1 | 2 | Q-23, Q-24, Q-25, Q-26, Q-27, Q-100 |  | data/progress, lib/utils, components/questions/MetaIcons, components/questions/AnswerText |  |
| `src/components/questions/ReportProblem.tsx` | 205 | port | `Features/Questions/ReportProblemSheet.swift` | 2 | 1 | Q-76, Q-77, Q-78, Q-79 | ReportProblem.test.tsx | lib/utils, components/shared/buttons |  |
| `src/components/questions/StudySets.tsx` | 507 | port | `Features/Questions/StudySetsView.swift` | 1 | 3 | Q-41, Q-42, Q-43, Q-44, Q-45, Q-46 +5 | StudySets.test.tsx | components/questions/YourList, components/shared/CoachMark, components/shared/buttons, components/report/ProgressMenu, data/progress, lib/role, lib/router, lib/routes, lib/utils |  |
| `src/components/questions/YourList.tsx` | 70 | port | `Features/Questions/YourListView.swift` | 1 | 2 |  |  | components/questions/QuestionRow, data/curriculum, data/progress, lib/role |  |
| `src/components/shared/RolePicker.tsx` | 32 | port | none: the role is chosen in `Features/More/ProfileMenu.swift` (clemente, 2026-10-15) | 1 | 1 | SD-10 |  | data/curriculum, lib/role |  |
| `src/data/curriculum.ts` | 167 | extend | `Shared/Logic/Curriculum.swift` | 1 | 1 | X-03, X-08 |  |  |  |
| `src/data/matching.ts` | 75 | done | `Shared/Logic/Matching.swift` | 1 |  |  |  | data/curriculum | Phase 1a, with parity tests. |
| `src/data/progress.ts` | 1053 | extend | `Shared/Logic/Progress.swift`, `Shared/Persistence/ProgressStore.swift` | 1 | 1 | Q-17, Q-26, Q-39, Q-40, Q-60, D-04 +22 | progress.ssr.test.ts, progress.storage.test.ts, progress.test.ts | data/curriculum, data/drill, data/planSchema, data/syllabus |  |
| `src/data/questionMeta.ts` | 89 | done | `Shared/Logic/QuestionMeta.swift` | 1 |  | Q-17, X-02, X-06 |  |  | Phase 1a, with parity tests. |
| `src/data/questionOrder.ts` | 44 | done | `Shared/Logic/QuestionOrder.swift` | 1 |  | Q-18 | questionOrder.test.ts | data/curriculum, data/progress, lib/role | Phase 1a, with parity tests. |
| `src/data/questions.ts` | 37 | done | `Shared/Logic/Questions.swift` | 1 |  | Q-08, SR-02 |  | data/progress, lib/utils | Phase 1a, with parity tests. |
| `src/data/relevance.ts` | 100 | done | `Shared/Logic/Relevance.swift` | 1 |  | Q-05, Q-07, X-06, X-07, X-09 | relevance.test.ts | data/curriculum, data/focus, data/syllabus, lib/role | Phase 1a, with parity tests. |
| `src/lib/paperLbo.ts` | 352 | port | `Shared/Logic/PaperLbo.swift` | 1 | 1 | Q-81, Q-91 | paperLbo.test.ts |  |  |
| `src/lib/role.ts` | 70 | port | `Shared/Persistence/RoleStore.swift` | 1 | 1 | W-18, SD-04, SD-05, X-03, X-04, X-05 |  | data/curriculum |  |
| `src/lib/utils.ts` | 69 | extend | `Shared/Logic/Utils.swift` | 1 | 1 | SH-28 | utils.test.ts |  |  |

## Drill

| Web file | Lines | Kind | Swift target | Phase | Wave | FEATURES rows | Web tests | Imports (ported) | Note |
|---|---|---|---|---|---|---|---|---|---|
| `src/components/questions/DrillPanel.tsx` | 824 | port | `Features/Drill/DrillPanel.swift` | 2 | 2 | D-03, D-04, D-06, D-07, D-08, D-09 +16 | DrillPanel.ai.test.tsx, DrillPanel.storage.test.tsx, DrillPanel.stuck.test.tsx, DrillPanel.test.tsx | data/drill, data/focus, data/progress, data/sessions, data/syllabus, lib/sessionAI, lib/drillAI, lib/speech, lib/utils, components/shared/buttons, lib/composerDraft, components/shared/AIComposer, components/shared/CoachMark, components/questions/AnswerText, components/shared/VoiceView, lib/drillMode |  |
| `src/components/questions/Orb.css` | 106 | covered | `Shared/Components/Orb.swift` | 2 |  | X-65 |  |  | Ported with Orb.tsx. |
| `src/components/questions/Orb.tsx` | 42 | port | `Shared/Components/Orb.swift` | 2 | 1 | D-08, X-65 |  | lib/orb |  |
| `src/components/shared/AIComposer.css` | 402 | covered | `Shared/Components/AIComposer.swift` | 2 |  | X-40 |  |  | Ported with AIComposer.tsx. |
| `src/components/shared/AIComposer.tsx` | 628 | port | `Shared/Components/AIComposer.swift` | 2 | 2 | D-11, X-23, X-24, X-25, X-26, X-27 +10 | AIComposer.test.tsx | lib/coachBridge, lib/speech, lib/waveform |  |
| `src/components/shared/VoiceView.tsx` | 108 | port | `Shared/Components/VoiceView.swift` | 2 | 1 | X-43, X-44 |  | lib/utils, lib/orb, components/questions/Orb |  |
| `src/data/aiReplies.ts` | 114 | port | `Shared/Networking/AIReplies.swift` | 2 | 1 |  |  |  |  |
| `src/data/drill.ts` | 221 | extend | `Shared/Logic/Drill.swift` | 2 | 1 | D-16, D-17, D-18, D-19, D-20 | drill.test.ts | lib/utils |  |
| `src/lib/aiTransport.ts` | 71 | port | `Shared/Networking/APIClient.swift`, `Features/More/GatewaySettingsView.swift` | 2 | 1 | X-52, X-53 |  |  |  |
| `src/lib/composerDraft.ts` | 32 | port | `Shared/Persistence/DraftStore.swift` | 2 | 1 | S-27, SD-41, X-42 | composerDraft.test.tsx |  |  |
| `src/lib/drillAI.ts` | 76 | port | `Shared/Networking/DrillAI.swift` | 2 | 2 | X-53 | drillAI.loading.test.ts | lib/aiTransport, data/aiReplies, data/drill, data/progress |  |
| `src/lib/drillMode.ts` | 28 | port | `Features/Drill/DrillMode.swift` | 2 | 1 | D-05, D-11 |  | lib/speech |  |
| `src/lib/orb.ts` | 20 | port | `Shared/Speech/OrbPace.swift` | 2 | 1 |  |  |  |  |
| `src/lib/ownerFetch.ts` | 29 | covered | `Shared/Networking/APIClient.swift` | 2 |  | X-58 | ownerFetch.test.ts |  | The owner key header; ported with aiTransport.ts (Keychain, gateway paths only, no redirects). |
| `src/lib/speech.ts` | 260 | port | `Shared/Speech/Speech.swift` | 2 | 1 | X-29, X-34 | speech.test.ts |  |  |
| `src/lib/waveform.ts` | 123 | port | `Shared/Speech/Waveform.swift` | 2 | 1 | X-28 |  |  |  |

## Progress

| Web file | Lines | Kind | Swift target | Phase | Wave | FEATURES rows | Web tests | Imports (ported) | Note |
|---|---|---|---|---|---|---|---|---|---|
| `src/components/Welcome.tsx` | 579 | port | `Features/Welcome/WelcomeView.swift` | 3 | 2 | W-01, W-02, W-03, W-04, W-05, W-06 +15 | Welcome.test.tsx | assets/wsp-logo.svg, components/shared/buttons, data/curriculum, data/progress, lib/goals, lib/learner, lib/role, lib/router, lib/routes, lib/utils |  |
| `src/components/report/Dashboard.tsx` | 316 | port | `Features/Progress/DashboardView.swift` | 3 | 3 | P-24, P-25, P-26, P-27, P-28, P-29 +4 |  | data/activity, data/progress, data/plan, data/curriculum, lib/goals, lib/role, lib/router, lib/routes, lib/utils, components/shared/buttons, components/report/StudyPlan |  |
| `src/components/report/PlacementTest.tsx` | 572 | port | `Features/Progress/PlacementTestView.swift` | 3 | 3 | P-66, P-67, P-69, P-70, P-71, P-72 +12 | PlacementTest.race.test.tsx | data/curriculum, data/drill, lib/goals, data/placement, data/plan, data/planSchema, data/progress, lib/drillAI, lib/role, lib/router, lib/routes, lib/speech, lib/utils, components/report/Dashboard, components/shared/buttons |  |
| `src/components/report/Practice.tsx` | 376 | port | `Features/Progress/PracticeView.swift` | 3 | 2 | P-05, P-06, P-07, P-08, P-09, P-11 +6 | Practice.test.tsx | data/activity, data/progress, lib/router, lib/utils |  |
| `src/components/report/ProgressMenu.tsx` | 139 | port | `Features/Progress/ProgressMenu.swift` | 3 | 2 | SD-12, SD-13, SD-14, SD-15, SD-16, SD-18 +1 |  | data/progress, components/shared/buttons, lib/utils |  |
| `src/components/report/ReportCard.tsx` | 518 | port | `Features/Progress/ReportCardView.swift` | 3 | 3 | P-01, P-02, P-03, P-04, P-17, P-44 +12 | ReportCard.test.tsx | data/curriculum, data/focus, data/nextStep, data/progress, lib/weakLessons, lib/routes, components/report/Dashboard, components/shared/buttons, components/report/PlacementTest, components/report/ProgressMenu, components/report/Practice, components/report/ScoreTrend, data/readiness, lib/role, components/questions/MetaIcons, components/shared/RolePicker, lib/router, lib/goals, lib/student, lib/utils |  |
| `src/components/report/ScoreTrend.tsx` | 131 | port | `Features/Progress/ScoreTrendView.swift` | 3 | 3 | P-50, P-51, P-52 |  | data/activity, data/progress, components/report/Dashboard |  |
| `src/components/report/StudyPlan.tsx` | 268 | port | `Features/Progress/StudyPlanView.swift` | 3 | 3 | P-31, P-32, P-33, P-34, P-35, P-36 +5 |  | data/placement, data/plan, data/progress, data/sessions, components/shared/buttons, lib/goals, lib/role, lib/router, lib/routes, lib/utils |  |
| `src/data/activity.ts` | 143 | port | `Shared/Logic/Activity.swift` | 3 | 2 | P-10, P-14 | activity.test.ts | data/curriculum, data/drill, data/progress, data/sessions |  |
| `src/data/focus.ts` | 265 | port | `Shared/Logic/Focus.swift` | 3 | 2 | P-57, D-17, S-22 | focus.test.ts | data/curriculum, data/drill, data/progress, data/syllabus |  |
| `src/data/nextStep.ts` | 465 | port | `Shared/Logic/NextStep.swift` | 3 | 3 | P-18, P-19, P-20, P-21, P-22, P-23 +1 | nextStep.test.ts | data/activity, data/curriculum, data/placement, data/plan, data/progress, data/readiness, data/sessions, data/sessionStatus, lib/goals, lib/routes |  |
| `src/data/placement.ts` | 132 | port | `Shared/Logic/Placement.swift` | 3 | 2 | P-68, P-74, P-89 | placement.test.ts | data/curriculum, data/drill, data/focus, data/planSchema, data/progress |  |
| `src/data/plan.ts` | 287 | port | `Shared/Logic/Plan.swift` | 3 | 2 | P-28, P-38, P-41, P-42, P-43, P-91 +1 | plan.test.ts | data/activity, data/curriculum, data/focus, data/placement, data/planSchema, data/progress, data/sessions, lib/goals |  |
| `src/data/planSchema.ts` | 144 | port | `Shared/Logic/PlanSchema.swift` | 3 | 1 |  |  |  |  |
| `src/data/readiness.ts` | 185 | port | `Shared/Logic/Readiness.swift` | 3 | 2 | P-46, P-47, P-64, X-62 | readiness.test.ts | data/curriculum, data/progress, lib/role |  |
| `src/lib/goals.ts` | 74 | port | `Shared/Persistence/GoalsStore.swift` | 3 | 1 | P-25, P-30, SD-11, SD-40 |  | data/planSchema |  |
| `src/lib/learner.ts` | 49 | port | `Shared/Persistence/LearnerStore.swift` | 3 | 1 | W-09, W-21, SD-11 |  |  |  |
| `src/lib/student.ts` | 32 | port | `Shared/Logic/Student.swift` | 3 | 1 | SD-02, X-63 |  | lib/learner |  |
| `src/lib/weakLessons.ts` | 26 | port | `Shared/Logic/WeakLessons.swift` | 3 | 2 | P-55 |  | data/progress |  |

## Study

| Web file | Lines | Kind | Swift target | Phase | Wave | FEATURES rows | Web tests | Imports (ported) | Note |
|---|---|---|---|---|---|---|---|---|---|
| `src/components/FilterMenu.tsx` | 109 | off on web |  | 4 |  | C-51 |  | lib/utils | Not imported by any page (FEATURES C-51: kept off, as on web). |
| `src/components/coach/SessionLists.tsx` | 255 | port | `Features/Study/SessionListsView.swift` | 4 | 3 | C-24, C-25, C-26, C-27, C-55, S-03 +4 |  | components/coach/CoachStart, data/mock, data/forYou, data/progress, data/sessionItems, data/sessions, data/syllabus, components/mock/suggestions, lib/coachMode, lib/role, lib/utils, lib/weakLessons |  |
| `src/components/home/BuildSessionPanel.tsx` | 168 | off on web |  | 4 |  | C-47, C-48, C-49 |  | lib/utils, components/shared/buttons | "Build your own session" is switched off on web (App.tsx:59; FEATURES C-47..C-49). |
| `src/components/home/CurriculumSections.tsx` | 221 | port | `Features/Study/CurriculumSections.swift` | 4 | 2 | S-12, S-13, S-14, S-47 |  | data/curriculum, data/progress, data/sessionStatus, lib/utils |  |
| `src/components/home/HowCoachingWorks.tsx` | 85 | off on web |  | 4 |  | C-46 |  |  | Switched off on web (App.tsx:63); FEATURES C-46 to confirm. |
| `src/components/home/RolePriority.tsx` | 47 | off on web |  | 4 |  | C-51 |  | data/curriculum | Not imported by any page (FEATURES C-51). |
| `src/components/home/StartSessionButton.tsx` | 38 | off on web |  | 4 |  | C-50 |  | lib/utils, components/shared/buttons | Switched off with Build your own session (FEATURES C-50). |
| `src/components/session/QuestionPicker.tsx` | 336 | port | `Features/Study/QuestionPicker.swift` | 4 | 2 | C-13, C-14, C-15, C-16, S-29 |  | data/curriculum, lib/utils, components/questions/KeyPoints, components/questions/MetaIcons |  |
| `src/components/session/SessionRail.tsx` | 250 | port | `Features/Study/SessionRail.swift` | 4 | 2 | S-35, S-36, S-37, S-42, S-44 |  | data/progress, data/syllabus, lib/utils |  |
| `src/components/session/SessionView.tsx` | 669 | port | `Features/Study/SessionView.swift` | 4 | 2 | S-16, S-17, S-19, S-20, S-21, S-23 +17 | SessionView.test.tsx | lib/coachMode, data/progress, lib/router, data/syllabus, data/sessions, lib/coachBridge, lib/sessionAI, lib/utils, lib/composerDraft, lib/speech, components/shared/AIComposer, components/shared/Breadcrumb, components/coach/ModePicker, components/session/SessionRail |  |
| `src/data/forYou.ts` | 52 | port | `Shared/Logic/ForYou.swift` | 4 | 2 | C-25 |  | data/curriculum, data/progress, data/sessionStatus |  |
| `src/data/sessionItems.ts` | 87 | port | `Shared/Logic/SessionItems.swift` | 4 | 2 | M-54 |  | data/curriculum, data/mock, data/progress, data/sessionStatus, lib/utils |  |
| `src/data/sessionStatus.ts` | 52 | port | `Shared/Logic/SessionStatus.swift` | 4 | 2 | S-08 |  | data/curriculum, data/progress, data/syllabus |  |
| `src/data/sessions.ts` | 146 | port | `Shared/Logic/Sessions.swift` | 4 | 1 | S-18 |  | data/curriculum, lib/utils |  |
| `src/data/syllabus.ts` | 30 | port | `Shared/Logic/Syllabus.swift` | 4 | 1 |  | syllabus.test.ts |  |  |
| `src/lib/sessionAI.ts` | 44 | port | `Shared/Networking/SessionAI.swift` | 4 | 2 |  |  | lib/aiTransport, data/aiReplies, data/focus, data/syllabus |  |

## Coach

| Web file | Lines | Kind | Swift target | Phase | Wave | FEATURES rows | Web tests | Imports (ported) | Note |
|---|---|---|---|---|---|---|---|---|---|
| `src/components/coach/CoachStart.tsx` | 389 | port | `Features/Coach/CoachStartView.swift` | 4 | 2 | C-01, C-05, C-06, C-07, C-08, C-09 +14 | CoachStart.test.tsx | components/shared/AIComposer, components/shared/CoachMark, components/shared/RolePicker, data/sessions, lib/coachBridge, lib/coachMode, lib/role, lib/router, lib/speech, components/coach/CoachSwitch, components/coach/ModePicker |  |
| `src/components/coach/CoachSwitch.tsx` | 54 | port | `Features/Coach/CoachSwitch.swift` | 4 | 2 | C-02 |  | lib/coachMode, lib/utils |  |
| `src/components/coach/CoachWorkspace.tsx` | 182 | port | `Features/Coach/ChatView.swift`, `Shared/Networking/CoachAPI.swift` | 4 | 2 | C-33, C-34, C-35, C-36, C-37, C-39 +1 | CoachWorkspace.test.tsx | lib/router, lib/utils, components/shared/buttons, components/shared/CoachMark, lib/role, lib/coachBridge |  |
| `src/components/coach/ModePicker.tsx` | 166 | port | `Features/Coach/ModePicker.swift` | 4 | 2 | C-22, C-23, C-53 |  | lib/coachMode, lib/utils |  |
| `src/components/search/SearchDialog.tsx` | 362 | port | `Features/Search/SearchView.swift` | 4 | 2 | SR-03, SR-04, SR-08, SR-09, SR-10, SR-11 +5 |  | data/coachChats, data/historySearch, data/progress, lib/utils |  |
| `src/components/shared/Breadcrumb.tsx` | 89 | port | `Shared/Components/Breadcrumb.swift` | 4 | 2 | SH-42, SH-43, M-32 |  | lib/coachMode |  |
| `src/components/shared/LiveVoice.tsx` | 38 | deferred |  | 4 |  | X-66 |  | components/shared/VoiceView | Live voice (GPT-Live) is out of scope this round (HANDOFF.md). |
| `src/data/coachChats.ts` | 93 | port | `Shared/Persistence/ChatStore.swift` | 4 | 1 | SH-31, SH-32, SD-42 |  |  |  |
| `src/data/historySearch.ts` | 155 | port | `Shared/Logic/HistorySearch.swift` | 4 | 2 | SR-05, SR-06, SR-07, SR-08 | historySearch.test.ts | data/coachChats, data/curriculum, data/progress, data/sessionStatus |  |
| `src/lib/coachBridge.ts` | 100 | port | `Features/Coach/CoachBridge.swift` | 4 | 1 | C-11, C-12, C-38, C-45 |  | components/questions/Orb, lib/orb, lib/router, lib/waveform |  |
| `src/lib/coachContext.ts` | 89 | port | `Shared/Logic/CoachContext.swift` | 4 | 3 | C-45 | coachContext.test.ts | data/focus, data/nextStep, data/plan, data/progress, data/readiness, data/sessions, lib/goals, lib/learner, lib/role |  |
| `src/lib/coachMode.ts` | 108 | port | `Features/Coach/CoachMode.swift` | 4 | 2 | SH-06, SH-38, C-03, C-04, C-30, S-43 +1 |  | lib/coachBridge, lib/router |  |
| `src/lib/liveVoice.ts` | 595 | deferred |  | 4 |  | RB-12, X-45, X-46, X-47, X-48, X-49 +2 | liveVoice.test.ts | lib/orb | Live voice (GPT-Live, WebRTC) is out of scope this round (HANDOFF.md). |

## Mock

| Web file | Lines | Kind | Swift target | Phase | Wave | FEATURES rows | Web tests | Imports (ported) | Note |
|---|---|---|---|---|---|---|---|---|---|
| `src/components/mock/InterviewRunner.tsx` | 568 | port | `Features/Mock/InterviewRunnerView.swift` | 4 | 3 | M-33, M-34, M-36, M-37, M-38, M-40 +12 | InterviewRunner.race.test.tsx, InterviewRunner.test.tsx | data/drill, data/mock, data/progress, data/curriculum, lib/interviewAI, lib/speech, components/shared/AIComposer, components/shared/Breadcrumb, components/coach/ModePicker, lib/router, lib/utils, components/shared/buttons, lib/routes, lib/composerDraft, components/mock/MockCoordinator |  |
| `src/components/mock/MockCoordinator.tsx` | 700 | port | `Features/Mock/MockCoordinator.swift` | 4 | 3 | M-10, M-11, M-15, M-17, M-18, M-19 +12 | MockCoordinator.race.test.tsx | data/curriculum, data/mock, data/progress, lib/interviewAI, lib/role, lib/router, lib/routes, components/shared/AIComposer, components/shared/Breadcrumb, components/coach/ModePicker, components/mock/QuestionCard, components/mock/suggestions |  |
| `src/components/mock/MockHome.tsx` | 75 | port | `Features/Mock/MockHomeView.swift` | 4 | 3 | M-01, M-03, M-04, M-05 |  | components/shared/Breadcrumb, components/shared/RolePicker, data/mock, data/progress, lib/coachMode, lib/role, components/mock/suggestions |  |
| `src/components/mock/MockInterviews.tsx` | 55 | port | `Features/Mock/MockInterviewsView.swift` | 4 | 3 | M-08, M-09 | MockInterviews.test.tsx | data/mock, lib/coachMode, lib/router, lib/routes, components/mock/InterviewRunner, components/mock/MockCoordinator |  |
| `src/components/mock/QuestionCard.tsx` | 209 | port | `Features/Mock/MockQuestionCard.swift` | 4 | 1 | M-12, M-13, M-14 |  | lib/utils, components/shared/buttons |  |
| `src/components/mock/suggestions.ts` | 131 | port | `Shared/Logic/MockSuggestions.swift` | 4 | 3 | M-06 |  | data/curriculum, data/mock, data/mockCatalog, data/progress |  |
| `src/data/mock.ts` | 348 | port | `Shared/Logic/Mock.swift` | 4 | 2 | M-15, M-16, M-18, M-35, M-39 | mock.test.ts | data/curriculum, data/focus, data/drill, data/progress |  |
| `src/data/mockCatalog.ts` | 335 | port | `Shared/Logic/MockCatalog.swift` | 4 | 2 | M-07 |  | data/curriculum, data/mock |  |
| `src/lib/interviewAI.ts` | 108 | port | `Shared/Networking/InterviewAI.swift` | 4 | 1 | M-37 |  | lib/aiTransport, data/aiReplies |  |

## Bundled data

Never hand-edited in Swift and never ported file by file; `Apple/scripts/sync-content.sh` rebuilds `content.json` from them at build time and fails if counts or IDs change.

| Folder | Files | Native home |
|---|---|---|
| `src/data/chapters/` | 10 | Topics, sections and lessons: bundled by Apple/scripts/export-content.mjs into content.json (Catalog.chapters). |
| `src/data/askTiers/` | 10 | How often each question is asked per role: bundled (Catalog.tiers). |
| `src/data/concepts/` | 10 | Concepts and study session syllabi: bundled (Catalog.concepts). |
| `src/data/placement/` | 26 | Quick placement items: bundled (Catalog.placement). |
| `src/data/variants/` | 3 | Reviewed section rewrites: applied by export-content.mjs before bundling (Catalog questions). |
| `src/data/questions/` | 0 | The 1,852 locked questions: bundled (Catalog), checked by ContentTests. |

## Tests

Each web test is ported by the agent that ports its source file, to `Apple/Tests/<Name>Tests.swift` (Swift Testing) for logic, with the same inputs and outputs. UI tests of React components become checks in the view's own logic where they test behavior, or UI tests in phase 1e; DOM-only assertions have no native counterpart and are listed in that agent's report.

`src/App.test.tsx`, `src/components/Welcome.test.tsx`, `src/components/coach/CoachStart.test.tsx`, `src/components/coach/CoachWorkspace.test.tsx`, `src/components/mock/InterviewRunner.race.test.tsx`, `src/components/mock/InterviewRunner.test.tsx`, `src/components/mock/MockActivity.test.tsx`, `src/components/mock/MockCoordinator.race.test.tsx`, `src/components/mock/MockInterviews.test.tsx`, `src/components/mock/ModeRetention.test.tsx`, `src/components/questions/DrillPanel.ai.test.tsx`, `src/components/questions/DrillPanel.storage.test.tsx`, `src/components/questions/DrillPanel.stuck.test.tsx`, `src/components/questions/DrillPanel.test.tsx`, `src/components/questions/FilterControls.test.tsx`, `src/components/questions/MyQuestions.test.tsx`, `src/components/questions/QuestionDetail.test.tsx`, `src/components/questions/QuestionDetail.voice.test.tsx`, `src/components/questions/ReportProblem.test.tsx`, `src/components/questions/StudySets.test.tsx`, `src/components/report/PlacementTest.race.test.tsx`, `src/components/report/Practice.test.tsx`, `src/components/report/ReportCard.test.tsx`, `src/components/resume/ResumeBuilder.test.tsx`, `src/components/session/SessionView.test.tsx`, `src/components/shared/AIComposer.test.tsx`, `src/components/sidebar/Sidebar.test.tsx`, `src/data/activity.test.ts`, `src/data/demo.test.ts`, `src/data/drill.test.ts`, `src/data/focus.test.ts`, `src/data/historySearch.test.ts`, `src/data/mock.test.ts`, `src/data/nextStep.test.ts`, `src/data/placement.test.ts`, `src/data/plan.test.ts`, `src/data/progress.ssr.test.ts`, `src/data/progress.storage.test.ts`, `src/data/progress.test.ts`, `src/data/questionData.test.ts`, `src/data/questionOrder.test.ts`, `src/data/readiness.test.ts`, `src/data/relevance.test.ts`, `src/data/syllabus.test.ts`, `src/lib/aiClients.test.ts`, `src/lib/coachContext.test.ts`, `src/lib/composerDraft.test.tsx`, `src/lib/drillAI.loading.test.ts`, `src/lib/liveVoice.test.ts`, `src/lib/motion.test.ts`, `src/lib/ownerFetch.test.ts`, `src/lib/paperLbo.test.ts`, `src/lib/router.test.js`, `src/lib/speech.test.ts`, `src/lib/utils.test.ts`, `src/main.test.tsx`, `src/navigation.test.tsx`, `src/test/setup.ts`
