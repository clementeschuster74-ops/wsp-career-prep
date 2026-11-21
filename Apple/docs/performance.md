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
