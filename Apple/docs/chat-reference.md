# Chat reference: how ChatGPT's phone layout behaves

Observed 2026-11-21 in Safari on the one iPhone simulator, signed in, phone width. Behaviour only,
in our own words; the Coach borrows the behaviour and layout, never the name, logo, art or copy.
Nothing from the account's own chats is recorded here.

## Top bar

| State | Left | Centre | Right |
|---|---|---|---|
| New chat, empty | Sidebar button | Two-way switch (Chat and a second mode) | Temporary chat button (outline) |
| Temporary chat, empty | Sidebar button | Nothing (the switch goes) | Temporary chat button, filled |
| In a conversation | Sidebar button, then New chat (pencil) | The chat's title, cut with "…" | Nothing; in a temporary chat a dashed bubble with "Temporary" |

- The temporary chat button is one icon in one place. Outline is off, filled is on. A second tap
  turns it off.
- New chat (pencil) only shows once there is a conversation, beside the sidebar button, and as
  the first row of the sidebar. It never sits where the temporary chat button sits.
- Turning temporary chat on or off keeps the words already typed in the field.

## Empty state

- One centred question in large type, in the upper middle.
- Three suggestion rows above the composer, each an outline icon and a short phrase, left-aligned,
  no boxes.
- One small grey line of fine print above the composer.
- Temporary chat: the heading is the mode's name with one line under it; no suggestions.
- As soon as the field has words, the suggestion rows go.

## Composer

- One rounded card. The field on its own row, growing by line; under it "+" at the left, then the
  model picker, the dictation mic and the end button at the right.
- End button: live voice (filled, brand colour, waveform) while the field is empty; Send (arrow)
  once there are words; Stop (square) while a reply is being written; back to Send after.
- Temporary chat: no live voice. The end button is Send, grey until there are words, then dark.
- "+" opens a panel above the composer: rows of icon, name and a grey one-line description.
- The keyboard comes up only on a tap in the field; a check button above the keyboard hides it.
  With the keyboard up the page scrolls so the composer sits right above it.

## A reply

- The sent message is a bubble at the right (dashed outline in a temporary chat) with Copy and
  Edit under it.
- The message scrolls to the top of the screen and the reply writes itself under it, new words
  fading in. The page does not follow the reply down.
- When the reply runs past the screen a round "down" button floats centred above the composer;
  tapping it jumps to the end.
- Under a finished reply: Copy, Read aloud, and "…" which shows the time and Retry.
- Headings, bold, numbered lists and formulas are rendered; nothing is clipped.

## Sidebar

- Slides in from the left over the chat; the chat stays visible, dimmed, at the right.
- Header with the product's name, Search and Close. Then New chat, then groups with a small grey
  heading each, then Recents: one line per chat, cut with "…", with Pin and "…" at the right.
- A chat still being answered shows a small spinner in its row.

## Voice

- Dictation mic: the icon turns into a spinner while the microphone is being asked for.
- Not observed: the recording state, the transcript landing in the field, and live voice. Safari
  in the simulator never delivered microphone audio, so the mic stayed on its spinner.

## Where the Coach already matches, and what was changed

| Area | Coach before | Now |
|---|---|---|
| Top bar, empty | Same layout; Study showed New conversation where Chat showed Temporary chat | Same Temporary chat button on both |
| Temporary chat | Kept the live voice button | No live voice; Send in the end slot |
| Empty state, composer, suggestion rows, "+" panel, Stop | Match | Unchanged |

## Not ported (no backend, so no fake buttons)

Model picker, image creation, web search, projects, deep research, camera, sketch, photo upload.

## Ported after the first pass

- A sent message goes to the top of the screen and the reply writes itself under it; the page no
  longer follows the reply down, and the round "down" button shows as soon as the reply runs past
  the screen (ChatView `pinned`). An old chat still opens at its end.
