import SwiftUI

// "In this session" (src/components/session/SessionRail.tsx): how the session's concepts stand, in
// order, and its conversations (FEATURES S-35, S-36, S-37, S-44). SessionView builds one `Props`
// and hands it to both pieces here, as the web spreads one `rail` object.
//
// iPhone presentation, against the web at 375 px: the web already hides the rail at this width and
// opens it from the "Concept n of m" pill as a bottom sheet (≤600 px). Native does the same: the
// pill in the navigation bar (shown as "n of m", the web's sr-only "Concept" ≤430 px) presents the
// session's inspector, which on iPhone is a system sheet with medium and large detents (large only
// at accessibility sizes). The sheet's own title bar carries "In this session" and Close, so the
// in-content heading is hidden there; the content (summary, meter, concepts, footer, conversations,
// New conversation) keeps the web's order. Nothing is dropped.
// iPad and Mac follow Laptop L: the same inspector is a trailing column, 320 pt by default (the
// web's right rail, 280 to 360 pt when the student drags it), shown when the session opens. In
// iPad Split View, where the width turns compact, it is the sheet again.
//
// What moved and why: on the web the pill only exists below 1,100 px, where the rail can't sit
// beside the chat. Natively it stays in the bar at every width and shows or hides the inspector, so
// the rail can be put away on iPad and Mac too (Apple's guidelines for inspectors; native spec,
// Study sessions; web-fixes row).
//
// Native touches: the system inspector (its column, separator and resizing on iPad and Mac, its
// sheet on iPhone with Liquid Glass at the medium detent), with the sheet's title, Close and
// detents in the system's bars; the concept count rolls (`.numericText()`). The rows, meter and
// footer inside keep the web look and its type (15, 13.5, 12.5 and 12 pt) on every device.

/// The rail itself: the inspector's column on iPad and Mac.
struct SessionRail: View {
    /// The web's Props.
    struct Props {
        var syllabus: [Syllabus.SyllabusItem]
        var status: [String: Syllabus.SessionStatus]
        /// The concept the tutor is on.
        var current: String?
        /// This session's saved conversations, newest first (`Progress.conversationsFor`), and the
        /// id of the one open.
        var conversations: [Progress.Conversation]
        var open: String
        var onOpenConversation: @MainActor (String) -> Void
        /// Starts a new conversation (concept standings stay, S-42); offered once the student has
        /// spoken in this one.
        var onNewConversation: (@MainActor () -> Void)?
    }

    /// One concept's mark, each named for VoiceOver (S-44).
    enum Mark: String, CaseIterable, Hashable, Sendable {
        case understood, shaky, current
        case notStarted = "not-started"

        var label: String {
            switch self {
            case .understood: "Understood"
            case .shaky: "Shaky"
            case .current: "Current"
            case .notStarted: "Not started"
            }
        }
    }

    let props: Props

    init(_ props: Props) {
        self.props = props
    }

    var body: some View {
        RailScroll(props: props, showsTitle: true, top: 20)
            .background(.surface)
    }

    // MARK: Logic (pinned to the web by SessionRailTests)

    nonisolated static let shakyNote = "Shaky, we’ll come back to it"

    nonisolated static func understoodOf(_ syllabus: [Syllabus.SyllabusItem], _ status: [String: Syllabus.SessionStatus]) -> Int {
        syllabus.filter { status[$0.id] == .understood }.count
    }

    /// "N of M understood", with " · K shaky" when any are.
    nonisolated static func summary(_ syllabus: [Syllabus.SyllabusItem], _ status: [String: Syllabus.SessionStatus]) -> String {
        let shaky = syllabus.filter { status[$0.id] == .shaky }.count
        let line = "\(understoodOf(syllabus, status)) of \(syllabus.count) understood"
        return shaky > 0 ? "\(line) · \(shaky) shaky" : line
    }

    /// The meter's fill, 0 to 1.
    nonisolated static func fraction(_ syllabus: [Syllabus.SyllabusItem], _ status: [String: Syllabus.SessionStatus]) -> Double {
        Double(understoodOf(syllabus, status)) / Double(max(syllabus.count, 1))
    }

    /// The concept highlighted: the tutor's current one, unless it is already understood.
    nonisolated static func nowID(_ syllabus: [Syllabus.SyllabusItem], _ status: [String: Syllabus.SessionStatus], current: String?) -> String? {
        syllabus.first { $0.id == current && status[$0.id] != .understood }?.id
    }

    nonisolated static func mark(for item: Syllabus.SyllabusItem, nowID: String?, status: [String: Syllabus.SessionStatus]) -> Mark {
        if item.id == nowID { return .current }
        switch status[item.id] {
        case .understood?: return .understood
        case .shaky?: return .shaky
        case nil: return .notStarted
        }
    }

    /// The sheet button's X: the current concept's place, or the one after those understood.
    nonisolated static func conceptNumber(_ syllabus: [Syllabus.SyllabusItem], _ status: [String: Syllabus.SessionStatus], current: String?) -> Int {
        if let at = syllabus.firstIndex(where: { $0.id == current }) { return at + 1 }
        return min(syllabus.count, understoodOf(syllabus, status) + 1)
    }

    /// "Concept X of Y".
    nonisolated static func conceptLabel(_ syllabus: [Syllabus.SyllabusItem], _ status: [String: Syllabus.SessionStatus], current: String?) -> String {
        "Concept \(conceptNumber(syllabus, status, current: current)) of \(syllabus.count)"
    }

    /// The web's `toLocaleDateString('en-US', { month: 'short', day: 'numeric' })`: "Jan 3".
    nonisolated static func date(_ t: Double, timeZone: TimeZone = .current) -> String {
        let style = Date.FormatStyle(locale: Locale(identifier: "en_US"), calendar: Calendar(identifier: .gregorian), timeZone: timeZone)
            .month(.abbreviated)
            .day()
        return Date(timeIntervalSince1970: t / 1000).formatted(style)
    }

    /// "Started Jan 3 · 2 conversations", from the oldest conversation; nil before the first.
    nonisolated static func startedLine(_ conversations: [Progress.Conversation], timeZone: TimeZone = .current) -> String? {
        guard let started = conversations.last?.startedAt else { return nil }
        let n = conversations.count
        return "Started \(date(started, timeZone: timeZone)) · \(n) \(n == 1 ? "conversation" : "conversations")"
    }

    /// A conversation row's right side: "3 messages", with " · open" on the open one.
    nonisolated static func conversationDetail(_ c: Progress.Conversation, open: String) -> String {
        let n = c.messages.count
        return "\(n) \(n == 1 ? "message" : "messages")\(c.id == open ? " · open" : "")"
    }
}

/// The "Concept X of Y" bar button (S-37): it shows and hides "In this session". Narrow, the web
/// hides "Concept" from sight but not from screen readers.
struct SessionRailButton: View {
    let props: SessionRail.Props
    let action: () -> Void

    @Environment(\.isRegularWidth) private var isRegularWidth

    /// Explicit, so the private environment values can't narrow the memberwise init.
    init(_ props: SessionRail.Props, action: @escaping () -> Void) {
        self.props = props
        self.action = action
    }

    var body: some View {
        let label = SessionRail.conceptLabel(props.syllabus, props.status, current: props.current)
        let n = SessionRail.conceptNumber(props.syllabus, props.status, current: props.current)
        Button(action: action) {
            Text(verbatim: isRegularWidth ? label : "\(n) of \(props.syllabus.count)")
                .textStyle(.label)
                .monospacedDigit()
                .foregroundStyle(.inkStrong)
                .contentTransition(.numericText())
                .motion(Motion.control, value: n)
        }
        .accessibilityLabel(label)
    }
}

/// "In this session" as the session's inspector: the web's 320 pt rail as a trailing column on iPad
/// and Mac, and its bottom sheet (medium and large detents; large only at accessibility sizes) on
/// iPhone and in iPad Split View. In the sheet, picking a conversation or New conversation closes
/// it at once, and Close dismisses it, as the web's sheet does.
struct SessionRailInspector: View {
    let props: SessionRail.Props
    let close: () -> Void

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ props: SessionRail.Props, close: @escaping () -> Void) {
        self.props = props
        self.close = close
    }

    var body: some View {
        if isRegularWidth {
            SessionRail(props)
                .inspectorColumnWidth(min: 280, ideal: 320, max: 360)
        } else {
            NavigationStack {
                RailScroll(props: sheetProps, showsTitle: false, top: 8)
                    .navigationTitle("In this session")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { close() }
                        }
                    }
            }
            .presentationDetents(detents)
            .presentationDragIndicator(.visible)
        }
    }

    /// Large only at accessibility sizes, so the concepts have the room.
    private var detents: Set<PresentationDetent> {
        typeSize.isAccessibilitySize ? [.large] : [.medium, .large]
    }

    /// The rail's actions, closing the sheet first.
    private var sheetProps: SessionRail.Props {
        var p = props
        let open = props.onOpenConversation
        let close = self.close
        p.onOpenConversation = { id in
            close()
            open(id)
        }
        if let new = props.onNewConversation {
            p.onNewConversation = {
                close()
                new()
            }
        }
        return p
    }
}

// MARK: - Content

/// The content scrolls; when it is shorter than the column or sheet, the footer sits at the bottom
/// (the web's `min-h-full` with `mt-auto`).
private struct RailScroll: View {
    let props: SessionRail.Props
    let showsTitle: Bool
    let top: CGFloat

    var body: some View {
        GeometryReader { g in
            ScrollView {
                RailContent(props: props, showsTitle: showsTitle)
                    .padding(.horizontal, 20)
                    .padding(.top, top)
                    .padding(.bottom, 24)
                    .frame(minHeight: g.size.height, alignment: .top)
            }
        }
    }
}

private struct RailContent: View {
    let props: SessionRail.Props
    /// The sheet titles itself in its navigation bar.
    let showsTitle: Bool

    @Namespace private var highlight

    var body: some View {
        let nowID = SessionRail.nowID(props.syllabus, props.status, current: props.current)
        let started = SessionRail.startedLine(props.conversations)
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 2) {
                ForEach(props.syllabus) { item in
                    ConceptRow(
                        item: item,
                        mark: SessionRail.mark(for: item, nowID: nowID, status: props.status),
                        now: item.id == nowID,
                        highlight: highlight
                    )
                }
            }
            // The current concept's band slides to the next one as the tutor moves on; a mark that
            // changes crossfades.
            .motion(Motion.reveal, value: nowID)
            .motion(Motion.crossfade, value: props.status)
            .padding(.top, 16)
            if started != nil || props.onNewConversation != nil {
                Spacer(minLength: 16)
                footer(started)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsTitle {
                Text("In this session")
                    .font(.inter(.semibold, size: 15, relativeTo: .headline))
                    .foregroundStyle(.inkStrong)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(verbatim: SessionRail.summary(props.syllabus, props.status))
                .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
                .monospacedDigit()
                .contentTransition(.numericText())
                .motion(Motion.morph, value: props.status)
            Meter(fraction: SessionRail.fraction(props.syllabus, props.status))
                .padding(.top, 2)
        }
    }

    private func footer(_ started: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let started {
                Text(verbatim: started)
                    .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                if props.conversations.count > 1 {
                    VStack(spacing: 0) {
                        ForEach(props.conversations) { c in
                            ConversationRow(conversation: c, open: props.open, onOpen: props.onOpenConversation)
                        }
                    }
                    .padding(.horizontal, -8)
                }
            }
            if let new = props.onNewConversation {
                // `.study-rail-new`: the web's outlined pill (the app's secondary) in 13 pt Ink
                // Strong, its MessageSquarePlus 16 px at stroke 1.75.
                Button { new() } label: {
                    Label {
                        Text("New conversation")
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    } icon: {
                        Image(icon: "lucide.message-square-plus")
                            .font(.system(size: 16, weight: .regular))
                    }
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(.inkStrong)
                }
                .pillButton(.secondary)
            }
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) {
            Rectangle().fill(.cardBorder).frame(height: 1)
        }
    }
}

/// The understood bar; the summary line above says the same, so VoiceOver skips it.
private struct Meter: View {
    let fraction: Double

    var body: some View {
        Capsule()
            .fill(.tab)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Capsule().fill(.meter).frame(width: g.size.width * fraction)
                }
            }
            .frame(height: 6)
            .clipShape(Capsule())
            .motion(Motion.morph, value: fraction)
            .accessibilityHidden(true)
    }
}

private struct ConceptRow: View {
    let item: Syllabus.SyllabusItem
    let mark: SessionRail.Mark
    let now: Bool
    let highlight: Namespace.ID

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ConceptMark(mark: mark)
            VStack(alignment: .leading, spacing: 4) {
                // One weight, so the title never reflows as the tutor moves on (the web's semibold
                // current concept is the band, the mark and Ink Strong here).
                Text(verbatim: item.title)
                    .font(.inter(.regular, size: 13.5, relativeTo: .subheadline))
                    // The web's 1.35 line height over Inter's natural 1.21.
                    .lineSpacing(13.5 * (1.35 - 1.21))
                    .foregroundStyle(now ? Color.inkStrong : Color.ink)
                if now {
                    Text(verbatim: item.goal)
                        .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                        .lineSpacing(12.5 * (1.45 - 1.21))
                        .foregroundStyle(.cardBody)
                }
                if mark == .shaky {
                    Text(verbatim: SessionRail.shakyNote)
                        .font(.inter(.regular, size: 12, relativeTo: .caption))
                        .foregroundStyle(.shaky)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            // The band slides to the next concept; with Reduce Motion it only crossfades.
            if now {
                if reduceMotion {
                    RoundedRectangle(cornerRadius: 8).fill(.row)
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.row)
                        .matchedGeometryEffect(id: "now", in: highlight)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Understood is a filled check, shaky half filled, current a ring with a dot, not started a
/// faint ring. Keyed on the mark, so a change crossfades in.
private struct ConceptMark: View {
    let mark: SessionRail.Mark

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 16

    var body: some View {
        symbol
            .font(.system(size: size))
            .frame(width: size, height: size)
            .padding(.top, 2)
            .id(mark)
            .transition(.opacity)
            .accessibilityLabel(mark.label)
    }

    @ViewBuilder private var symbol: some View {
        switch mark {
        case .understood:
            Image(systemName: "checkmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.surface, .meter)
        case .shaky:
            Image(systemName: "circle.righthalf.filled").foregroundStyle(.shaky)
        case .current:
            Image(systemName: "smallcircle.filled.circle").foregroundStyle(.meter)
        case .notStarted:
            Image(systemName: "circle").foregroundStyle(.iconFaint)
        }
    }
}

/// One saved conversation: when it was last used and how long it is. The open one does nothing.
private struct ConversationRow: View {
    let conversation: Progress.Conversation
    let open: String
    let onOpen: @MainActor (String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isOpen = conversation.id == open
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        Button {
            if !isOpen { onOpen(conversation.id) }
        } label: {
            // One weight (the web's medium open row is Ink Strong and " · open" here), so switching
            // conversations never reflows a row.
            layout {
                Text(verbatim: SessionRail.date(conversation.updatedAt))
                    .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                    .foregroundStyle(isOpen ? Color.inkStrong : Color.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: SessionRail.conversationDetail(conversation, open: open))
                    .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .monospacedDigit()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: Self.minHeight, alignment: .leading)
            .contentShape(.rect(cornerRadius: 6))
        }
        // The system's press and focus effect, and (iPad) its pointer highlight for the web's hover.
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    /// 36 pt on the Mac, the 44 pt touch height on iPhone and iPad.
    #if os(macOS)
    private static let minHeight: CGFloat = 36
    #else
    private static let minHeight: CGFloat = 44
    #endif
}

#Preview("Rail") {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let syllabus = Syllabus.syllabusFor("acc-fs-1", in: catalog)
    SessionRail(SessionRail.Props(
        syllabus: syllabus,
        status: [:],
        current: syllabus.first?.id,
        conversations: [],
        open: "new",
        onOpenConversation: { _ in }
    ))
    .environment(\.content, catalog)
}

#Preview("Inspector") {
    @Previewable @State var shown = true
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let syllabus = Syllabus.syllabusFor("acc-fs-1", in: catalog)
    let props = SessionRail.Props(
        syllabus: syllabus,
        status: [:],
        current: syllabus.first?.id,
        conversations: [],
        open: "new",
        onOpenConversation: { _ in }
    )
    NavigationStack {
        Color.clear
            .background(.page)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    SessionRailButton(props) { shown.toggle() }
                }
            }
            .inspector(isPresented: $shown) {
                SessionRailInspector(props) { shown = false }
            }
    }
    .environment(\.content, catalog)
}
