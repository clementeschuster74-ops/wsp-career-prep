import Foundation

/// src/lib/routes.ts: every screen's web address, read and written the web's way, so a link from
/// the web app, an older link and a restored place all land on the same screen (FEATURES SH-35,
/// SH-36, P-01, Q-04). The app itself navigates with `Route` (Navigation.swift); addresses are for
/// links coming in (`Router.openLink`) and for the logic ports that build the web's URLs.
///
///   /questions                  All questions (old list=drills and list=yours links land here too)
///   /questions?topic=valuation  All questions (filters in the query, below)
///   /questions/ACC-12           one question (same query: the list it's stepping through)
///   /questions?list=sets        the student's study sets; list=set&set=<id> one set, in its order
///   /questions/ACC-12?set=core:accounting&from=/home   a sealed drill: the question in a named
///                               set (`DrillSet`), opened from `from`, stepped through alone, so
///                               Back and Finish return there
///   /questions?list=mine        the student's own questions (MY-1…), opened as /questions/MY-1?list=mine
///   /questions?list=teasers     Brain Teasers (&game=group-it|order-up&day=2026-10-16, &week=<monday>)
///   /sessions?topic=valuation   Study Sessions, on a topic tab
///   /sessions/acc-fs-1          one study session
///   /coach                      the AI Coach start screen; /ask is Ask's chat
///   /mock-interviews/new, /mock-interviews/<id>   a mock's setup, run or results (a bare
///                               /mock-interviews opens Mock interview's home)
///   /home (old /progress, /report-card and /focus-areas links land there too)
///   /home/test                  the placement test (?new: its start page); /home?plan opens
///                               the study plan
///   /home/path                  Your path: the five stages with their checklists
///   /home/achievements          every achievement
/// "/" and anything unknown show Home, the landing page.
///
/// The list has no pages (one continuous list, FEATURES Q-29): an old link's `?page=` is ignored
/// and never written.
enum Routes {
    /// The web's page ids (src/data/nav.ts `Page`), in `PAGE_PATH`'s order. The app's own
    /// destinations are fewer (`Page`): most of these are screens inside one (`target(of:in:)`).
    enum WebPage: String, CaseIterable, Sendable {
        case questionBank = "question-bank"
        case coaching
        case mockInterviews = "mock-interviews"
        case reportCard = "report-card"
        case path
        case resumeBuilder = "resume-builder"
        case coach
        case ask
        case books
        case practiceTools = "practice-tools"
        case paperLbo = "paper-lbo"
        case networking
        case applications

        /// `PAGE_PATH[page]`.
        var path: String {
            switch self {
            case .questionBank: "/questions"
            case .coaching: "/sessions"
            case .mockInterviews: "/mock-interviews"
            case .reportCard: "/home"
            case .path: "/path"
            case .resumeBuilder: "/resume-builder"
            case .coach: "/coach"
            case .ask: CoachBridge.ASK_PATH
            case .books: "/books"
            case .practiceTools: "/practice-tools"
            case .paperLbo: "/paper-lbo"
            case .networking: "/networking"
            case .applications: "/applications"
            }
        }
    }

    /// Inside Home: the placement test, the study plan's dialog and the achievements; Path, the
    /// journey (it was Home's /home/path).
    static let TEST_PATH = "\(WebPage.reportCard.path)/test"
    static let PLAN_PATH = "\(WebPage.reportCard.path)?plan"
    static let PATH_PATH = WebPage.path.path

    /// A mock interview of a fixed list of questions (by number, e.g. "BEH-1"), called `name`
    /// (routes.ts `mockListUrl`): Home's next step starts one this way.
    static func mockListUrl(name: String, numbers: [String]) -> String {
        "\(WebPage.mockInterviews.path)/new?name=\(formEncode(name))&q=\(formEncode(numbers.joined(separator: ",")))"
    }

    /// `URLSearchParams`' encoding: letters, digits and `*-._` as they are, a space as `+`, the rest
    /// as UTF-8 escapes.
    static func formEncode(_ text: String) -> String {
        let keep = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789*-._".utf8)
        return text.utf8.map { b in
            b == 32 ? "+" : keep.contains(b) ? String(UnicodeScalar(b)) : String(format: "%%%02X", b)
        }.joined()
    }
    static let ACHIEVEMENTS_PATH = "\(WebPage.reportCard.path)/achievements"

    /// Home's old addresses (it was Progress, and before that the Report Card and Focus Areas),
    /// moved to /home with whatever came after them: /progress/test is /home/test (`movedHome`).
    static func movedHome(_ path: String) -> String? {
        for old in ["/progress", "/report-card", "/focus-areas"] where path == old || path.hasPrefix(old + "/") {
            return movedHome(WebPage.reportCard.path + path.dropFirst(old.count)) ?? WebPage.reportCard.path + path.dropFirst(old.count)
        }
        // Home's old Your path is Path now.
        if path == "/home/path" { return WebPage.path.path }
        return nil
    }

    static func pageOf(_ path: String) -> WebPage {
        if movedHome(path) != nil { return .reportCard }
        return WebPage.allCases.first { path == $0.path || path.hasPrefix($0.path + "/") } ?? .reportCard
    }

    /// The part of the path after a page's own, decoded, e.g. "ACC-12" in /questions/ACC-12; nil
    /// when there is none. A malformed escape, which throws on the web, is nil too.
    static func subpath(_ path: String, _ page: WebPage) -> String? {
        // The page's path is ASCII, so its UTF-8 length is the web's `slice` offset.
        let rest = String(decoding: Array(path.utf8.dropFirst(page.path.utf8.count + 1)), as: UTF8.self)
        guard let decoded = rest.removingPercentEncoding, !decoded.isEmpty else { return nil }
        return decoded
    }

    // MARK: Topics

    /// Short, readable topic names for URLs, by topic name (`Chapter.name`).
    private static let TOPIC_SLUG: [String: String] = [
        "Accounting": "accounting",
        "EV / Equity Value / Capital Structure": "ev",
        "Valuation": "valuation",
        "M&A": "ma",
        "LBO / Sponsors": "lbo",
        "Financial Modeling / Excel Logic": "modeling",
        "Corporate Finance / Markets": "markets",
        "Brainteasers": "brainteasers",
        "Industry / Deal Judgment": "industry",
        "Behavioral / Practical Judgment": "behavioral",
    ]
    private static let SLUG_TOPIC = Dictionary(uniqueKeysWithValues: TOPIC_SLUG.map { ($1, $0) })

    /// A topic's slug, "all" for every topic; nil for a name that isn't a topic.
    static func topicSlug(_ topic: String) -> String? {
        topic == "all" ? "all" : TOPIC_SLUG[topic]
    }

    /// The topic a slug names, "all", or nil when the link doesn't name one.
    static func topicFromSlug(_ slug: String?) -> String? {
        guard let slug else { return nil }
        return slug == "all" ? "all" : SLUG_TOPIC[slug]
    }

    // MARK: The Question Bank's list

    /// The options of a filter that are named, in their usual order. Options within a filter add up.
    private static func pick<T: RawRepresentable>(_ raw: String?, _ allowed: [T]) -> [T]
    where T.RawValue == String {
        guard let raw else { return [] }
        let named = Set(raw.split(separator: ",", omittingEmptySubsequences: false).map(String.init))
        return allowed.filter { named.contains($0.rawValue) }
    }

    /// `String.prototype.replace` with a string: the first occurrence only.
    private static func replacingFirst(_ text: String, _ old: String, with new: String) -> String {
        guard let range = text.range(of: old) else { return text }
        return text.replacingCharacters(in: range, with: new)
    }

    /// Always and Often asked: what the old list=yours link reads as.
    private static let YOURS: [QuestionMeta.ListTier] = [.always, .usually]
    /// The two daily games, by the id the address names.
    static let GAME_IDS = ["group-it", "order-up"]

    /// A path inside the app, nothing a link could use to leave it (`appPath`). Tabs and line
    /// breaks are out too: a URL parser drops them, so "/\t/evil.test" would become "//evil.test".
    static func appPath(_ raw: String?) -> String? {
        guard let raw, raw.hasPrefix("/"), !raw.hasPrefix("//"), !raw.hasPrefix("/\\") else { return nil }
        // Unicode scalars, not Characters: "\r\n" is one Character, equal to neither "\r" nor "\n".
        guard !raw.unicodeScalars.contains(where: { $0 == "\t" || $0 == "\n" || $0 == "\r" }) else { return nil }
        return raw
    }

    static func readQuestionView(_ params: DeepLinks.Location) -> QuestionView {
        let list = params.get("list")
        var view = QuestionView()
        // Without list=set, `set` names a drill's set; it carries its category, which a bare link needs.
        let drillSet = list == "set" ? nil : DrillSet.parse(params.get("set"))
        // Older links name the tiers must-know and essential, and list=yours is those two.
        let tiers = pick(
            params.get("tier").map { replacingFirst(replacingFirst($0, "must-know", with: "always"), "essential", with: "usually") },
            QuestionMeta.LIST_TIERS.map(\.id)
        )
        view.teasers = list == "teasers"
            ? TeasersView(game: GAME_IDS.first { $0 == params.get("game") }, day: params.get("day"), week: params.get("week"))
            : nil
        view.mine = list == "mine"
        view.topic = topicFromSlug(params.get("topic")) ?? drillSet?.topic
        view.tiers = list == "yours" && tiers.isEmpty ? YOURS : tiers
        view.q = params.get("q") ?? ""
        view.difficulties = pick(params.get("difficulty"), QuestionMeta.DIFFICULTIES.map(\.id))
        // Older links name number ranges; each goes to the band holding most of it.
        view.scores = pick(
            params.get("score").map {
                replacingFirst($0.replacingOccurrences(of: "0-4", with: "shaky").replacingOccurrences(of: "5-7", with: "shaky"), "8-10", with: "almost")
            },
            QuestionMeta.SCORE_BANDS.map(\.id)
        )
        view.tags = pick(params.get("tag"), QuestionMeta.TAGS.map(\.id))
        view.starred = params.get("starred") == "1"
        view.concept = params.get("concept")
        view.sort = QuestionMeta.SORTS.first { $0.id.rawValue == params.get("sort") }?.id ?? .number
        if list == "sets" {
            view.set = ""
        } else if list == "set" {
            view.set = params.get("set") ?? ""
        }
        view.drillSet = drillSet
        view.from = appPath(params.get("from"))
        view.outside = params.get("outside") == "1" ? true : nil
        return view
    }

    /// The Sets tab, a set, or one of its questions (stepping through the set). A set has no filters.
    static func setsUrl(_ set: String, number: String? = nil) -> String {
        let number = present(number)
        let query = set.isEmpty ? [("list", "sets")] : [("list", "set"), ("set", set)]
        return "\(WebPage.questionBank.path)\(number.map { "/\($0)" } ?? "")?\(encode(query))"
    }

    /// Only what's set goes in the URL, so an unfiltered list is just /questions?topic=accounting.
    /// `drill` opens the question with its drill already started (from Home).
    static func questionsUrl(_ view: QuestionView, number: String? = nil, drill: Bool = false) -> String {
        let number = present(number)
        if view.paperLbo == true { return WebPage.paperLbo.path }
        if let set = view.set { return setsUrl(set, number: number) }
        let base = "\(WebPage.questionBank.path)\(number.map { "/\($0)" } ?? "")"
        if view.mine { return "\(base)?list=mine" }
        if let t = view.teasers {
            var own: [(String, String)] = [("list", "teasers")]
            for (key, value) in [("game", t.game), ("day", t.day), ("week", t.week)] {
                if let value, !value.isEmpty { own.append((key, value)) }
            }
            return "\(WebPage.questionBank.path)?\(encode(own))"
        }
        var params: [(String, String)] = []
        // A drill's set already names its category.
        if let topic = view.topic, !topic.isEmpty, topic != view.drillSet?.topic, let slug = topicSlug(topic) {
            params.append(("topic", slug))
        }
        let tiers = view.yours && view.tiers.isEmpty ? YOURS : view.tiers
        if !tiers.isEmpty { params.append(("tier", tiers.map(\.rawValue).joined(separator: ","))) }
        if !view.q.isEmpty { params.append(("q", view.q)) }
        if !view.difficulties.isEmpty { params.append(("difficulty", view.difficulties.map(\.rawValue).joined(separator: ","))) }
        if !view.scores.isEmpty { params.append(("score", view.scores.map(\.rawValue).joined(separator: ","))) }
        if !view.tags.isEmpty { params.append(("tag", view.tags.map(\.rawValue).joined(separator: ","))) }
        if view.starred { params.append(("starred", "1")) }
        if let concept = view.concept, !concept.isEmpty { params.append(("concept", concept)) }
        if view.sort != .number { params.append(("sort", view.sort.rawValue)) }
        if view.outside == true { params.append(("outside", "1")) }
        if let drillSet = view.drillSet { params.append(("set", drillSet.param)) }
        if let from = view.from, !from.isEmpty { params.append(("from", from)) }
        if number != nil && drill { params.append(("drill", "1")) }
        return params.isEmpty ? base : "\(base)?\(encode(params))"
    }

    /// The web tests `number` for truth, so an empty one is no question.
    private static func present(_ number: String?) -> String? {
        number.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// `URLSearchParams.toString()`: application/x-www-form-urlencoded, where only ASCII letters,
    /// digits and `*-._` stay as written, a space is "+", and every other UTF-8 byte is `%XX`.
    static func encode(_ params: [(String, String)]) -> String {
        params.map { "\(formEncoded($0.0))=\(formEncoded($0.1))" }.joined(separator: "&")
    }

    private static func formEncoded(_ text: String) -> String {
        let hex = Array("0123456789ABCDEF")
        var out = ""
        for byte in text.utf8 {
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
                 UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "*"), UInt8(ascii: "-"),
                 UInt8(ascii: "."), UInt8(ascii: "_"):
                out.append(Character(Unicode.Scalar(byte)))
            case UInt8(ascii: " "):
                out.append("+")
            default:
                out.append("%")
                out.append(hex[Int(byte >> 4)])
                out.append(hex[Int(byte & 0x0F)])
            }
        }
        return out
    }

    // MARK: Links onto destinations (SH-36)

    /// Where a link lands: the destination, its whole stack, and the Question Bank's list state
    /// when the link names it.
    struct Target: Hashable, Sendable {
        var page: Page
        var path: [Route] = []
        /// The list the link shows, or the one an opened question steps through; nil leaves the
        /// window's list as it is.
        var questionView: QuestionView?
        /// /home?plan: Home opens the study plan's dialog.
        var plan = false
    }

    /// Mock interviews' setup path segment (MockInterviews.tsx `NEW`).
    private static let NEW = "new"
    /// The question lists an old `?source=` mock link may name (src/data/mock.ts `SOURCES`).
    private static let MOCK_SOURCES: Set<String> = ["all", "needs-work", "starred", "not-tried"]

    /// The screen a link names, as App.tsx and each page read their address.
    static func target(of location: DeepLinks.Location, in catalog: Catalog) -> Target {
        let path = movedHome(location.path) ?? location.path
        switch pageOf(path) {
        case .reportCard:
            switch subpath(path, .reportCard) {
            case "test":
                // PlacementTest.tsx reads `params.has('new')`: its start page, even over a test taken.
                return Target(page: .progress, path: [.placementTest(new: location.has("new"))])
            case "achievements":
                return Target(page: .progress, path: [.achievements])
            default:
                return Target(page: .progress, plan: location.has("plan"))
            }

        case .questionBank, .practiceTools:
            // The old Practice tools page redirects to a bare /questions.
            let at = pageOf(path) == .practiceTools ? DeepLinks.Location(WebPage.questionBank.path) : location
            let view = readQuestionView(at)
            // One set is its own screen over the Sets tab; a question in it opens over that screen,
            // so Back goes to the set, as it does after Practice in order.
            let set = view.set.flatMap { $0.isEmpty ? nil : $0 }
            let setPath: [Route] = set.map { [Route.studySet(id: $0)] } ?? []
            // Numbers are upper case, so this is the web's case-insensitive lookup.
            if let number = subpath(at.path, .questionBank)?.uppercased() {
                // A sealed drill leaves the list behind it as it is: Back and Finish go to `from`.
                let sealed = view.drillSet != nil && view.from != nil
                return Target(page: .questions,
                              path: setPath + [.question(number: number, list: view, drill: at.get("drill") == "1")],
                              questionView: set != nil ? StudySets.setView("") : sealed ? nil : view)
            }
            if set != nil {
                return Target(page: .questions, path: setPath, questionView: StudySets.setView(""))
            }
            // A bare /questions is Drills; list=teasers and the rest name their tab.
            return Target(page: .questions, questionView: view)

        case .paperLbo:
            // The bank's fifth tab, in place (QuestionBank.tabView(.lbo)).
            return Target(page: .questions, questionView: QuestionView(yours: false, paperLbo: true))

        case .coaching:
            if let lesson = subpath(path, .coaching), Sessions.findLesson(lesson, in: catalog) != nil {
                return Target(page: .coach, path: [.studySession(
                    lesson: lesson,
                    from: location.get("from"),
                    conversation: location.get("c"),
                    focus: location.get("focus"),
                    at: location.get("m").flatMap(messageIndex)
                )])
            }
            // The library; an unknown session shows it too. An older link's show= is the status.
            let topic = topicFromSlug(location.get("topic"))
            let status = (location.get("status") ?? location.get("show")).flatMap { raw in
                SessionStatus.SESSION_STATUSES.first { $0.id.rawValue == raw }?.id.rawValue
            }
            return Target(page: .coach, path: [.studyLibrary(
                topic: topic == "all" ? nil : topic,
                status: status,
                q: location.get("q") ?? ""
            )])

        case .coach:
            return Target(page: .coach)

        case .ask:
            return Target(page: .coach, path: [.chat])

        case .mockInterviews:
            let open = subpath(path, .mockInterviews)
            if open == NEW {
                // ?name=…&q=BEH-1,BEH-2: a mock of exactly those questions (the web's mockListUrl).
                let list = Mock.listOf(
                    name: location.get("name"),
                    numbers: (location.get("q") ?? "").split(separator: ",", omittingEmptySubsequences: false).map(String.init),
                    in: catalog
                )
                return Target(page: .coach, path: [.mockSetup(start: location.get("start"), list: list)])
            }
            if let open { return Target(page: .coach, path: [.mock(id: open)]) }
            // Old links (?source=needs-work) open setup on that list.
            if let source = location.get("source"), MOCK_SOURCES.contains(source) {
                return Target(page: .coach, path: [.mockSetup(start: source)])
            }
            return Target(page: .coach, path: [.mockHome])

        case .resumeBuilder:
            return Target(page: .resume)

        case .networking:
            return Target(page: .networking)

        case .applications:
            return Target(page: .applications)

        case .books:
            return Target(page: .books)

        case .path:
            return Target(page: .path)
        }
    }

    /// `Number(m)` for a message index: blank is 0, a whole number is itself, anything else
    /// (NaN on the web, which finds no message) is nil.
    private static func messageIndex(_ raw: String) -> Int? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return 0 }
        guard let value = Double(text), value.isFinite, value == value.rounded(),
              abs(value) <= Double(Int32.max) else { return nil }
        return Int(value)
    }
}

extension Router {
    /// Shows the screen a link names, as the web's address does: its destination is selected and
    /// that destination's stack becomes the link's screen. /home?plan opens the study plan's
    /// dialog (`showsPlan`), and any other address closes it, as the web's address does.
    @discardableResult
    func openLink(_ location: DeepLinks.Location, in catalog: Catalog) -> Routes.Target {
        let target = Routes.target(of: location, in: catalog)
        links &+= 1
        page = target.page
        forgetMove(on: target.page, keeping: target.path)
        paths[target.page] = target.path
        if let view = target.questionView { questionView = view }
        showsPlan = target.plan
        return target
    }
}
