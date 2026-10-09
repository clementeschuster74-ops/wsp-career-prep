> Ported from the ChatGPT project "WSP - HTML" (design.md). It was written for the earlier
> seven-tab app (Practice, Question Library, Mocks, Coach, Blue Book, Red Book, Progress). The
> current app uses a six-item sidebar (see README), so treat the navigation rules as history;
> the brand character, color system, typography, controls, Coach, accessibility and motion rules
> still apply.

# WSP Interview Prep — Self-Contained Design Direction

## Purpose

Redesign and polish the complete WSP Interview Prep interface into one cohesive, premium Wall Street Prep product. You have broad creative freedom over visual presentation, layout, spacing, hierarchy, styling, responsiveness, and interaction polish, but you must preserve the product structure, content, data, and behavior defined below.

This document is self-contained. Do not assume access to other design documents, screenshots, repositories, or assets.

## Non-Negotiable Product Rules

1. Preserve exactly seven peer tabs in this order:
   - Practice
   - Question Library
   - Mocks
   - Coach
   - Blue Book
   - Red Book
   - Progress

2. Do not add, remove, rename, reorder, regroup, nest, or hide these tabs.

3. Do not introduce a parent navigation category, secondary navigation tier, abbreviated labels, or a “More” menu.

4. Do not change the questions. Question prompts, answers, IDs, classifications, difficulty, order, relationships, and canonical corpus data are locked.

5. Do not change the meaning of Mastered, Starred, Weak, Flag, progress, reporting, or saved study state.

6. Preserve all real functionality, persistence, privacy, Coach grounding, reporting, filtering, book reading, mocks, keyboard behavior, and accessibility.

7. Never invent metrics, questions, answers, progress, AI capabilities, delivery states, or controls.

## Product Character

The interface must feel unmistakably like Wall Street Prep:

- Direct
- Rigorous
- Calm
- Practical
- Editorial
- Finance-focused
- Professional
- Trustworthy
- Efficient rather than decorative

It should feel like an official WSP learning product, not a generic dashboard, startup template, consumer productivity app, or AI demonstration.

The question and the learner’s next action must remain more important than branding or decoration.

## What the Design Should Achieve

Create one continuous product rather than seven pages that appear to have been designed independently.

Standardize:

- Typography
- Spacing
- Page widths
- Content alignment
- Headers
- Buttons
- Form controls
- Dividers
- States
- Labels
- Menus
- Dialogs
- Empty states
- Loading states
- Error states
- Responsive behavior
- Light and dark themes

Every destination should share the same visual grammar while retaining the interactions required for its specific job.

## What to Remove

Remove or substantially reduce:

- Boxy blue containers
- Blue backgrounds used only as decoration
- Panels nested inside other panels
- Borders around every piece of content
- Repeated cards with no meaningful boundary
- Floating dashboard tiles
- Oversized empty regions
- Competing full-width buttons
- Excessive pills
- Excessive rounded rectangles
- Heavy shadows
- Glass effects
- Glows
- Bevels
- Decorative gradients
- Novelty AI visuals
- Generic chatbot styling
- Cluttered toolbars
- Inconsistent spacing
- Duplicate labels and actions

A container should exist only when it communicates a real object, boundary, state, or interaction. Appropriate containers include dialogs, tables, menus, attachments, charts, grouped question context, and focused form regions.

## Wall Street Prep Reference Rule

When there is uncertainty about brand treatment, inspect the current live Wall Street Prep website. Pay particular attention to its homepage, programs catalog, private coaching pages, Superday editorial guide, Blue Book, and Red Book.

Use the live WSP website to resolve doubts about:

- Color hierarchy
- Typography
- Navigation
- Button treatment
- Editorial spacing
- Dividers
- Program presentation
- Professional tone
- Blue and mint usage
- Book identity

Do not blindly copy marketing sections into the application. Translate the current WSP visual language into a focused study workspace.

If the live website and another design reference conflict, Wall Street Prep wins.

## Color System

Use this restrained palette:

| Purpose                   |     Color |
| ------------------------- | --------: |
| WSP primary blue          | `#0B8ECC` |
| Deep hierarchy blue       | `#007EBA` |
| Gradient origin blue      | `#0041A3` |
| Hover blue                | `#3AAFE6` |
| Focus blue                | `#0E6B99` |
| Blue Book accent          | `#39ABF8` |
| Light blue accent         | `#3FC0FD` |
| Menu cyan                 | `#42D9FF` |
| Mint primary action       | `#72FFAB` |
| Gradient green            | `#4CD8B7` |
| Success green             | `#22B783` |
| WSP navy                  | `#0A2540` |
| Dark navy                 | `#0F1C29` |
| Footer dark               | `#1A1D22` |
| Program blue              | `#203766` |
| Corporate slate           | `#22384E` |
| Primary text              | `#303030` |
| Secondary text            | `#6D7B86` |
| Disabled text             | `#949BA6` |
| Border                    | `#DCE1E5` |
| Divider                   | `#E5E5E5` |
| Light page background     | `#F6F8F9` |
| Secondary light surface   | `#EDF0F2` |
| Primary content surface   | `#FFFFFF` |
| Error and Red Book accent | `#F9394B` |
| Warning                   | `#FF501A` |

### Color Rules

- Blue communicates WSP identity, navigation, hierarchy, and meaningful state.
- Mint identifies the most important primary action.
- Navy is the preferred text color on mint actions.
- Neutral surfaces organize normal content.
- Red communicates errors, destructive actions, and Red Book identity.
- Blue Book and Red Book accents must remain distinct.
- Do not make every section blue.
- Do not use ChatGPT colors.
- Do not introduce unapproved novelty colors.
- Maintain accessible contrast in both themes.

The primary WSP masthead gradient is:

`linear-gradient(90deg, #0041A3 -5%, #0B8ECC 60%, #72FFAB 105%)`

Reserve this gradient for the masthead or another unmistakably WSP brand moment. Do not use gradient text or spread gradients across ordinary controls and cards.

## Typography

Use Inter when available, followed by native system sans-serif fonts.

Recommended stack:

`Inter, -apple-system, BlinkMacSystemFont, "Helvetica Neue", Helvetica, Arial, sans-serif`

Typography should be confident and compact:

- Page title: approximately 30–48px depending on viewport
- Section heading: approximately 22–30px
- Question and Coach prose: at least 16px
- Body line height: approximately 1.5–1.6
- Labels and metadata: approximately 12–14.5px
- Controls: clear, bold, and readable
- Long prose: controlled line length
- Numerical values: tabular numerals where alignment matters

Do not introduce decorative serif fonts, novelty display fonts, or a separate monospace aesthetic for ordinary content.

## Navigation

The seven destinations form one connected WSP workspace strip.

Navigation requirements:

- Keep all seven complete labels.
- Preserve the exact order.
- Use one consistent control model.
- Clearly identify the active destination.
- Make every tab at least 44px tall.
- Keep navigation visually connected to the content surface.
- On narrow screens, preserve the single seven-tab strip and allow controlled horizontal movement if necessary.
- Do not replace the tabs with a menu.
- Do not create a second navigation tier.
- Do not let navigation dominate the learning content.

The header should feel strong and recognizably WSP, while the workspace below should feel calm and editorial.

## Layout System

Use one shared page canvas and alignment system across all destinations.

Recommended behavior:

- Center the main workspace.
- Use consistent horizontal padding.
- Keep primary content within a readable maximum width.
- Allow dense lists and tables to use additional width when needed.
- Keep the principal task visible in the first viewport.
- Reduce padding carefully on mobile without compressing controls below accessible sizes.
- Avoid large blank regions created only to make the page appear minimal.
- Use whitespace to explain hierarchy, not to separate related actions unnecessarily.

Prefer dividers, alignment, spacing, and typography over boxes.

## Controls and Surfaces

Use one clear primary action at a time.

### Primary actions

- Mint background
- Navy foreground
- Strong readable label
- Minimum 44px target
- Clear hover, focus, active, loading, and disabled states

### Secondary actions

- Neutral or restrained blue treatment
- Visually quieter than the primary action
- No unnecessary full-width presentation

### Tertiary actions

- Text or icon controls
- Clear hover and focus feedback
- Tooltips where an icon is not self-explanatory

### Geometry

- Use restrained corner radii, generally 4–8px.
- Avoid broad pill styling.
- The Coach composer and compact learner messages may use a softer capsule shape.
- Use shadows only when elevation is functionally important, such as a menu, dialog, or floating composer.

## Practice

Practice is the product’s central experience.

The active question, Reveal action, and next study decision should dominate.

Preserve:

- Setup and filtering
- Current question
- Reveal behavior
- Answer presentation
- Next-question flow
- Completion behavior
- Mastered, Starred, and Weak controls
- Flag reporting
- Ask Coach
- Search and study state
- Saved progress

Do not let metadata, decorative panels, or secondary controls compete with the question.

## Question Library

The Question Library should feel dense, searchable, and efficient without becoming visually heavy.

Use:

- Clear filter hierarchy
- Connected rows
- Strong question text
- Quiet metadata
- Predictable row expansion
- Consistent study marks
- Obvious actions for practice, answer access, Coach, and reporting

Avoid turning every question into a floating card.

## Mocks

Mocks remains the navigation label, while the experience may identify the workflow as Mock Superday.

Preserve all real mock setup, generation, timer, reveal, sequence, completion, reporting, and Coach behavior.

The design should feel structured and interview-focused, not gamified.

## Coach

Coach must remain visually part of WSP while borrowing the best interaction qualities of ChatGPT.

ChatGPT is an interaction reference only. Do not copy its brand, colors, logos, labels, model selector, unsupported tools, voice experience, or generic AI identity.

### Coach qualities to borrow

- Calm centered conversation
- Predictable message rhythm
- Compact learner messages
- Document-like assistant responses
- Anchored composer
- Smooth history behavior
- Localized menus
- Good long-conversation readability
- Minimal empty state
- Natural scrolling
- Clear send and stop behavior

### Conversation layout

- Use a centered reading column approximately 800–860px wide on large screens.
- Learner messages should be content-sized and right-aligned.
- Learner messages should not exceed roughly 70% of the conversation width.
- Assistant responses should read directly on the content surface.
- Do not place every assistant response inside a card.
- Tables, charts, code, attachments, and structured data may use purposeful containers.
- Maintain generous but disciplined vertical rhythm.

### Composer

- Keep the composer visually attached to the conversation.
- Use a compact auto-growing input.
- Make send, stop, and available input controls obvious.
- Preserve drafts and keyboard behavior.
- Do not add fake attachment, browsing, model-selection, or voice features.
- If speech-to-text already exists, preserve it without presenting it as a separate voice-assistant mode.

### Question context

Question context must be explicit but compact.

- Show enough information for the learner to understand what Coach is using.
- Use disclosure rather than a permanently oversized context card.
- Do not allow context to push the conversation out of the first viewport.
- Never imply Coach has question context when it does not.

### History and sidebar

- Keep history available without overpowering the conversation.
- Preserve smooth continuity between expanded and collapsed states.
- Recenter the conversation naturally when the sidebar changes.
- Avoid abrupt jumps and oversized dark panels.
- Menus should open near the invoking control and close predictably.

Coach must look like WSP built an excellent conversational learning tool—not like ChatGPT was recolored blue.

## Blue Book and Red Book

Preserve private, on-device book behavior.

- Blue Book uses the Blue Book accent.
- Red Book uses the Red Book accent.
- Keep the reader focused and uncluttered.
- Make file selection, replacement, loading, errors, and unavailable states understandable.
- Do not invent book content.
- Do not send private book data to an external service.
- Do not make the two book destinations visually interchangeable.

## Progress

Progress should communicate study evidence clearly without becoming a card farm.

Prefer:

- Editorial summaries
- Connected data rows
- Clear section comparisons
- Simple charts when they materially improve understanding
- Direct actions that return the learner to practice

Do not invent scores or analytics.

## Study-State Semantics

Keep the canonical order everywhere:

1. Mastered
2. Starred
3. Weak

Flag is for reporting a problem and must not become a bookmark.

Colors and icons must remain semantically stable. Do not use blue hover styling that obscures the meaning of a selected study mark.

## Motion

Motion should communicate state and continuity.

- Typical duration: 120–200ms
- Use simple fade, shift, disclosure, and panel transitions
- Avoid bouncing, decorative movement, large parallax, or novelty animation
- Respect reduced-motion preferences
- Never delay access to content for animation

## Responsive Requirements

Verify at minimum:

- Large desktop
- Laptop
- Tablet
- 390px mobile
- 320px mobile
- 200% text zoom

At every width:

- Preserve the seven-tab architecture.
- Keep controls usable.
- Prevent horizontal page overflow.
- Keep questions readable.
- Keep the primary action visible.
- Allow long labels and prose to wrap safely.
- Prevent fixed elements from covering content.
- Preserve Coach composer access.
- Preserve dialogs, menus, and disclosures within the viewport.

## Accessibility

Accessibility is a design requirement, not a final cleanup step.

Require:

- Semantic structure
- Logical heading hierarchy
- Keyboard access
- Visible focus
- Predictable tab order
- Accessible control names
- Minimum 44px interactive targets
- Sufficient contrast
- Reduced-motion support
- Screen-reader status announcements
- Focus containment in dialogs
- Escape-to-close where appropriate
- Focus restoration after dialogs and menus close
- No information communicated by color alone
- Usability at 200% text zoom
- Usability at 320px width

## Creative Freedom

You may substantially improve:

- Layout
- Typography
- Spacing
- Component styling
- Visual hierarchy
- Information density
- Responsive behavior
- Shared UI patterns
- Empty, loading, and error states
- Interaction polish
- Motion
- Light and dark themes

You may consolidate inconsistent presentation patterns when doing so preserves behavior.

Do not wait for approval for ordinary design decisions. Use professional judgment, inspect complete flows, and continue iterating until the interface looks intentional.

## Final Design Test

The result succeeds only if:

- The exact seven tabs remain intact and in order.
- The canonical questions and answers are untouched.
- All existing behavior remains functional.
- Every destination feels like part of one system.
- The UI looks unmistakably WSP.
- Boxy blue containers and unnecessary cards are gone.
- Blue, mint, neutrals, and book accents have disciplined roles.
- Practice keeps the question and next action dominant.
- Coach combines WSP identity with ChatGPT-level conversational composition.
- Coach does not copy ChatGPT branding or unsupported features.
- Desktop, tablet, and mobile layouts are polished.
- Light and dark themes are complete.
- Keyboard, focus, reduced motion, and zoom behavior work.
- Empty, loading, error, long-content, expanded, and collapsed states are designed.
- No fake functionality or invented information appears.
- The final product feels calm, premium, rigorous, and professionally finished.
