import Foundation
import Testing
@testable import WSPPrep

/// DrillOrder (src/data/drillOrder.ts), Run (src/lib/run.ts) and the drill addresses and
/// `placeLabel` of src/lib/routes.ts against the web code's outputs (drill-order.json, written by
/// Apple/scripts/goldens/drill-order.goldens.ts) for every role and topic over four drill histories.
struct DrillOrderTests {
    struct UpNextRow: Decodable {
        let kind: String
        let name: String
        let url: String
    }

    struct Case: Decodable {
        let role: String
        let pattern: String
        let topic: String
        let upNext: [UpNextRow?]
        let sets: [String: [String]]
        let tierStart: [String: String?]
        let setStart: [String: String?]
        let redo: [String]
        let redoStart: String?
        let weight: Int
    }

    struct Session: Decodable, Equatable {
        let lesson: String
        let row: Int
        let questions: [String]?
    }

    struct TopicCase: Decodable {
        let role: String
        let topic: String
        let ordered: [Session]
        let rare: [Session]
        let drill: [String: [String]]
        let extra: [String: [String]]
    }

    struct SetCase: Decodable {
        let role: String
        let pattern: String
        let set: String
        let questions: [String]
    }

    struct HistoryRow: Decodable, Equatable {
        let id: String
        let title: String
        let at: Double
        let to: String
    }

    struct History: Decodable {
        let role: String
        let pattern: String
        let history: [HistoryRow]
    }

    struct URLCase: Decodable {
        let set: String
        let number: String
        let from: String?
        let url: String
        let name: String?
    }

    struct Parse: Decodable {
        let raw: String
        let set: String?
        let valid: Bool
    }

    struct RunCase: Decodable {
        struct Started: Decodable {
            let numbers: [String]
            let before: [String: String]
            let at: Double
        }
        struct Summary: Decodable, Equatable {
            let total: Int
            let drilled: Int
            let up: Int
            let nailed: Int
        }
        let key: String
        let numbers: [String]
        let started: Started
        let summary: Summary
        let beforeSummary: Summary
        let keptNumbers: [String]
        let freshNumbers: [String]
    }

    struct KeyCase: Decodable {
        let set: String
        let from: String?
        let key: String
        let url: String
    }

    struct Golden: Decodable {
        let DRILLS_URL: String
        let patterns: [String: Readiness.Drills]
        let starred: [String: Bool]
        let cases: [Case]
        let topics: [TopicCase]
        let setCases: [SetCase]
        let history: [History]
        let urls: [URLCase]
        let parse: [Parse]
        let labels: [[String?]]
        let run: RunCase
        let keys: [KeyCase]
    }

    private static func golden() throws -> Golden { try MetaOrderGoldens.load(Golden.self, "drill-order") }

    private static let FROMS: [String?] = [nil, "/home", "/home/path", "/questions?list=sets"]

    @Test func setsStartsRedosAndUpNextMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.DRILLS_URL == DrillOrder.DRILLS_URL)
        #expect(golden.cases.count == 6 * 4 * 10)
        var kinds = Set<String>()
        for c in golden.cases {
            let drills = try #require(golden.patterns[c.pattern])
            let label = "\(c.role) \(c.pattern) \(c.topic)"
            for (i, from) in Self.FROMS.enumerated() {
                let got = DrillOrder.upNext(c.role, c.topic, drills, from: from ?? DrillOrder.DRILLS_URL, in: catalog)
                let want = c.upNext[i]
                #expect(got?.kind.rawValue == want?.kind, "\(label) upNext \(i)")
                #expect(got?.name == want?.name, "\(label) upNext \(i)")
                #expect(got?.url == want?.url, "\(label) upNext \(i)")
                if let want { kinds.insert(want.kind) }
            }
            var sets: [String: [String]] = [:]
            for tier in DrillOrder.SET_TIERS {
                let xs = DrillOrder.setQuestions(c.role, c.topic, tier, in: catalog)
                sets[tier.rawValue] = xs.map(\.number)
                #expect(DrillOrder.tierStart(xs, drills)?.number == c.tierStart[tier.rawValue]!, "\(label) \(tier)")
                #expect(DrillOrder.setStartUrl(c.role, c.topic, tier, drills, from: "/home", in: catalog) == c.setStart[tier.rawValue]!, "\(label) \(tier)")
            }
            #expect(sets == c.sets, "\(label)")
            #expect(DrillOrder.redoQuestions(c.role, c.topic, drills, in: catalog).map(\.number) == c.redo, "\(label)")
            #expect(DrillOrder.redoStartUrl(c.role, c.topic, drills, from: "/home/path", in: catalog) == c.redoStart, "\(label)")
            #expect(DrillOrder.topicWeight(c.role, catalog.topicQuestions[c.topic] ?? [], in: catalog) == c.weight, "\(label)")
        }
        #expect(kinds == ["start", "continue", "redo"])
    }

    @Test func topicsLessonsAndExtraPracticeMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for t in golden.topics {
            let label = "\(t.role) \(t.topic)"
            let ordered = DrillOrder.orderedTopics(t.role, t.topic, in: catalog)
            #expect(ordered.map { Session(lesson: $0.lesson.id, row: $0.row, questions: $0.questions.map(\.number)) } == t.ordered, "\(label)")
            #expect(DrillOrder.rareTopics(t.role, t.topic, in: catalog).map { Session(lesson: $0.lesson.id, row: $0.row, questions: nil) } == t.rare, "\(label)")
            for (lesson, numbers) in t.drill {
                #expect(DrillOrder.drillQuestions(t.role, t.topic, lesson, in: catalog).map(\.number) == numbers, "\(label) \(lesson)")
            }
            for (lesson, numbers) in t.extra {
                #expect(DrillOrder.extraQuestions(t.role, t.topic, lesson, in: catalog).map(\.number) == numbers, "\(label) \(lesson)")
            }
        }
        #expect(golden.topics.contains { !$0.rare.isEmpty })
    }

    @Test func everyKindOfSetListsItsQuestionsInOrder() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for c in golden.setCases {
            let set = try #require(DrillSet.parse(c.set), "\(c.set)")
            let drills = try #require(golden.patterns[c.pattern])
            let xs = DrillOrder.drillSetQuestions(c.role, set, drills, starred: golden.starred, in: catalog)
            #expect(xs.map(\.number) == c.questions, "\(c.role) \(c.pattern) \(c.set)")
        }
        let kinds = Set(golden.setCases.map { $0.set.components(separatedBy: ":")[0] })
        #expect(kinds == ["core", "depth", "redo", "lesson", "extra", "starred", "story", "stories"])
    }

    @Test func historyMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for h in golden.history {
            let drills = try #require(golden.patterns[h.pattern])
            let got = DrillOrder.drillHistory(h.role, drills, in: catalog).map {
                HistoryRow(id: $0.id, title: $0.title, at: $0.at, to: $0.to)
            }
            #expect(got == h.history, "\(h.role) \(h.pattern)")
        }
        #expect(golden.history.contains { !$0.history.isEmpty })
    }

    @Test func addressesNamesAndSetParsingMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for u in golden.urls {
            let set = try #require(DrillSet.parse(u.set), "\(u.set)")
            #expect(set.param == u.set)
            #expect(DrillOrder.drillSetUrl(set, u.number, from: u.from ?? DrillOrder.DRILLS_URL) == u.url)
            #expect(DrillLink(set: set, number: u.number, from: u.from ?? DrillOrder.DRILLS_URL).url == u.url)
            switch set {
            case .core(let topic): #expect(DrillOrder.setName(topic, .always, in: catalog) == u.name)
            case .depth(let topic): #expect(DrillOrder.setName(topic, .usually, in: catalog) == u.name)
            default: #expect(u.name == nil)
            }
        }
        for p in golden.parse {
            #expect(DrillSet.parse(p.raw)?.param == p.set, "\(p.raw)")
            #expect((DrillSet.parse(p.raw) != nil) == p.valid, "\(p.raw)")
        }
        #expect(golden.parse.contains { !$0.valid } && golden.parse.contains { $0.valid })
    }

    @Test func placeLabelsMatchTheWeb() throws {
        for row in try Self.golden().labels {
            #expect(DrillOrder.placeLabel(row[0]) == row[1], "\(row[0] ?? "nil")")
        }
    }

    @Test func aRunIsKeptFrozenAndSummarisedAsOnTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for k in golden.keys {
            let set = try #require(DrillSet.parse(k.set))
            #expect(Run.key(set, from: k.from) == k.key)
            #expect(k.key == "run:\(k.url)")
        }
        let g = golden.run
        let xs = try g.numbers.map { try #require(catalog.question(number: $0)) }
        let set = DrillSet.core(topic: "Accounting")
        #expect(Run.key(set, from: nil) == g.key)

        // The records the generator drilled: bands now, and after the run began.
        func record(_ hits: Int, _ at: Double) -> Progress.DrillRecord {
            Progress.DrillRecord(
                verdict: .almost, at: at,
                attempts: [Progress.Attempt(at: at, verdict: .almost, points: (0..<10).map { $0 < hits ? .hit : .missed })]
            )
        }
        let before: Readiness.Drills = [
            xs[1].id: record(4, 4_000_000), xs[2].id: record(10, 4_000_000), xs[3].id: record(8, 4_000_000),
        ]
        var after = before
        after[xs[0].id] = record(8, 5_000_100)
        after[xs[1].id] = record(8, 5_000_200)
        after[xs[2].id] = record(2, 5_000_300)
        after[xs[4].id] = record(10, 4_999_999)

        Run.clear(g.key)
        defer { Run.clear(g.key) }
        #expect(Run.get(g.key) == nil)
        let run = Run.start(g.key, xs, before, at: g.started.at)
        #expect(run.numbers == g.started.numbers)
        #expect(run.before.mapValues(\.rawValue) == g.started.before)
        #expect(Run.get(g.key) == run)
        #expect(Run.summary(run, after, in: catalog) == Self.shape(g.summary))
        #expect(Run.summary(run, before, in: catalog) == Self.shape(g.beforeSummary))

        // A drill carries on with its frozen order unless it is started afresh.
        #expect(Run.runFor(g.key, Array(xs.dropFirst()), [:], number: xs[2].number, fresh: false).numbers == g.keptNumbers)
        #expect(Run.runFor(g.key, Array(xs.dropFirst()), [:], number: xs[2].number, fresh: true).numbers == g.freshNumbers)
        Run.clear(g.key)
        #expect(Run.get(g.key) == nil)
    }

    private static func shape(_ s: RunCase.Summary) -> Run.Summary {
        Run.Summary(total: s.total, drilled: s.drilled, up: s.up, nailed: s.nailed)
    }
}
