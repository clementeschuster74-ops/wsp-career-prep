import SwiftUI

// Port of src/components/coach/CoachSwitch.tsx (FEATURES C-02), styled by `.coach-switch` and
// `.slide-indicator` in src/index.css.
//
// The AI Coach's small Chat | Study switch: two equal tabs (at least 96 pt wide, 44 pt tall, 18 pt
// side padding) on a capsule Surface track with a 1 pt Control Border, and the shared sliding
// indicator as the Bankers' Green Soft pill (inset 4 pt, 1 pt Bankers' Green ring) under the
// selected one. Labels are 13 px medium in Card Body, Ink Strong on hover, Bankers' Green when
// selected. The pill slides with Motion.reveal (a crossfade with Reduce Motion on).
//
// Keyboard (the web's roving tabs): the switch is one Tab stop, the selected tab. Arrow keys
// (wrapping), Home and End move to another tab, and selection follows focus, as in a segmented
// control. VoiceOver reads a tab bar named "AI Coach" with the selected tab marked selected.
// The web's `aria-controls` (panelId) has no SwiftUI counterpart, so the switch takes no panel id.
//
// iPhone layout (web at 375 px): nothing moved. The switch keeps its look and sits where the web's
// phone rule puts it (CoachStartView: its own row under the title and role, which the iPhone's
// navigation bar holds), stretched to the full width with two equal halves as in the web's 375 px
// shot; the labels are 16 px there, as the web's max-width 700px rule sets them.
// It grows with Dynamic Type: the tabs keep a 44 pt minimum and get taller at AX sizes, never
// clipping.

/// The two tabs, in the web's order (Chat, then Sessions), and their labels.
private let tabs = CoachMode.CoachTab.allCases

private func label(_ tab: CoachMode.CoachTab) -> String {
    switch tab {
    case .chat: "Chat"
    case .sessions: "Study"
    }
}

struct CoachSwitch: View {
    let value: CoachMode.CoachTab
    let onChange: (CoachMode.CoachTab) -> Void

    /// Explicit: the private `@State` would make the memberwise init file-private.
    init(value: CoachMode.CoachTab, onChange: @escaping (CoachMode.CoachTab) -> Void) {
        self.value = value
        self.onChange = onChange
    }

    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var indicator
    @FocusState private var focused: CoachMode.CoachTab?
    @State private var hovered: CoachMode.CoachTab?

    /// 13 px medium at Laptop L, 16 px on phones (the web's max-width 700px rule), with Dynamic Type.
    private var labelFont: Font {
        Font.custom(TextStyle.Weight.medium.postScriptName, size: regular ? 13 : 16, relativeTo: regular ? .footnote : .body)
    }

    var body: some View {
        // Equal tabs (the web's grid-auto-columns: 1fr): each fills the row. At Laptop L the row
        // takes the widest tab's ideal width for both; on phones it spans the header's width, as
        // the web's grid item stretches across its row.
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                button(tab)
            }
        }
        .fixedSize(horizontal: regular, vertical: false)
        .background(.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(.controlBorder, lineWidth: 1))
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end]) { press in
            guard let focused, let i = tabs.firstIndex(of: focused) else { return .ignored }
            let to = switch press.key {
            case .rightArrow, .downArrow: i + 1
            case .leftArrow, .upArrow: i - 1
            case .home: 0
            default: tabs.count - 1
            }
            let next = tabs[(to + tabs.count) % tabs.count]
            if next != value { onChange(next) }
            return .handled
        }
        // Selection follows focus: once the new tab is selected (and so the Tab stop), focus moves to it.
        .onChange(of: value) { _, now in
            if focused != nil { focused = now }
        }
        .animation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion), value: value)
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityLabel("AI Coach")
    }

    private func button(_ id: CoachMode.CoachTab) -> some View {
        let selected = id == value
        return Button {
            if !selected { onChange(id) }
        } label: {
            // Both labels sit hidden under the visible one, so each tab is as wide as the widest
            // (the web's 1fr columns) at every text size.
            ZStack {
                ForEach(tabs, id: \.self) { Text(label($0)).hidden().accessibilityHidden(true) }
                Text(label(id))
            }
                .font(labelFont)
                .foregroundStyle(selected ? Color.brand : hovered == id ? Color.inkStrong : Color.cardBody)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .frame(minWidth: 96, maxWidth: .infinity, minHeight: 44)
                .background {
                    if selected {
                        // The sliding pill: Bankers' Green Soft inside a 4 pt clear border, ringed in
                        // Bankers' Green.
                        Capsule()
                            .fill(.brandSoft)
                            .overlay(Capsule().strokeBorder(.brand, lineWidth: 1))
                            .padding(4)
                            .matchedGeometryEffect(id: "pill", in: indicator)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // One Tab stop: the selected tab, plus the focused one until focus has moved on.
        .focusable(selected || focused == id)
        .focused($focused, equals: id)
        .focusEffectDisabled()
        // The web's :focus-visible ring: 2 pt Focus, 3 pt outside the tab.
        .overlay {
            if focused == id {
                Capsule().stroke(.focus, lineWidth: 2).padding(-4)
            }
        }
        .onHover { hovered = $0 ? id : (hovered == id ? nil : hovered) }
        .motion(Motion.feedback, value: hovered)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#Preview("Coach switch") {
    @Previewable @State var tab = CoachMode.CoachTab.chat
    CoachSwitch(value: tab) { tab = $0 }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.page)
}
