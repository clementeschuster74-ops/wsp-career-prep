# Native app performance

Measured with `Apple/UITests/PerformanceTests.swift` (Debug build). Simulator numbers compare one
build with the next on this Mac; they are not device numbers. The Mac ran other sessions' work
during every run (load average 15 to 75 on 10 cores), so small differences are noise.

Run: `xcodebuild test -project WSPPrep.xcodeproj -scheme WSPPrep -destination <dest>
-only-testing:WSPPrepUITests/PerformanceTests`.

## Baseline, 2026-11-21, e1714110 (before any change)

| Measure | iPhone 17e simulator, iOS 27.0 | Mac |
|---|---|---|
| Cold launch (`XCTApplicationLaunchMetric`, 5 runs) | median 2.37 s (2.16, 2.18, 2.37, 2.56, 6.93) | see below |
| Question Bank scroll, two flicks up and one down (`scrollingAndDecelerationMetric` duration, 5 runs) | 2.57 s, deviation 0.9% | not measured |
| Same scroll, wall clock with XCUITest's own waits | 8.52 s, deviation 5.7% | not measured |
| Open a screen by its link, median of 3 (includes the system's link hand-off and XCUITest polling) | Home 1.15 s, Path 1.27 s, Questions 1.15 s, Coach 1.22 s, Study sessions 1.27 s, Mock interviews 1.19 s, Applications 1.35 s | not measured |

Not available: hitch and dropped-frame counts. The simulator reports only the scroll's duration
for the signpost metric; hitches need a device or an Instruments run of the Mac app.

## After iPhone Home matched the web, 2026-11-21, 0d00ab19

Same tests, on the "Redesign Sheets iPhone" simulator (402 x 874 pt, iOS 27.0), not the baseline's
iPhone 17e simulator, so compare loosely. Load average 7 to 11.

| Measure | Before | After |
|---|---|---|
| Cold launch, 5 runs | median 2.37 s | median 2.13 s (2.10 to 2.18) |
| Question Bank scroll (signpost duration) | 2.57 s | 2.58 s |
| Open Home by its link, median of 3 | 1.15 s | 1.13 s |
| Open Path, Questions, Coach, Study sessions, Mock interviews, Applications | 1.27, 1.15, 1.22, 1.27, 1.19, 1.35 s | 1.20, 1.15, 1.18, 1.33, 1.18, 1.15 s |

Unit tests on the same run: 1000 tests in 151 suites passed.
