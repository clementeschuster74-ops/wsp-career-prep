import SwiftUI

/// The topic choice (src/components/home/ChapterTabs.tsx): a "Topic" select of every topic, the
/// current one checked, as the web's phones show it. Options read "Accounting (120)".
///
/// iPhone (the web at 375 px, its `max-width: 900px` `.mobile-topic-picker`): nothing moved. The
/// web's "Topic" label, 13 px Muted, beside the system's select (a menu picker named "Topic",
/// 44 pt tall), whose list is the system menu. At accessibility sizes the label goes above the
/// select so the topic's name keeps the width.
/// iPad and Mac: the same select, in place of the web's wrapping chip row (12 px, 34 px chips): the
/// system Picker replaces the hand-built chips, their roving arrow keys and focus ring (break-it
/// round 1; clemente's 05:18Z rule), and eleven topics with counts don't fit a segmented control.
///
/// Native touches: the select is the system's (iOS 26's menu button with the current topic and
/// up-down chevrons, in the app's tint; the Mac's pop-up button), with its own keyboard and focus.
///
/// `order` puts the topics in another order (e.g. by role; every topic in catalog order when nil).
/// `all` adds a first choice for every topic, selected when `value` is nil. `count` puts a number
/// beside each topic's name.
struct ChapterTabs: View {
    /// The extra first choice (the web's `all`): "All", every topic.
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
    @Environment(\.dynamicTypeSize) private var typeSize

    private var topics: [String] { order ?? content.chapters.map(\.name) }

    var body: some View {
        if !topics.isEmpty || all != nil { picker }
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

    /// All first, as the web's tabs and select have it.
    private var choices: [Choice] { (all != nil ? [Choice.all] : []) + topics.map(Choice.topic) }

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

    // MARK: The "Topic" select

    /// The web's select: options read "Accounting (120)" and "All topics (310)". With nothing
    /// selected it shows the first option, as a browser does.
    private var picker: some View {
        let shown = selected ?? choices.first ?? .all
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            // `.mobile-topic-picker`: 13 px Muted, regular weight. The select is named "Topic", so
            // VoiceOver skips the words.
            Text("Topic")
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
            Picker("Topic", selection: Binding(get: { shown }, set: { choice in
                if choice != selected { pick(choice) }
            })) {
                ForEach(choices, id: \.self) { choice in
                    Text(verbatim: ChapterTabRules.optionLabel(label(choice), count: number(choice)))
                        .tag(choice)
                }
            }
            .systemSelect("Topic", value: ChapterTabRules.optionLabel(label(shown), count: number(shown)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// ChapterTabs' copy, kept apart so ChapterTabsTests can pin it.
enum ChapterTabRules {
    /// An option of the select: the name, then the count in parentheses when there is one
    /// ("Accounting (120)", "All topics (310)").
    static func optionLabel(_ name: String, count: Int?) -> String {
        count.map { "\(name) (\($0))" } ?? name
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
