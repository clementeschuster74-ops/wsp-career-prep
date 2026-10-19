import Foundation
import Testing
@testable import WSPPrep

/// The study rail (src/components/session/SessionRail.tsx) against what the web component renders
/// (Apple/scripts/goldens/session-rail.json, written by session-rail.goldens.ts in jsdom): real
/// sessions' syllabi under no, one, mixed, all-understood and all-shaky standings, the tutor on
/// nothing, the first concept, the last or "done", with no, one or three conversations. Checks the
/// summary line, each concept's mark, highlight and lines, the started line, the conversation rows
/// and the "Concept X of Y" button. The generator's times sit at noon UTC; dates read in UTC here.
struct SessionRailTests {
    struct Golden: Decodable {
        struct Convo: Decodable {
            let id: String
            let startedAt: Double
            let updatedAt: Double
            let messages: Int
        }
        struct Item: Decodable, Equatable {
            let mark: String
            let now: Bool
            let lines: [String]
        }
        struct Row: Decodable, Equatable {
            let date: String
            let detail: String
            let open: Bool
        }
        struct Case: Decodable {
            let lessonId: String
            let status: [String: Syllabus.SessionStatus]
            let current: String?
            let conversations: [Convo]
            let open: String
            let offerNew: Bool
            let summary: String
            let items: [Item]
            let started: String?
            let rows: [Row]
            let hasNew: Bool
            let concept: String
        }
        let cases: [Case]
    }

    @Test func railMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "session-rail")
        #expect(golden.cases.count == 240)
        let utc = try #require(TimeZone(identifier: "UTC"))
        for g in golden.cases {
            let syllabus = Syllabus.syllabusFor(g.lessonId, in: catalog)
            let label = "\(g.lessonId) \(g.status) \(g.current ?? "nil") \(g.conversations.count)"
            let conversations = g.conversations.map { c in
                WSPPrep.Progress.Conversation(
                    id: c.id, lessonId: g.lessonId, startedAt: c.startedAt, updatedAt: c.updatedAt,
                    origin: .session,
                    messages: (0..<c.messages).map { k in .init(from: k % 2 == 1 ? .student : .coach, text: "x") },
                    current: nil, covered: []
                )
            }

            #expect(SessionRail.summary(syllabus, g.status) == g.summary, "\(label)")

            // The rows RailContent draws: the title, the goal on the current one, the note on a shaky one.
            let nowID = SessionRail.nowID(syllabus, g.status, current: g.current)
            let items = syllabus.map { item in
                let mark = SessionRail.mark(for: item, nowID: nowID, status: g.status)
                let now = item.id == nowID
                return Golden.Item(
                    mark: mark.label,
                    now: now,
                    lines: [item.title] + (now ? [item.goal] : []) + (mark == .shaky ? [SessionRail.shakyNote] : [])
                )
            }
            #expect(items == g.items, "\(label)")

            #expect(SessionRail.startedLine(conversations, timeZone: utc) == g.started, "\(label)")
            let rows = conversations.count > 1
                ? conversations.map { c in
                    Golden.Row(
                        date: SessionRail.date(c.updatedAt, timeZone: utc),
                        detail: SessionRail.conversationDetail(c, open: g.open),
                        open: c.id == g.open
                    )
                }
                : []
            #expect(rows == g.rows, "\(label)")
            #expect(g.hasNew == g.offerNew, "\(label)")
            #expect(SessionRail.conceptLabel(syllabus, g.status, current: g.current) == g.concept, "\(label)")
        }
    }

    @Test func theMeterFillsWithWhatIsUnderstood() {
        let items = (0..<4).map { Syllabus.SyllabusItem(id: "c\($0)", title: "", goal: "") }
        #expect(SessionRail.fraction(items, [:]) == 0)
        #expect(SessionRail.fraction(items, ["c0": .understood, "c1": .shaky]) == 0.25)
        #expect(SessionRail.fraction([], [:]) == 0)
    }
}
