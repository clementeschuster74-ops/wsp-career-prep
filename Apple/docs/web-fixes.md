# Web fixes in the native app

The native app matches the web app screen by screen (see `swift-architecture.md` sections 1
and 7). The one exception: where the web is actually broken at its reference size (Mobile
375 px for iPhone, Laptop L 1440 × 900 for iPad and Mac), such as clipped or overlapping
content, tap targets under 44 pt, or text that wraps badly, the native screen fixes it with the
smallest change that keeps the look. Every such fix is listed here for the owner to review.
Anything that looks different for any other reason is a bug.

| Screen | Web file:line | Size | Reference shot | What breaks on the web | What the native app does | Native file |
| --- | --- | --- | --- | --- | --- | --- |
