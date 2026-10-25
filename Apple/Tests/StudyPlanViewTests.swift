import Foundation
import Testing
@testable import WSPPrep

/// src/components/report/StudyPlan.tsx has no web tests; its rendered output is pinned through
/// Apple/scripts/goldens/study-plan.json (written by study-plan.goldens.tsx in jsdom, in UTC, at
/// midday): for Investment Banking and Private Equity students with no interview date, a passed
/// one, no test, another role's test, a test part answered, a finished test, a plan being built,
/// and rules plans of 1 to 12 weeks (some items done, seen in a later week, by AI, and for another
/// date), the plan line's text and, at /progress?plan, the dialog's title, details, summary, week
/// rows, current items and Show more labels. Each case carries the student's progress as the web's
/// backup, read here with `Progress.readBackup`.
struct StudyPlanViewTests {
    struct Golden: Decodable {
        let timeZone: String
        let cases: [Case]
    }

    struct Case: Decodable {
        let label: String
        let role: String
        let interviewDate: String?
        let now: Double
        let building: Bool
        let backup: String
        let line: [String]?
        let dialog: Dialog?
    }

    struct Dialog: Decodable {
        let title: String
        let meta: String
        let summary: String
        let weeks: [Week]
        let items: [Item]
        let more: String?
        let allItems: [Item]?
        let allMore: String?
        let footer: [String]
    }

    struct Week: Decodable, Equatable {
        let label: String
        let focus: String
        let status: String
        let current: Bool
    }

    struct Item: Decodable, Equatable {
        let number: String?
        let title: String
        let done: Bool
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/study-plan.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func matchesTheWebsPlanLineAndDialog() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.cases.count == 30)
        // The hidden line and the dialog are both in the fixture. Every saved plan's current week
        // has more than six items (the smallest weekly goal is 10), so Show more always shows;
        // `moreLabel`'s nil is pinned below.
        #expect(golden.cases.contains { $0.line == nil })
        #expect(golden.cases.contains { $0.dialog != nil })

        for c in golden.cases {
            let progress = try Progress.readBackup(c.backup, in: catalog).progress
            let line = StudyPlanRules.line(
                progress, role: c.role, interviewDate: c.interviewDate, building: c.building, now: c.now, in: catalog
            )
            let parts = line.map { l -> [String] in
                if case .week = l { return [StudyPlanRules.label(l), StudyPlanRules.VIEW_PLAN] }
                return [StudyPlanRules.label(l)]
            }
            #expect(parts == c.line, "\(c.label)")

            let plan = StudyPlanRules.appliedPlan(progress, role: c.role, interviewDate: c.interviewDate, now: c.now)
            // The dialog shows whenever the line has a plan (building or not).
            #expect((plan != nil) == (c.dialog != nil), "\(c.label)")
            guard let plan, let d = c.dialog else { continue }
            #expect(StudyPlanRules.title(plan) == d.title, "\(c.label)")
            // The web's one meta line, split between the bar's subtitle and the line under the summary.
            #expect(d.meta.hasPrefix(StudyPlanRules.pace(plan) + " · made "), "\(c.label)")
            #expect("\(StudyPlanRules.pace(plan)) · made \(StudyPlanRules.made(plan))" == d.meta, "\(c.label)")
            #expect(plan.summary == d.summary, "\(c.label)")

            let weeks = StudyPlanRules.weeks(plan, progress, now: c.now, in: catalog)
            let rows = weeks.rows.map { Week(label: $0.label, focus: $0.focus, status: $0.status, current: $0.current) }
            #expect(rows == d.weeks, "\(c.label)")

            let current = weeks.rows[weeks.now].items
            let items = current.map { item in
                let text = StudyPlanRules.itemText(item, in: catalog)
                return Item(number: text.number, title: text.title, done: item.done)
            }
            #expect(Array(items.prefix(StudyPlanRules.VISIBLE)) == d.items, "\(c.label)")
            #expect(StudyPlanRules.moreLabel(count: current.count, all: false) == d.more, "\(c.label)")
            if let all = d.allItems {
                #expect(items == all, "\(c.label)")
                #expect(StudyPlanRules.moreLabel(count: current.count, all: true) == d.allMore, "\(c.label)")
            } else {
                #expect(current.count <= StudyPlanRules.VISIBLE, "\(c.label)")
            }
            #expect(d.footer == ["Retake the test", "Update plan", "Done"])
        }
    }

    // MARK: Rules the goldens can't reach

    @Test func futureWeeksLeaveOutAZeroCount() {
        let week = { (s: Int, q: Int) in
            PlanSchema.PlanWeek(focus: "", sessions: (0..<s).map { "s\($0)" }, questions: (0..<q).map { "Q-\($0)" })
        }
        #expect(StudyPlanRules.status(week(0, 18), items: [], index: 2, current: 0) == "18 questions")
        #expect(StudyPlanRules.status(week(1, 1), items: [], index: 2, current: 0) == "1 session · 1 question")
        #expect(StudyPlanRules.status(week(2, 0), items: [], index: 2, current: 0) == "2 sessions")
        #expect(StudyPlanRules.status(week(0, 0), items: [], index: 2, current: 0) == "")
        var mocks = week(1, 18)
        mocks.mocks = ["technical"]
        #expect(StudyPlanRules.status(mocks, items: [], index: 2, current: 0) == "1 session · 18 questions · 1 mock")
        mocks.mocks = ["technical", "final"]
        #expect(StudyPlanRules.status(mocks, items: [], index: 2, current: 0) == "1 session · 18 questions · 2 mocks")
        #expect(StudyPlanRules.status(week(0, 0), items: [], index: 0, current: 0) == "0 of 0 done")
    }

    @Test func itemsOpenTheirDrillOrSession() {
        let question = Plan.PlanItem(kind: .question, id: "acc-12", done: false)
        var list = QuestionView()
        list.yours = false
        #expect(StudyPlanRules.destination(question) == .question(number: "ACC-12", list: list, drill: true))
        let session = Plan.PlanItem(kind: .session, id: "acc-fs-1", done: true)
        #expect(StudyPlanRules.destination(session) == .studySession(lesson: "acc-fs-1"))
    }

    @Test func weeklyGoalReadsAsTheWebWritesIt() {
        #expect(StudyPlanRules.jsNumber(20) == "20")
        #expect(StudyPlanRules.jsNumber(12.5) == "12.5")
        #expect(StudyPlanRules.moreLabel(count: 6, all: false) == nil)
        #expect(StudyPlanRules.moreLabel(count: 7, all: false) == "Show 1 more")
    }
}
