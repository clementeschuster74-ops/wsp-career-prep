# Preserved October 16 Break-it work

Source: `wt/claude/project-thread-xino21` at `1e1d6269`.
All 16 original Swift test files are preserved without content changes:
`Apple/Tests/BreakIt` became `Tests`, and `Apple/UITests/BreakIt` became `UITests`.
The branch's original reference captures were in the repository's `web-reference/` (removed from main on 2026-12-07; still in Git at commit `46ba9d5b`, e.g. `git show 46ba9d5b:web-reference/README.md`).

These tests were written against an older app and include retired screen paths,
old navigation expectations and source-code design allowlists. They are outside
the Xcode target's synchronized `Tests` and `UITests` folders on purpose, not
silently disabled within the current suite. Port and review them before running
them against the current app; preservation is not a claim that they pass today.

Current runnable tests remain in `Apple/Tests` and `Apple/UITests`.
