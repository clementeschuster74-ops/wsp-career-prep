import SwiftUI

/// src/components/report/Dashboard.tsx: Home's shared card. `Panel`, `PanelRows` and `Bar` are a
/// section, its rows and the thin meter, which Home, ScoreTrendView and PlacementTestView use; the
/// weekly goal is Home's (HomeGlance.swift), and the interview date field the profile's.
///
/// Native touches: system meters, `GroupBox` cards on iPad and Mac.

// MARK: - Panel and Bar

extension EnvironmentValues {
    /// True inside the iPhone Home list: each `Panel` is then one of its `Section`s.
    @Entry var panelsInList = false
    /// True on Home: each `Panel` is then a card (surface, hairline, 20 pt corners, 16 pt sides)
    /// under a 44 pt heading in the web's ink.
    @Entry var bentoTiles = false
}

/// A section of the page: its heading (with an optional action on the right) over one card, the
/// web's Panel. On the iPhone Home list (`panelsInList`) it is a `Section` with the heading as its
/// header and Surface rows; on iPad and Mac the heading sits over a `GroupBox` in the web's card
/// colours (Surface, a Card Border hairline, 12 pt corners).
struct Panel<Action: View, Content: View>: View {
    let title: String
    /// Rows that run to the card's bottom edge (their own height is the space), not text that
    /// needs 16 pt under it. Only on Home's cards.
    let rows: Bool
    let action: Action
    let content: Content

    @Environment(\.panelsInList) private var inList
    @Environment(\.bentoTiles) private var bento
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, rows: Bool = false, @ViewBuilder action: () -> Action, @ViewBuilder content: () -> Content) {
        self.title = title
        self.rows = rows
        self.action = action()
        self.content = content()
    }

    var body: some View {
        if bento {
            VStack(alignment: .leading, spacing: 0) {
                heading
                VStack(alignment: .leading, spacing: 0) { content }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, rows ? 4 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .homeCardSurface()
            .accessibilityElement(children: .contain)
            .accessibilityLabel(title)
        } else if inList {
            SwiftUI.Section {
                content
            } header: {
                heading
            }
            .listRowBackground(Color.surface)
            .listRowSeparatorTint(Color.cardBorder)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                heading
                GroupBox {
                    // One stack, so the frame holds the content as a whole, not each of its views.
                    VStack(alignment: .leading, spacing: 0) { content }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .backgroundStyle(.surface)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder))
            }
            // The web's `aria-labelledby`: the section is named by its heading.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(title)
        }
    }

    private var heading: some View {
        // At accessibility sizes the action goes under the title, so the title keeps the width
        // and never breaks mid-word ("Practice" beside "30 days"); Dynamic Type, not a tap.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(title)
                // Home: the web's card title, 14 pt semibold (owner, 2026-10-23: closer to the web).
                .font(bento ? .inter(.semibold, size: 14, relativeTo: .subheadline) : TextStyle.title.font)
                .foregroundStyle(Color.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            action
        }
        .textCase(nil)
        // A large heading keeps 8 pt off the card's edge.
        .padding(.vertical, bento && typeSize.isAccessibilitySize ? 8 : 0)
        // A Home card's heading is its 44 pt action's height, so every card starts alike; in the
        // Home list a header without a control is 28 pt, and a list hit-tests a header only inside
        // its bounds.
        .frame(minHeight: bento ? 44 : inList ? (Action.self == EmptyView.self ? 28 : 44) : 32)
    }
}

extension EdgeInsets {
    /// A card's padding in the iPhone Home list: 14 above and below, 16 at the sides.
    static let homeCard = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
}

extension Panel where Action == EmptyView {
    init(title: String, rows: Bool = false, @ViewBuilder content: () -> Content) {
        self.init(title: title, rows: rows, action: { EmptyView() }, content: content)
    }
}

extension View {
    /// A Home card's face: Surface, a Card Border hairline, 24 pt continuous corners.
    func homeCardSurface() -> some View {
        // The web's cards: rounded-xl (12 px) on Card Border.
        background(Color.surface, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.cardBorder))
    }
}

/// A panel's rows (Weak spots, By topic, Recent): `List` rows with the system separators in the
/// iPhone Home list; in a card, between the web's Card Border hairlines.
struct PanelRows<Item, ID: Hashable, Row: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    let row: (Item) -> Row

    @Environment(\.panelsInList) private var inList

    init(_ items: [Item], id: KeyPath<Item, ID>, @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.id = id
        self.row = row
    }

    var body: some View {
        if inList {
            ForEach(items, id: id, content: row)
        } else {
            let first = items.first?[keyPath: id]
            VStack(spacing: 0) {
                ForEach(items, id: id) { item in
                    if item[keyPath: id] != first {
                        Divider().overlay(Color.cardBorder)
                    }
                    row(item)
                }
            }
        }
    }
}

/// A thin meter, the system's progress view in the web's bar: a 6 pt round track in ink at 10%
/// with a Meter green fill (`h-1.5 rounded-full bg-ink/10` and `bg-meter`, Dashboard.tsx:51-53).
/// The system's linear style draws its own grey track at its own height, so the bar carries the
/// web's. Decorative, as on the web: the figure beside it is what VoiceOver reads.
struct Bar: View {
    let value: Double
    /// The web's `h-1.5`; the placement runner's is `h-1`.
    var height: CGFloat = 6
    /// The fill: Meter, or Progress for the level ladder's rungs (`bg-progress`).
    var tint: Color = .meter

    var body: some View {
        ProgressView(value: Double(DashboardRules.fill(value)), total: 100)
            .progressViewStyle(MeterStyle(height: height, fill: tint))
            .motion(Motion.morph, value: value)
            .accessibilityHidden(true)
    }
}

/// The web's `<input type="date">`, which may be empty (no interview yet), on the Welcome's day
/// helpers (`Welcome.day`, `Welcome.dayText`). Set, it is the system's compact date picker with a
/// clear button beside it; empty, the web's field with "mm/dd/yyyy", a button that starts it on today.
struct InterviewDateField: View {
    @Binding var date: String

    var body: some View {
        if let value = Welcome.day(date) {
            HStack(spacing: 4) {
                DatePicker(
                    "Interview date",
                    selection: Binding(get: { value }, set: { date = Welcome.dayText($0) }),
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                // The quiet pill as an icon: 44 pt on iPhone and iPad.
                Button {
                    date = ""
                } label: {
                    Label("Clear interview date", icon: "lucide.x")
                }
                .labelStyle(.iconOnly)
                .pillButton(.quiet)
            }
        } else {
            Button {
                date = Welcome.dayText(Date(timeIntervalSince1970: Progress.now() / 1000))
            } label: {
                // The web's field: 14 pt Ink Strong on Surface in the Control Border box
                // (Dashboard.tsx:216-217).
                Text(verbatim: "mm/dd/yyyy")
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.inkStrong)
            }
            .outlineButton(.box, border: .controlBorder)
            // Named for what it does: the row's own label is already "Interview date", and two
            // elements with one name in a row leave VoiceOver, Voice Control and UI tests guessing
            // which is the button.
            .accessibilityLabel("Set interview date")
        }
    }
}

// MARK: - Rules

/// The panels' pure logic, pinned to the web by Apple/Tests/DashboardTests.swift.
enum DashboardRules {
    /// The meter's fill in whole percent: `Math.round(clamp(value, 0, 1) * 100)`.
    static func fill(_ value: Double) -> Int {
        let v = value.isNaN ? 0 : min(1, max(0, value))
        return Int((v * 100 + 0.5).rounded(.down))
    }
}
