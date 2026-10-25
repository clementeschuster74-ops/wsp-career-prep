import Foundation
import Testing
@testable import WSPPrep

/// Study sets (src/components/questions/StudySets.tsx), mirroring StudySets.test.tsx with the same
/// inputs and outputs: Add to set's New set and checkboxes, a set listed and stepped in its own
/// order, rename and delete, and Make a set with AI's request, its saved set and its failures.
/// The web's DOM-only assertions (the empty state's single button, the menu's roles) are covered by
/// the view and listed in the port report.
@MainActor
struct StudySetsTests {
    static let gateway = URL(string: "http://127.0.0.1:18995")!

    actor Recorder {
        var requests: [URLRequest] = []
        func add(_ request: URLRequest) { requests.append(request) }
    }

    /// A gateway that answers every request with `status` and `json`, recording what it was sent.
    static func respond(_ status: Int, _ json: String, into recorder: Recorder) -> APIClient.Transport {
        { request, _ in
            await recorder.add(request)
            let response: URLResponse = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(json.utf8), response)
        }
    }

    /// What a `@MainActor` callback saw.
    @MainActor final class Box<T> {
        var value: T
        init(_ value: T) { self.value = value }
    }

    static func model(_ transport: @escaping APIClient.Transport, gateway: URL? = gateway) -> AISetModel {
        AISetModel(
            transport: transport, baseURL: { gateway }, ownerKey: { _ in nil },
            catalogVersion: { "sha256:" + String(repeating: "a", count: 64) })
    }

    static func id(_ number: String, _ catalog: Catalog) throws -> String {
        let question = try #require(catalog.question(number: number))
        return question.id
    }

    @Test func addToSetMakesASetWithTheQuestionAndTheBoxesAddAndTakeItOut() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let acc2 = try Self.id("ACC-2", catalog)
        let acc5 = try Self.id("ACC-5", catalog)
        let other = try progress.saveSet(name: "Tonight", items: [acc2])

        #expect(StudySets.makeSet(named: "Superday", with: acc5, progress: progress))
        let made = try #require(Progress.setsByDate(progress.state).first { $0.name == "Superday" })
        #expect(made.items == [acc5])
        // Its box shows checked: the set holds the question.
        #expect(made.items.contains(acc5))

        #expect(progress.state.sets[other.id]?.items.contains(acc5) == false)
        progress.toggleInSet(other.id, acc5)
        #expect(progress.state.sets[other.id]?.items == [acc2, acc5])
        progress.toggleInSet(other.id, acc5)
        #expect(progress.state.sets[other.id]?.items == [acc2])

        // A blank name makes nothing.
        #expect(!StudySets.makeSet(named: "   ", with: acc5, progress: progress))
        #expect(progress.state.sets.count == 2)
    }

    @Test func aSetListsAndStepsThroughItsQuestionsInItsOwnOrder() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let set = try progress.saveSet(name: "Mixed", items: [try Self.id("VAL-3", catalog), try Self.id("ACC-1", catalog), try Self.id("ACC-6", catalog), "gone-id"])

        // `/questions?list=set&set=<id>` reads back as the set's view.
        #expect(Routes.readQuestionView(DeepLinks.Location(Routes.setsUrl(set.id))) == StudySets.setView(set.id))
        #expect(StudySets.setView(set.id).set == set.id)

        let questions = StudySets.questionsByIds(set.items, progress.state, in: catalog)
        #expect(questions.map(\.number) == ["VAL-3", "ACC-1", "ACC-6"])
        #expect(StudySets.countLabel(questions.count) == "3 questions")
        #expect(StudySets.countLabel(1) == "1 question")

        // Practice in order opens the first question stepping through the set.
        #expect(Routes.questionsUrl(StudySets.setView(set.id), number: questions[0].number) == "/questions/VAL-3?list=set&set=\(set.id)")
        #expect(Routes.questionsUrl(StudySets.setView(set.id), number: questions[1].number) == "/questions/ACC-1?list=set&set=\(set.id)")
    }

    @Test func aSetRenamesAndDeletesOnlyAfterConfirming() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let acc1 = try Self.id("ACC-1", catalog)
        let set = try progress.saveSet(name: "Old name", items: [acc1])

        try progress.saveSet(id: set.id, name: "New name")
        #expect(progress.state.sets[set.id]?.name == "New name")
        #expect(progress.state.sets[set.id]?.items == [acc1])
        #expect(progress.state.sets[set.id]?.at == set.at)

        // Cancel changes nothing; Delete removes it and goes back to the list of sets.
        #expect(Progress.setsByDate(progress.state).count == 1)
        progress.deleteSet(set.id)
        #expect(Progress.setsByDate(progress.state).isEmpty)
        #expect(Routes.questionsUrl(StudySets.setView("")) == "/questions?list=sets")
    }

    @Test func makeASetWithAISavesTheCoachsSetInItsOrderMappedToTheBanksIds() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let recorder = Recorder()
        let model = Self.model(Self.respond(200, """
            {"schemaVersion":1,"title":"LBO basics","questionIds":["LBO-2","ACC-1"],"expandedBeyondDirectMatches":false,"expansionSummary":null}
            """, into: recorder))
        model.practice = "  LBO basics "
        model.mix = .fullInterview
        let opened = Box<String?>(nil)
        await model.submit(progress: progress, in: catalog) { opened.value = $0.id }?.value

        let sets = Progress.setsByDate(progress.state)
        #expect(sets.count == 1)
        let made = try #require(sets.first)
        #expect(made.name == "LBO basics")
        let lbo2 = try Self.id("LBO-2", catalog)
        let acc1 = try Self.id("ACC-1", catalog)
        #expect(made.items == [lbo2, acc1])
        #expect(made.by == .ai)
        #expect(opened.value == made.id)
        #expect(Routes.questionsUrl(StudySets.setView(made.id)) == "/questions?list=set&set=\(made.id)")

        let first = await recorder.requests.first
        let request = try #require(first)
        #expect(request.url?.absoluteString == "http://127.0.0.1:18995/coach-api/study-playlists/generate")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let data = try #require(request.httpBody)
        let json = try JSONSerialization.jsonObject(with: data)
        let body = try #require(json as? [String: Any])
        #expect(body["schemaVersion"] as? Int == 1)
        #expect(body["description"] as? String == "LBO basics")
        #expect(body["count"] as? Int == 10)
        #expect((body["shape"] as? [String: Any])?["kind"] as? String == "full-interview")
        let catalogVersion = try #require(body["catalogVersion"] as? String)
        #expect(catalogVersion.wholeMatch(of: #/sha256:[0-9a-f]{64}/#) != nil)
        let requestId = try #require(body["requestId"] as? String)
        #expect(requestId.wholeMatch(of: #/[0-9a-f-]{36}/#) != nil)
    }

    @Test func makeASetWithAISaysPlainlyWhenTheCoachCantBeReachedOrIsOffAndSavesNothing() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)

        let offline = Self.model({ _, _ in throw URLError(.cannotConnectToHost) })
        offline.practice = "  LBO basics "
        await offline.submit(progress: progress, in: catalog) { _ in }?.value
        #expect(offline.error.hasPrefix("Couldn’t reach the Coach"))
        #expect(!offline.busy)
        #expect(progress.state.sets.isEmpty)

        let off = Self.model(Self.respond(503, #"{"schemaVersion":1,"status":"failed","code":"unavailable"}"#, into: Recorder()))
        off.practice = "LBO basics"
        await off.submit(progress: progress, in: catalog) { _ in }?.value
        #expect(off.error.contains("AI isn’t available right now"))
        #expect(progress.state.sets.isEmpty)

        // No gateway set up: the web's unreachable Coach.
        let none = Self.model(Self.respond(200, "{}", into: Recorder()), gateway: nil)
        none.practice = "LBO basics"
        await none.submit(progress: progress, in: catalog) { _ in }?.value
        #expect(none.error == StudySetAI.UNREACHABLE)
        #expect(progress.state.sets.isEmpty)
    }

    @Test(arguments: [
        (503, #"{"code":"unavailable"}"#, StudySetAI.FAILED["unavailable"]!),
        (403, #"{"code":"forbidden"}"#, StudySetAI.FAILED["forbidden"]!),
        (429, #"{"code":"rate_limited"}"#, "The Coach is busy. Wait a minute and try again."),
        (422, #"{"code":"insufficient_candidates"}"#, "Not enough questions match that. Describe it more broadly, or ask for fewer questions."),
        (409, #"{"code":"stale_catalog"}"#, "The Coach is using a different version of the questions. Reload the page and try again."),
        (500, #"{"code":"something_new"}"#, StudySetAI.FAILED["unavailable"]!),
        (500, #"{"code":5}"#, StudySetAI.FAILED["unavailable"]!),
        (502, "<html>Bad gateway</html>", StudySetAI.UNREACHABLE),
        (200, "", StudySetAI.UNREACHABLE),
        (200, "null", StudySetAI.UNREACHABLE),
        (200, #"{"title":"LBO","questionIds":["NOPE-1"]}"#, StudySetAI.UNREADABLE),
        (200, #"{"title":7,"questionIds":["ACC-1"]}"#, StudySetAI.UNREADABLE),
        (200, #"{"questionIds":["ACC-1"]}"#, StudySetAI.UNREADABLE),
        (200, "[1]", StudySetAI.UNREADABLE),
    ])
    func failuresReadAsTheWebReadsThem(status: Int, json: String, message: String) async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(StudySetAI.outcome(status: status, body: Data(json.utf8), in: catalog) == .failed(message))
    }

    @Test func unknownNumbersAreDroppedAndAliasesResolve() async throws {
        let catalog = try await ContentStore.shared.content()
        let acc1 = try Self.id("ACC-1", catalog)
        let outcome = StudySetAI.outcome(status: 200, body: Data(#"{"title":"Mix","questionIds":["NOPE-1","acc-1",3]}"#.utf8), in: catalog)
        #expect(outcome == .made(name: "Mix", items: [acc1]))
    }

    @Test func closingTheDialogCancelsTheRequestAndALateAnswerSavesNothing() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let (gate, open) = AsyncStream<Void>.makeStream()
        let model = Self.model({ request, _ in
            for await _ in gate { break }
            let response: URLResponse = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(#"{"title":"Late","questionIds":["ACC-1"]}"#.utf8), response)
        })
        model.practice = "LBO basics"
        let opened = Box(false)
        let submitted = model.submit(progress: progress, in: catalog) { _ in opened.value = true }
        let task = try #require(submitted)
        #expect(model.busy)
        // A second Make set while one is under way does nothing.
        #expect(model.submit(progress: progress, in: catalog) { _ in } == nil)
        model.cancel()
        open.yield(())
        open.finish()
        await task.value
        #expect(progress.state.sets.isEmpty)
        #expect(!opened.value)
        #expect(model.error.isEmpty)
    }

    @Test func blankDescriptionsAskNothingAndFieldsKeepTheirLimits() async throws {
        let catalog = try await ContentStore.shared.content()
        let recorder = Recorder()
        let model = Self.model(Self.respond(200, "{}", into: recorder))
        model.practice = "   "
        #expect(model.submit(progress: ProgressStore(fileURL: nil), in: catalog) { _ in } == nil)
        let sent = await recorder.requests
        #expect(sent.isEmpty)

        #expect(StudySets.clamp(String(repeating: "a", count: 61), Progress.LIMITS.name).count == 60)
        #expect(StudySets.clamp(String(repeating: "😀", count: 31), Progress.LIMITS.name).utf16.count == 60)
        #expect(StudySets.clamp("short", StudySetAI.MAX_DESCRIPTION) == "short")
    }
}
