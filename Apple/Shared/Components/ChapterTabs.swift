import SwiftUI

/// Topic chips, one per topic (src/components/home/ChapterTabs.tsx): the selected one is highlighted
/// in Bankers' Green. They wrap onto another row when they don't fit; iPhone (compact width) gets a
/// "Topic" menu instead, as the web's phones get a select.
///
/// iPhone (the web at 375 px, its `max-width: 900px` `.mobile-topic-picker`): nothing moved. The
/// web's phone shows its "Topic" label and a full-width bordered select (16 px, 44 px tall) in
/// place of the chips; native draws that same box, and the select's option list is the system menu
/// it opens (the platform's picker, as iOS Safari's select is). Options read "Accounting (120)".
/// At accessibility sizes the label goes above the box so the topic's name keeps the width.
/// iPad and Mac: the web's chip row at Laptop L (12 px, 34 px chips, `gap-2` both ways, wrapping,
/// the selected chip Brand Soft with a Brand border), with the web's roving arrow keys and its
/// focus ring (2 pt Progress Green, 3 pt outside the chip). On iPad each chip's hit area reaches
/// 44 pt without moving anything, as the web's `.touch-target` does on a touch screen.
///
/// Native touches: the selected chip's fill and border slide to the newly picked chip
/// (`matchedGeometryEffect`; with Reduce Motion it just changes, as on the web); a count that
/// changes rolls to its new number (`.numericText()`, a fade with Reduce Motion); pointer hover on
/// iPad and the Mac.
///
/// `order` puts the topics in another order (e.g. by role; every topic in catalog order when nil).
/// `all` adds a last choice for every topic, selected when `value` is nil. `count` puts a number
/// beside each topic's name.
struct ChapterTabs: View {
    /// The extra last choice (the web's `all`): Your list's "All topics".
    struct All {
        let label: String
        var count: Int? = nil
        let onSelect: () -> Void
    }

    let value: String?
    let onChange: (String) -> Void
    let order: [String]?
    let all: All?
    let count: ((String) -> Int)?

    init(
        value: String?,
        onChange: @escaping (String) -> Void,
        order: [String]? = nil,
        all: All? = nil,
        count: ((String) -> Int)? = nil
    ) {
        self.value = value
        self.onChange = onChange
        self.order = order
        self.all = all
        self.count = count
    }

    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The selected chip's highlight, which slides between chips.
    @Namespace private var highlight

    private var topics: [String] { order ?? content.chapters.map(\.name) }

    var body: some View {
        if !topics.isEmpty || all != nil {
            if isRegularWidth { chips } else { picker }
        }
    }

    // MARK: Choices

    private enum Choice: Hashable {
        case topic(String), all
    }

    /// What's selected, if it's one of the choices shown: a topic in `order`, or All when `value` is nil.
    private var selected: Choice? {
        guard let value else { return all == nil ? nil : .all }
        return topics.contains(value) ? .topic(value) : nil
    }

    private var choices: [Choice] { topics.map(Choice.topic) + (all != nil ? [Choice.all] : []) }

    private func label(_ choice: Choice) -> String {
        switch choice {
        case .topic(let name): name
        case .all: all?.label ?? ""
        }
    }

    private func number(_ choice: Choice) -> Int? {
        switch choice {
        case .topic(let name): count?(name)
        case .all: all?.count
        }
    }

    private func pick(_ choice: Choice) {
        switch choice {
        case .topic(let name): onChange(name)
        case .all: all?.onSelect()
        }
    }

    // MARK: iPhone: the "Topic" menu

    @Environment(\.dynamicTypeSize) private var typeSize

    /// The web's select: options read "Accounting (120)" and "All topics (310)". With nothing
    /// selected it shows the first option, as a browser does.
    private var picker: some View {
        let shown = selected ?? choices.first ?? .all
        let text = ChapterTabRules.optionLabel(label(shown), count: number(shown))
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            // `.mobile-topic-picker`: 13 px Muted, regular weight.
            Text("Topic")
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
            SwiftUI.Menu {
                Picker(selection: Binding(get: { shown }, set: { choice in
                    if choice != selected { pick(choice) }
                })) {
                    ForEach(choices, id: \.self) { choice in
                        Text(verbatim: ChapterTabRules.optionLabel(label(choice), count: number(choice)))
                            .tag(choice)
                    }
                } label: {
                    Text("Topic")
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 8) {
                    Text(verbatim: text)
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // The select's own arrow, as the web's phone draws it.
                    Image(systemName: "chevron.down")
                        .imageScale(.small)
                        .foregroundStyle(.iconMuted)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.fieldBorder))
                .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .accessibilityLabel("Topic")
            .accessibilityValue(Text(verbatim: text))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: iPad and Mac: the chip row

    @FocusState private var focused: Choice?
    /// The chip the arrow keys moved to while focus is in the row; nil when focus is elsewhere.
    @State private var roving: Choice?

    /// The row's one Tab stop (ChapterTabs.tsx:29): the chip the arrows reached, else the selected
    /// chip, else the first.
    private var tabStop: Choice? { roving ?? selected ?? choices.first }

    /// The web's tablist: one chip per topic, then All. Only one chip is a Tab stop; arrow keys,
    /// Home and End move focus between the chips (wrapping), as the web's roving tabs do, and Return
    /// or Space picks the focused one. Moving focus doesn't select, as on the web.
    private var chips: some View {
        ChipFlow(spacing: 8) {
            ForEach(choices, id: \.self) { choice in
                Chip(
                    label: label(choice), number: number(choice), selected: choice == selected,
                    highlight: reduceMotion ? nil : highlight
                ) {
                    pick(choice)
                }
                // The chip that has focus stays focusable until focus has moved on, so focus never
                // drops out of the row between two chips. Keyboard focus only (`.activate`): a click
                // or tap doesn't focus a chip, as the web's ring shows only for the keyboard.
                .focusable(choice == tabStop || choice == focused, interactions: .activate)
                .focused($focused, equals: choice)
                .focusEffectDisabled()
            }
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end]) { press in
            let step: ChapterTabRules.Step = switch press.key {
            case .rightArrow, .downArrow: .next
            case .leftArrow, .upArrow: .previous
            case .home: .first
            default: .last
            }
            guard let focused, let i = choices.firstIndex(of: focused),
                  let to = ChapterTabRules.move(from: i, step, count: choices.count) else { return .ignored }
            // The target becomes focusable in this update; focus moves once it is (onChange below).
            // Already the roving chip (focus reached another chip some other way), it's focusable
            // now and roving won't change, so focus moves straight there.
            if choices[to] == roving { self.focused = choices[to] } else { roving = choices[to] }
            return .handled
        }
        .onChange(of: roving) { _, target in
            if let target { focused = target }
        }
        .onChange(of: focused) { _, now in
            // Focus left the row (the web's onBlur): the Tab stop goes back to the selected chip.
            if now == nil { roving = nil }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Topic")
    }
}

/// One topic chip: 34 pt tall, Row Tint at rest, Bankers' Green Soft with a green border and text
/// when selected; hover deepens an unselected chip to Tab Tint. On iPad its hit area is 44 pt tall
/// (5 pt above and below, not drawn and not taking room); the Mac keeps the web's 34 pt.
private struct Chip: View {
    let label: String
    let number: Int?
    let selected: Bool
    /// Where the selected highlight slides; nil with Reduce Motion.
    let highlight: Namespace.ID?
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ChipFace(label: label, number: number, selected: selected, hovering: hovering, highlight: highlight)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        .motion(Motion.control, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The chip's face, inside the button so it can read the chip's keyboard focus.
private struct ChipFace: View {
    let label: String
    let number: Int?
    let selected: Bool
    let hovering: Bool
    let highlight: Namespace.ID?

    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: label)
                .foregroundStyle(selected ? Color.brand : hovering ? Color.inkStrong : Color.cardBody)
                .multilineTextAlignment(.leading)
            if let number {
                Text(verbatim: "\(number)")
                    .monospacedDigit()
                    .foregroundStyle(selected ? Color.brand : Color.muted)
                    .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(number)))
                    .motion(Motion.control, value: number)
            }
        }
        // `text-[12px]`, `font-medium` when selected.
        .font(.custom((selected ? TextStyle.Weight.medium : .regular).postScriptName, size: 12, relativeTo: .caption))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(minHeight: 34)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 7)
                    .fill(.brandSoft)
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.brand))
                    .modifier(Slide(id: "selected-chip", namespace: highlight))
            } else {
                RoundedRectangle(cornerRadius: 7).fill(hovering ? Color.tab : Color.row)
            }
        }
        // DESIGN.md's ring: 2 pt Progress Green, 3 pt outside the chip, never animated.
        .overlay {
            if isFocused {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.focus, lineWidth: 2).padding(-5)
                    .allowsHitTesting(false)
            }
        }
        #if os(iOS)
        .contentShape(Rectangle().inset(by: -5))
        #else
        .contentShape(Rectangle())
        #endif
    }
}

/// `matchedGeometryEffect` when there's a namespace (Reduce Motion off), nothing otherwise.
private struct Slide: ViewModifier {
    let id: String
    let namespace: Namespace.ID?

    @ViewBuilder func body(content: Content) -> some View {
        if let namespace {
            content.matchedGeometryEffect(id: id, in: namespace)
        } else {
            content
        }
    }
}

/// Lays chips out left to right and wraps them onto the next row when they don't fit (the web's
/// `flex flex-wrap gap-2`: 8 pt between chips and between rows). A chip wider than the row (long
/// text at accessibility sizes) gets the row's width.
private struct ChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            widest = max(widest, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }
}

/// ChapterTabs' rules that aren't layout, kept apart so ChapterTabsTests can pin them.
enum ChapterTabRules {
    /// The web's `rovingTabs` keys: ArrowRight/ArrowDown, ArrowLeft/ArrowUp, Home, End.
    enum Step: Sendable {
        case next, previous, first, last
    }

    /// An option of the phone menu: the name, then the count in parentheses when there is one
    /// ("Accounting (120)", "All topics (310)").
    static func optionLabel(_ name: String, count: Int?) -> String {
        count.map { "\(name) (\($0))" } ?? name
    }

    /// Where focus goes from chip `index` of `count`: one along, wrapping at either end, or the
    /// first or last. Nil when there are no chips or `index` isn't one of them.
    static func move(from index: Int, _ step: Step, count: Int) -> Int? {
        guard count > 0, (0..<count).contains(index) else { return nil }
        let to = switch step {
        case .next: index + 1
        case .previous: index - 1
        case .first: 0
        case .last: count - 1
        }
        return (to + count) % count
    }
}

#Preview {
    @Previewable @State var topic: String? = "Accounting"
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    ChapterTabs(
        value: topic,
        onChange: { topic = $0 },
        all: .init(label: "All topics", count: catalog.all.count, onSelect: { topic = nil }),
        count: { catalog.topicQuestions[$0]?.count ?? 0 }
    )
    .padding()
    .background(.page)
    .environment(\.content, catalog)
}
