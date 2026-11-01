import Foundation
import Testing
@testable import WSPPrep

/// src/components/Welcome.test.tsx, plus Welcome.tsx's rendered output pinned through
/// Apple/scripts/goldens/welcome.json (written by welcome.goldens.tsx in jsdom, in UTC): which
/// addresses get the welcome, who counts as new (and whether a return asks for the role first),
/// the greeting for a range of names, and the finish for every role and a few interview dates,
/// with the learner and goals setup saves. The DOM-only checks (focus, Escape and Enter on the
/// document) are listed in the port's report.
@MainActor
struct WelcomeViewTests {
    // MARK: Goldens

    private struct Golden: Decodable {
        struct Due: Decodable {
            let path: String
            let due: Bool
        }

        struct New: Decodable {
            let name: String
            let declined: Bool
            let saved: [String]
            let isNew: Bool
            let asksRole: Bool
        }

        struct Greeting: Decodable {
            let name: String
            let text: String
            let long: Bool
            let kept: String?
        }

        struct Done: Decodable {
            struct Learner: Decodable {
                let name: String
                let declined: Bool
            }

            struct Goals: Decodable {
                let interviewDate: String?
                let bank: String
                let weeklyGoal: Int
            }

            let role: String
            let date: String?
            let heading: String
            let line: String
            let learner: Learner
            let goals: Goals
        }

        let due: [Due]
        let isNew: [New]
        let greetings: [Greeting]
        let done: [Done]
    }

    private func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/welcome.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    /// A day in 2026, so none of the golden dates is "this year".
    private let now = Date(timeIntervalSince1970: 1_792_065_600)

    /// Where each address lands, against the shell's rule (AppShell's `ShellRules.welcomeDue`). The
    /// web shows the welcome only on `/` and `/progress` with no query: natively that is a window
    /// that opens on Progress with nothing pushed on Progress, no plan and no link. Every other
    /// address arrives as a link (always skipped), and a place restored off Progress's root skips
    /// it too.
    @Test func dueOnlyOnAPlainLandingOnProgress() throws {
        let cases = try golden().due
        #expect(cases.contains { $0.due } && cases.contains { !$0.due })
        for c in cases {
            let location = DeepLinks.Location(c.path)
            let target = Routes.target(of: location, in: .empty)
            let paths: [Page: [Route]] = target.path.isEmpty ? [:] : [target.page: target.path]
            if c.due {
                #expect(location.params.isEmpty && target.page == .progress && target.path.isEmpty, "\(c.path)")
                #expect(ShellRules.welcomeDue(seen: false, linked: false, page: .progress, paths: [:]))
            } else {
                #expect(!ShellRules.welcomeDue(seen: false, linked: true, page: target.page, paths: paths), "\(c.path)")
                if target.page != .progress || !target.path.isEmpty || target.plan {
                    #expect(!ShellRules.welcomeDue(
                        seen: false, linked: false, page: target.page, paths: paths, plan: target.plan), "\(c.path)")
                }
            }
        }
        #expect(!ShellRules.welcomeDue(seen: true, linked: false, page: .progress, paths: [:]))
    }

    @Test func newMeansNothingSaved() throws {
        let cases = try golden().isNew
        #expect(cases.contains { $0.isNew } && cases.contains { !$0.isNew })
        for c in cases {
            let saved = Set(c.saved)
            #expect(Welcome.isNew(name: c.name, declined: c.declined, saved: saved) == c.isNew,
                    "\(c.name) \(c.declined) \(c.saved)")
            // A return asks for the role first when none was ever chosen.
            #expect(c.asksRole == (!c.isNew && !saved.contains(RoleStore.KEY)), "\(c.name) \(c.saved)")
        }
    }

    @Test func greetingMatchesTheWeb() throws {
        let cases = try golden().greetings
        #expect(cases.contains { $0.long } && cases.contains { !$0.long })
        for c in cases {
            let greeting = Welcome.greeting(lead: "Welcome back", name: c.name)
            #expect(greeting.text == c.text, "\(c.name)")
            #expect(greeting.long == c.long, "\(c.name)")
            #expect(greeting.kept == c.kept, "\(c.name)")
        }
    }

    @Test func finishMatchesTheWeb() throws {
        let cases = try golden().done
        #expect(cases.contains { $0.date == nil } && cases.contains { $0.date != nil })
        let typed = LearnerStore.cleanName(Welcome.limitName("  Mary   Ann "))
        for c in cases {
            #expect(Welcome.greeting(lead: "You’re set", name: typed).text == c.heading)
            #expect(Welcome.doneLine(role: c.role, interviewDate: c.date, now: now) == c.line, "\(c.role) \(c.date ?? "none")")

            // The date step's saves, as the web leaves them.
            let progress = ProgressStore(fileURL: nil)
            let goals = GoalsStore(defaults: nil)
            let learner = LearnerStore(defaults: nil)
            let planner = Plan.Builder(progress: progress, goals: goals, client: .shared)
            Welcome.finishDate(c.date, name: typed, role: c.role, goals: goals, learner: learner,
                               planner: planner, in: .empty)
            #expect(learner.learner == LearnerStore.Learner(name: c.learner.name, declined: c.learner.declined))
            #expect(goals.goals.interviewDate == c.goals.interviewDate)
            #expect(goals.goals.bank == c.goals.bank)
            #expect(goals.goals.weeklyGoal == c.goals.weeklyGoal)
            // No finished placement test: nothing to rebuild.
            #expect(!planner.building)
        }
    }

    // MARK: Welcome.test.tsx

    /// "first open: landing, name, role, interview date, then Progress"
    @Test func firstOpen() {
        #expect(Welcome.isNew(name: "", declined: false, saved: []))
        // Blank is no name: Continue stays disabled.
        #expect(LearnerStore.cleanName("   ").isEmpty)
        // 24 characters at most, counting an emoji as one (here, pasted).
        let pasted = String(repeating: "a", count: 23) + "👋🏽b"
        #expect(Welcome.limitName(pasted) == String(repeating: "a", count: 23) + "👋🏽")
        #expect(LearnerStore.cleanName("Mary   Ann ") == "Mary Ann")
        #expect(Welcome.greeting(lead: "You’re set", name: "Mary Ann").text == "You’re set, Mary Ann.")
        #expect(Welcome.doneLine(role: "Private Equity", interviewDate: "2099-11-20", now: now)
            == "Preparing for Private Equity. Interview on Fri, Nov 20, 2099.")
        #expect(Welcome.Step.allCases.count == Welcome.ASKED + 1)
    }

    /// "Back returns a step with the answer kept; Skip and Not sure yet are remembered"
    @Test func skipAndNotSureYet() {
        let goals = GoalsStore(defaults: nil)
        let learner = LearnerStore(defaults: nil)
        let planner = Plan.Builder(progress: ProgressStore(fileURL: nil), goals: goals, client: .shared)
        Welcome.finishDate(nil, name: "", role: "Investment Banking", goals: goals, learner: learner,
                           planner: planner, in: .empty)
        #expect(Welcome.greeting(lead: "You’re set", name: "").text == "You’re set.")
        #expect(learner.learner == LearnerStore.Learner(name: "", declined: true))
        #expect(goals.goals.interviewDate == nil)
        // The next landing is a welcome back.
        #expect(!Welcome.isNew(name: "", declined: true, saved: [GoalsStore.KEY]))
        #expect(Welcome.greeting(lead: "Welcome back", name: "").text == "Welcome back.")
    }

    /// "setup left before anything is saved starts over; after the role, it is a return"
    @Test func leftMidway() {
        #expect(Welcome.isNew(name: "", declined: false, saved: []))
        #expect(!Welcome.isNew(name: "", declined: false, saved: [RoleStore.KEY]))
        #expect(Welcome.nameButton("") == "Add your name")
    }

    /// "someone who used the app before gets a welcome back, not setup"
    @Test func usedBefore() {
        #expect(!Welcome.isNew(name: "", declined: false, saved: [Progress.KEY, RoleStore.KEY]))
        #expect(Welcome.greeting(lead: "Welcome back", name: "").text == "Welcome back.")
    }

    /// "a return welcomes back by name; Escape enters, once per tab" (the name part; the gate is
    /// the shell's)
    @Test func returnByName() {
        #expect(Welcome.greeting(lead: "Welcome back", name: "Clemente").text == "Welcome back, Clemente.")
        #expect(Welcome.nameButton("Clemente") == "Change name")
    }

    /// "a long name steps down and keeps its full stop"
    @Test func longName() {
        let greeting = Welcome.greeting(lead: "Welcome back", name: "Bartholomewwwwwwwwwwwwww")
        #expect(greeting.text == "Welcome back, Bartholomewwwwwwwwwwwwww.")
        #expect(greeting.long)
        #expect(greeting.kept == "w.")
    }

    // MARK: Native

    @Test func dateFieldReadsAndWritesTheWebsValue() throws {
        let day = try #require(Welcome.day("2099-11-20"))
        #expect(Welcome.dayText(day) == "2099-11-20")
        #expect(Welcome.day("2099-13-01") == nil)
        #expect(Welcome.day("") == nil)
        // The iOS calendar's tap: the day added, nothing when the chosen day is tapped again.
        let calendar = Calendar(identifier: .gregorian)
        func days(_ texts: String...) -> Set<DateComponents> {
            Set(texts.compactMap { Welcome.day($0) }.map { calendar.dateComponents([.calendar, .era, .year, .month, .day], from: $0) })
        }
        #expect(Welcome.pick(days(), previous: "", calendar: calendar) == "")
        #expect(Welcome.pick(days("2099-11-20"), previous: "", calendar: calendar) == "2099-11-20")
        #expect(Welcome.pick(days("2099-11-20", "2099-11-24"), previous: "2099-11-20", calendar: calendar) == "2099-11-24")
        #expect(Welcome.pick(days("2099-11-20", "2099-11-24"), previous: "", calendar: calendar) == "2099-11-24")
        #expect(Welcome.pick(days(), previous: "2099-11-20", calendar: calendar) == "")
        // This year's date drops the year.
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: now)
        #expect(Welcome.doneLine(role: "Restructuring", interviewDate: "\(thisYear)-12-01", now: now)
            == "Preparing for Restructuring. Interview on Tue, Dec 1.")
        #expect(Welcome.doneLine(role: "Restructuring", interviewDate: nil, now: now) == "Preparing for Restructuring.")
    }

    // MARK: The onboarding (2026-10-31)

    /// The intro's three pages: each picture asks its Path question, and the bank's size is said
    /// only once the bank has loaded.
    @Test func introPages() {
        let pages = Welcome.pages(questions: 2104)
        #expect(pages.count == 3)
        #expect(pages.allSatisfy { PathArt.asks($0.art) != nil })
        #expect(pages[0].line.hasPrefix("2,104 questions with ideal answers"))
        #expect(Welcome.pages(questions: 0)[0].line.hasPrefix("Questions with ideal answers"))
    }

    /// Four questions, then the plan: the bar fills a fifth a step; the goals offered are the
    /// stepper's, the default among them.
    @Test func questionsAndGoals() {
        #expect(Welcome.Step.allCases.count == Welcome.ASKED + 1)
        #expect(Welcome.progress(.name) == 0.2)
        #expect(Welcome.progress(.done) == 1)
        #expect(Welcome.GOALS.allSatisfy { GoalsStore.WEEKLY_GOALS.contains($0.count) })
        #expect(Welcome.GOALS.contains { $0.count == GoalsStore.DEFAULT.weeklyGoal })
    }

    /// The goal step saves the weekly goal and nothing else.
    @Test @MainActor func goalSaves() {
        let goals = GoalsStore(defaults: nil)
        let planner = Plan.Builder(progress: ProgressStore(fileURL: nil), goals: goals, client: .shared)
        Welcome.saveGoal(30, role: "Investment Banking", goals: goals, planner: planner, in: .empty)
        #expect(goals.goals.weeklyGoal == 30)
        #expect(goals.goals.interviewDate == nil)
    }

    /// The plan's interview: the day and how soon, just the day once passed.
    @Test func interviewCountdown() {
        let today = Welcome.dayText(now)
        let tomorrow = Welcome.dayText(now.addingTimeInterval(86_400))
        let later = Welcome.dayText(now.addingTimeInterval(20 * 86_400))
        let past = Welcome.dayText(now.addingTimeInterval(-3 * 86_400))
        #expect(Welcome.interviewWhen(today, now: now)?.hasSuffix(" · today") == true)
        #expect(Welcome.interviewWhen(tomorrow, now: now)?.hasSuffix(" · tomorrow") == true)
        #expect(Welcome.interviewWhen(later, now: now)?.hasSuffix(" · in 20 days") == true)
        #expect(Welcome.interviewWhen(past, now: now) == Welcome.interviewText(past, now: now))
        #expect(Welcome.interviewWhen(nil, now: now) == nil)
    }

    /// Each role's card counts its always-asked questions from the bank's ratings.
    @Test func alwaysAskedPerRole() async throws {
        let catalog = try await ContentStore.shared.content()
        for role in Curriculum.ROLES {
            #expect(Welcome.alwaysAsked(role, in: catalog) > 0, "\(role)")
        }
        #expect(Welcome.alwaysAsked("Investment Banking", in: .empty) == 0)
    }

    /// The Interview term's value: "Sat, Oct 31", with the year when it isn't this year's; nothing
    /// for no date or one that isn't a date.
    @Test func interviewValueOnTheCard() {
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: now)
        #expect(Welcome.interviewText("\(thisYear)-10-31", now: now) == "Sat, Oct 31")
        #expect(Welcome.interviewText("2099-11-20", now: now) == "Fri, Nov 20, 2099")
        #expect(Welcome.interviewText(nil, now: now) == nil)
        #expect(Welcome.interviewText("2099-13-01", now: now) == nil)
    }
}
