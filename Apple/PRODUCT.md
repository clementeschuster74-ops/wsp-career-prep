# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

One SwiftUI app for iPhone, iPad and Mac (iOS 26 and macOS 26), drawn in Apple's design
language. This is the native app's record; the website's is `../PRODUCT.md`. Both describe one
product, so users, purpose, positioning, brand and evidence below match it, and the rest says what
the native app adds or must keep.

## Users

Wall Street Prep Select participants preparing for finance interviews, the same students as the
website. The primary user is an investment banking candidate (Investment Banking is the default
role); Private Equity, Restructuring, Hedge Fund / Equity Research, Corporate FP&A and Sales &
Trading are the other five roles and are not afterthoughts. Wealth Management is not in the app
(open decision; never add it without new content).

Their job: learn what to study for their role, practice saying answers out loud the way an
interview demands, and see whether they are improving, on iPhone, iPad and Mac.

## Product Purpose

The website, as a native app. Every function, piece of content and state the website has is here
(tracked row by row in `Apple/FEATURES.md`), and nothing is added. Success: a student can do
everything the website does on each Apple device, and it feels like an app made for that device,
not a website in a frame.

## Positioning

Built on Wall Street Prep's own curriculum: 2,104 canonical questions with ideal answers written as
speech, a per-role rating of how often each question is asked, concept maps from the WSP Red Book,
and every scored key point tagged with the concept it tests, so the app can tell "you blanked on
this question" from "you don't understand this idea".

## Operating Context

- Six destinations, as on the website: Progress (the landing page), Questions, AI Coach, Resume
  Builder, Networking, Books; plus Search, Pinned and History chats, and New conversation.
- iPhone: a bottom tab bar (Progress, Questions, AI Coach, Search, More); Resume Builder,
  Networking, Books, the profile and settings live under More. iPad and Mac: the website's sidebar
  layout at Laptop L, with ⌘K search and menu commands; the Mac also has a Settings window (⌘,).
  Each navigation change from the website is listed in `Apple/docs/web-fixes.md`.
- AI runs through the project's gateway (the same server routes the website uses, DeepSeek behind
  them); the app holds no AI provider keys. Without a gateway, drills fall back to rule-based
  scoring as on the website, and gateway-only screens say they are not connected.
- Progress lives on the device in one file in the website's JSON format, so web backups import.
- Development runs in the iOS Simulator and as a locally signed Mac app; there is no Apple
  Developer team yet, so iCloud sync, TestFlight and real-device checks wait.

## Capabilities and Constraints

- Same features as the website, none dropped, none added. Widgets, quick actions, Spotlight,
  Shortcuts and the share sheet are proposals for the owner, not features.
- Locked content: question prompts, answers, IDs, classifications, difficulty, order and
  relationships never change. Scores are out of 10; taught answers are capped at 4/10.
- Locked meanings: Mastered, Starred and Weak are the student's own marks, never derived from the
  score; Flag reports a problem.
- Stack: SwiftUI, Swift 6, system frameworks only, no third-party packages, no fake data or stubs.
  A control that cannot work yet is not shown.
- Out of scope this round: live voice, visionOS, watchOS, Apple TV. The Demo flask is deferred.
- Open owner decisions are listed with their built defaults in the project's
  `swiftui-port/skeleton-candidate.md` and in `Apple/docs/web-fixes.md`.

## Brand Commitments

An official Wall Street Prep product. The Wall Street Prep name and logo, the WSP Red Book / Blue
Book as the source curriculum, and the career-title milestone ladder are binding. Visible text says
"Wall Street Prep", never the abbreviation. Voice is direct, rigorous, calm, practical and
finance-focused. Red Book / Blue Book PDFs never leave the machine.

The owner's rule for the native app (clemente, 2026-10-15): "The idea is to have the web app as a
mobile app, that means that the features should be the same. However, if the navigation is
different because Apple iOS guide and it improves the flow of the app you should do that." The
owner then chose "Native controls": Apple's own chrome and controls hold the website's content,
colors and words.

## Evidence on Hand

- The bundled catalog, exported from `src/data/` at build time: 2,104 questions, 107 lessons,
  per-role tiers and concepts.
- The website itself, which is the spec, and its reference screenshots at 375 px and Laptop L,
  light and dark (`web-reference/` in the project's shared files).
- No real users, testimonials, outcome data or pass rates exist. Never claim interview readiness
  or invent metrics.

## Product Principles

1. **Say it, don't just read it.** Speaking an answer is the core practice; reading supports it.
2. **Practice, not prediction.** Measure practice honestly; never promise interview readiness.
3. **Tailored to your role.** The role shapes what matters, what's suggested and how progress is
   weighed.
4. **Always a next step.** Every screen ends with something useful to do.
5. **The same app, at home on each device.** What the student can do and see is the website's;
   how they move through it follows Apple's guidelines wherever that flows better.

## Accessibility & Inclusion

Every screen works in light and dark, at every Dynamic Type size up to AX5, with VoiceOver (labels
are the website's `aria-label` text), Reduce Motion, 44 pt touch targets on iPhone and iPad, full
keyboard use with a visible focus ring on iPad and Mac, and from a 320 pt wide iPhone to a large
Mac window, in portrait and landscape.
