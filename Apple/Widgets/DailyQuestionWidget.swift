import SwiftUI
import WidgetKit

// Question of the day, a native-only system feature (approved by clemente, 2026-10-16): a Home
// Screen widget (small and medium) showing one bank question a day; a tap opens
// that question in the app through its link (wallstreetprep://questions/ACC-12, DeepLinks.swift).
// iPhone and iPad only for now. The widget is its own process and can't read the app's store, so it
// shows no progress: its question list is built into the extension at build time
// (scripts/sync-widget-content.sh, the locked bank's numbers and wordings), and the day's pick is
// the same on every device: days since a fixed date, in the local calendar, through the bank in
// order. No App Group and no signing team needed.

/// The bank's questions as the build put them in the extension: [number, wording] pairs.
private enum DailyBank {
    static let questions: [[String]] = {
        guard let url = Bundle.main.url(forResource: "daily-questions", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([[String]].self, from: data)
        else { return [] }
        return rows.filter { $0.count == 2 }
    }()

    /// The question shown on `date`'s day, or nil when the build carried no questions.
    static func question(on date: Date, calendar: Calendar = .current) -> (number: String, text: String)? {
        guard !questions.isEmpty else { return nil }
        let start = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
        let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0
        let count = questions.count
        let row = questions[((days % count) + count) % count]
        return (row[0], row[1])
    }
}

struct DailyQuestionEntry: TimelineEntry {
    let date: Date
    let number: String?
    let text: String?

    init(date: Date) {
        self.date = date
        let question = DailyBank.question(on: date)
        number = question?.number
        text = question?.text
    }
}

struct DailyQuestionProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyQuestionEntry { DailyQuestionEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (DailyQuestionEntry) -> Void) {
        completion(DailyQuestionEntry(date: .now))
    }

    /// Today's question, until the next local midnight.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyQuestionEntry>) -> Void) {
        let now = Date.now
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        completion(Timeline(entries: [DailyQuestionEntry(date: now)], policy: .after(midnight)))
    }
}

struct DailyQuestionView: View {
    let entry: DailyQuestionEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(.background, for: .widget)
            .widgetURL(entry.number.flatMap { URL(string: "wallstreetprep://questions/\($0)") })
    }

    @ViewBuilder private var content: some View {
        if let text = entry.text, let number = entry.number {
            // The whole wording shows at the first of these sizes it fits in; the last two drop the
            // title line to make room. Never scaled to fit and never cut with "…": a question too
            // long for all of them says to open it instead (about 1 in 50 on the small widget).
            ViewThatFits(in: .vertical) {
                question(text, number, family == .systemSmall ? .subheadline : .headline, title: true)
                question(text, number, .footnote, title: true)
                question(text, number, .caption, title: true)
                question(text, number, .caption, title: false)
                question(text, number, .caption2, title: false)
                VStack(alignment: .leading, spacing: 6) {
                    title
                    Text("Tap to read today's question.")
                        .font(.footnote)
                    Spacer(minLength: 0)
                    Text(number)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                title
                Text("Open the app to practice.")
                    .font(.subheadline)
                Spacer(minLength: 0)
            }
        }
    }

    private var title: some View {
        Text("Question of the day")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tint)
    }

    private func question(_ text: String, _ number: String, _ font: Font, title showsTitle: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsTitle { title }
            Text(text)
                .font(font)
            Spacer(minLength: 0)
            Text(number)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
        }
    }
}

@main
struct DailyQuestionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyQuestion", provider: DailyQuestionProvider()) { entry in
            DailyQuestionView(entry: entry)
        }
        .configurationDisplayName("Question of the day")
        .description("One interview question a day from the bank. Tap it to practice.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
