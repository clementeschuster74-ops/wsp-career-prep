import SwiftUI

// The coordinator's open question, docked above the composer (src/components/mock/QuestionCard.tsx):
// numbered options (or checkboxes, to pick several), then "Something else", which moves to the
// composer to answer in their own words, with Skip (take the default) or Done. With a hardware
// keyboard: ↑/↓ move, Return picks, 1–9 pick directly. It rises in as each question opens (the web's
// enter-rise: 8pt over Motion.disclosure, a fade only with Reduce Motion); while the
// coordinator replies (`busy`) it stays in place, dimmed and out of reach. The coordinator gives each
// question its own identity (`.id`), so a new question starts fresh.
//
// Look, the 2026-10-29 redesign (Figma 61 and its adjust sheet): no box. The question is a Title 1
// heading over one grouped list of rows on a Card group (20 pt corners, a hairline, inset
// hairlines), each row Title 2 (its tag in Muted) with its detail or the reason it's disabled as
// one Callout line; "Something else" and Skip are text buttons under it (Prep Cyan), Done a Prep
// Cyan pill once something is ticked. The confirmation ("Ready to begin?") is three actions
// instead: Start interview (Ink pill), Adjust setup (Row pill) and "Something else". The keyboard
// highlight and the Return hint show only with a hardware keyboard or a pointer, and the option
// numbers only then too (always on the Mac), as the web hides them for a coarse pointer (M-03): on
// touch nothing can type a number, move the highlight or press Return. A checkbox keeps its box,
// an outline in Control Border while off. Every row and button is at least 44 pt tall; at
// accessibility sizes the footer's buttons stack. Where it sits is the coordinator's call
// (MockCoordinator.swift): in the page in place of the composer on iPhone, docked above the
// composer on iPad and Mac.

/// One choice on the card.
struct CardOption: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    var detail: String? = nil
    /// Shown after the label, e.g. "(recommended)".
    var tag: String? = nil
    /// Why it can't be picked, when it can't.
    var disabled: String? = nil
}

/// The card's keyboard rules (QuestionCard.tsx:43-86), apart from the view so they can be pinned.
enum CardKeys {
    /// Where the highlight starts: the first option that can be picked, or 0.
    static func first(_ options: [CardOption]) -> Int {
        options.firstIndex { $0.disabled == nil } ?? 0
    }

    /// ↑/↓: the next option `delta` away that can be picked, wrapping round. With none pickable it
    /// comes back to where it started.
    static func step(from index: Int, by delta: Int, in options: [CardOption]) -> Int {
        let count = options.count
        guard count > 0 else { return index }
        var i = index
        for _ in 0..<count {
            i = ((i + delta) % count + count) % count
            if options[i].disabled == nil { break }
        }
        return i
    }

    /// 1–9: the index a digit key picks, when there's an option with that number.
    static func digit(_ characters: String, count: Int) -> Int? {
        guard characters.count == 1, let n = Int(characters), (1...9).contains(n), n <= count else { return nil }
        return n - 1
    }
}

struct MockQuestionCard: View {
    /// Pick several, then Done.
    struct Multi {
        let selected: [String]
        let onToggle: (String) -> Void
        let onDone: () -> Void
    }

    let title: String
    let active: Bool
    let busy: Bool
    let options: [CardOption]
    let multi: Multi?
    let onPick: (CardOption) -> Void
    /// "Something else": answer in the composer instead.
    let onOther: () -> Void
    let onSkip: (() -> Void)?
    /// Whether the composer has keyboard focus (the host's FocusState). While it does, typing goes
    /// there and the card's keys stay off, as on the web.
    let composerFocused: Bool
    /// The confirmation: its options are the actions of the screen (pills), not rows.
    let actions: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var badgeSize: CGFloat = 28
    @State private var focus: Int
    @State private var shown = false
    @State private var pointerInside = false
    @FocusState private var keyboardFocused: Bool

    init(
        title: String,
        active: Bool = true,
        busy: Bool = false,
        options: [CardOption],
        multi: Multi? = nil,
        onPick: @escaping (CardOption) -> Void,
        onOther: @escaping () -> Void,
        onSkip: (() -> Void)? = nil,
        composerFocused: Bool = false,
        actions: Bool = false
    ) {
        self.title = title
        self.active = active
        self.busy = busy
        self.options = options
        self.multi = multi
        self.onPick = onPick
        self.onOther = onOther
        self.onSkip = onSkip
        self.composerFocused = composerFocused
        self.actions = actions
        _focus = State(initialValue: CardKeys.first(options))
    }

    /// Keys work while the question is open and the coordinator isn't replying.
    private var keysOn: Bool { active && !busy }

    /// The highlight, its ring and the Return hint describe the keyboard and pointer, so they show
    /// while the card has keyboard focus or the pointer is over it. A touch-only iPhone never gives
    /// the card keyboard focus, so it shows plain numbered rows.
    private var highlights: Bool { keyboardFocused || pointerInside }

    var body: some View {
        Group {
            if actions { actionList } else { rowList }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(shown ? (busy ? 0.5 : 1) : 0)
        .offset(y: shown || reduceMotion ? 0 : 8)
        .motion(Motion.feedback, value: busy)
        // Out of reach while the coordinator replies (the web's inert). Inside the focusable card,
        // so a card that has focus keeps it through the reply instead of dropping it to nowhere;
        // its keys stay off meanwhile (keysOn).
        .disabled(busy)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .onHover { pointerInside = $0 }
        .focusable(active)
        .focused($keyboardFocused)
        // The web listens on the window, so its keys work anywhere but while typing. Here the card
        // takes keyboard focus as it opens mid-conversation, and again when typing stops, but never
        // from the composer (so never drops the iPhone keyboard).
        .task(id: keysOn && !composerFocused) {
            if keysOn && !composerFocused { keyboardFocused = true }
        }
        .onKeyPress { press in handle(press) }
        .sensoryFeedback(.selection, trigger: multi?.selected)
        .onAppear {
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { shown = true }
        }
    }

    /// The question, then its options as one grouped list, then the way out of the list.
    private var rowList: some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            Text(title)
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.id) { i, option in
                    if i > 0 { hairline }
                    row(option, at: i)
                }
            }
            .background(.surface, in: .rect(cornerRadius: Corner.card, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.cardBorderHover, lineWidth: 1) }
            .clipShape(.rect(cornerRadius: Corner.card, style: .continuous))
            footer
        }
    }

    /// The confirmation: "Ready to begin?" over the actions, Start interview first.
    private var actionList: some View {
        VStack(spacing: Space.snug) {
            Text(title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(options.enumerated()), id: \.element.id) { i, option in
                Button { choose(i) } label: { Text(option.label).frame(maxWidth: .infinity) }
                    .pillButton(i == 0 ? .primary : .secondary, size: .large)
            }
            Button("Something else", action: onOther)
                .pillButton(.tertiary, size: .large)
        }
    }

    private var hairline: some View {
        Rectangle().fill(.cardBorder).frame(height: 1).padding(.leading, Space.base).accessibilityHidden(true)
    }

    private func row(_ option: CardOption, at i: Int) -> some View {
        let on = multi?.selected.contains(option.id) ?? false
        let focused = focus == i && highlights
        let lit = focused && option.disabled == nil
        return Button {
            focus = i
            choose(i)
        } label: {
            HStack(spacing: Space.snug) {
                badge(number: i + 1, on: on, focused: focused)
                VStack(alignment: .leading, spacing: 2) {
                    optionText(option)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                    if let line = option.disabled ?? option.detail {
                        Text(line)
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if lit && multi == nil {
                    Image(icon: "lucide.corner-down-left")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(.iconMuted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.base)
            .frame(minHeight: 44)
            // The current row is the web's Row fill; keyboard focus is the system's ring on the card.
            .background { if lit { Color.row } }
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .disabled(option.disabled != nil)
        .opacity(option.disabled == nil ? 1 : 0.45)
        .help(option.disabled ?? "")
        .onHover { inside in
            if inside && option.disabled == nil { focus = i }
        }
        .accessibilityAddTraits(multi != nil && on ? .isSelected : [])
    }

    /// The label, then its tag in Muted.
    private func optionText(_ option: CardOption) -> Text {
        guard let tag = option.tag else { return Text(option.label) }
        return Text("\(option.label) \(Text(tag).foregroundStyle(.muted))")
    }

    /// The option's checkbox when picking several (filled in Ink Strong when on, an outline when
    /// off), else its bare number for the keyboard, only while one is connected.
    @ViewBuilder private func badge(number: Int, on: Bool, focused: Bool) -> some View {
        if multi != nil {
            ZStack {
                if on {
                    RoundedRectangle(cornerRadius: 6).fill(.inkStrong)
                    Image(icon: "lucide.check").font(.system(.footnote, weight: .bold)).foregroundStyle(.onInk)
                } else {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(.controlBorder)
                }
            }
            .frame(width: badgeSize, height: badgeSize)
            .accessibilityHidden(true)
        } else if keyboard {
            Text("\(number)")
                .textStyle(.callout)
                .monospacedDigit()
                .foregroundStyle(focused ? Color.inkStrong : Color.muted)
                .frame(width: badgeSize, height: badgeSize)
                .accessibilityHidden(true)
        }
    }

    /// The numbers are for typing: always on the Mac; elsewhere while the card has keyboard focus
    /// (only a hardware keyboard gives it) or a pointer is over it.
    private var keyboard: Bool {
        #if os(macOS)
        true
        #else
        highlights
        #endif
    }

    /// "Something else", which moves to the composer, with Skip (take the default) or Done.
    private var footer: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .center, spacing: Space.tight))
            : AnyLayout(HStackLayout(spacing: Space.base))
        return layout {
            Button("Something else", action: onOther)
                .pillButton(.tertiary)
            #if os(iOS)
            // The system's pointer highlight (iPad) in place of the web's hover colour.
            .hoverEffect(.highlight)
            #endif
            if let multi {
                // Before a pick, the system's disabled look (web-fixes: pill buttons).
                Button("Done", action: multi.onDone)
                    .pillButton(.brand)
                    .disabled(multi.selected.isEmpty)
            } else if let onSkip {
                Button("Skip", action: onSkip)
                    .pillButton(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func choose(_ i: Int) {
        guard options.indices.contains(i), options[i].disabled == nil else { return }
        if let multi { multi.onToggle(options[i].id) } else { onPick(options[i]) }
    }

    /// The web's window key handler (QuestionCard.tsx:56-87). The card holds keyboard focus while its
    /// question is open, so typing in the composer takes focus away and the keys stop, as on the web.
    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard keysOn, !options.isEmpty else { return .ignored }
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if press.key == .downArrow {
            focus = CardKeys.step(from: focus, by: 1, in: options)
        } else if press.key == .upArrow {
            focus = CardKeys.step(from: focus, by: -1, in: options)
        } else if press.key == .return {
            choose(focus)
        } else if let i = CardKeys.digit(press.characters, count: options.count) {
            choose(i)
        } else {
            return .ignored
        }
        return .handled
    }
}

#Preview {
    MockQuestionCard(
        title: "Ready to begin?",
        options: [
            CardOption(id: "start", label: "Start interview"),
            CardOption(id: "adjust", label: "Adjust setup"),
        ],
        onPick: { _ in },
        onOther: {}
    )
    .padding()
    .background(.page)
}
