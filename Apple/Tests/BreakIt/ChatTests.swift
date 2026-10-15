import Foundation
import Synchronization
import Testing
@testable import WSPPrep

// Break-it, area 4 (AI Coach Chat), logic tests. They drive the real `ChatModel` with a real
// `ChatStore`/`DraftStore`/`CoachBridge` and the bundled bank. The only substitute is the gateway
// client, which is the model's own injection point (`ChatModel.Client`); the tests reuse the
// working `CoachWorkspaceTests.Gateway` for it.

@MainActor
private func breakItChatSetUp() async throws -> (ChatModel, CoachBridge, CoachWorkspaceTests.Gateway, Catalog) {
    let chats = ChatStore(fileURL: nil)
    let gateway = CoachWorkspaceTests.Gateway()
    let model = ChatModel(chats: chats, drafts: DraftStore(defaults: nil), client: gateway.client)
    let bridge = CoachBridge(router: Router(), chats: chats)
    let catalog = try await ContentStore.shared.content()
    gateway.status.withLock {
        $0 = CoachAPI.Status(status: "ready", catalogVersion: "sha256:" + String(repeating: "a", count: 64))
    }
    await model.connect()
    return (model, bridge, gateway, catalog)
}

@MainActor
private func breakItChatSettle(_ model: ChatModel) async {
    for _ in 0..<2_000 where model.replying { await Task.yield() }
}

@MainActor
struct BreakItChatTests {
    // MARK: 1. An Ask must not swallow the files staged in the new chat

    /// BREAKS: the student stages a file in a new chat (empty text box), then another part of the
    /// app hands the Chat an Ask with its own file. `deliver` runs `files = added`, which REPLACES the
    /// new chat's staged files, so the student's file is silently dropped: it is neither sent nor
    /// left staged. (When the text box is not empty, the same code path keeps both via `keep`.)
    /// STEPS: connected Chat, new chat; `model.files = [mine]` with no draft; `bridge.openCoach(.ask
    /// (text:, files: [theirs]))`; `model.take`; let the reply finish.
    /// EXPECTED: nothing the student staged is lost: "mine" is in the sent message or still staged
    /// (the model's own rule, ChatView.swift:48-49 and 178: "a new chat that already holds a draft
    /// keeps both, unsent"). Web: the Coach composer keeps its staged files when a host request
    /// arrives (src/components/coach/CoachWorkspace.tsx:36-44 posts only the request).
    /// SUSPECT: Apple/Features/Coach/ChatView.swift:179-185 (`files = added` in `deliver`).
    @Test func anAskKeepsFilesAlreadyStagedInTheNewChat() async throws {
        let (model, bridge, gateway, catalog) = try await breakItChatSetUp()
        let mine = CoachBridge.CoachFile(name: "mine.md", type: "text/markdown", size: 14, content: "MINE-CONTENT-7")
        let theirs = CoachBridge.CoachFile(name: "theirs.txt", type: "text/plain", size: 5, content: "THEIRS")
        model.files = [mine]
        bridge.openCoach(.ask(text: "What is WACC?", files: [theirs]))
        model.take(from: bridge, in: catalog)
        await breakItChatSettle(model)
        let sentText = gateway.messages.joined(separator: "\n")
        #expect(sentText.contains("MINE-CONTENT-7") || model.files.contains(mine),
                "The student's staged file vanished: not sent, not staged.")
    }

    // MARK: 2. An Ask over the Coach's limit is dropped by the web, not sent

    /// BREAKS: a host request is validated by the Coach before it is accepted: an Ask whose text is
    /// blank or longer than 8,000 characters is dropped (`text.trim() && text.length <= 8000`).
    /// Natively `deliver` sends any text unmeasured, so an 8,001-character Ask goes to the gateway
    /// as a normal message.
    /// STEPS: connected; `bridge.openCoach(.ask(text: 8,001 characters))`; `model.take`.
    /// EXPECTED: nothing is sent (the request is refused as on the web).
    /// Web: coach/embedded.js:611-613 (`text.trim() && text.length <= 8000`).
    /// SUSPECT: Apple/Features/Coach/ChatView.swift:172-185 (`deliver` / `.ask` is never measured),
    /// comment at :271-274 says "isn't measured again, as on the web", which the embedded.js line
    /// contradicts.
    @Test func anOverlongAskFromElsewhereIsRefusedAsOnTheWeb() async throws {
        let (model, bridge, gateway, catalog) = try await breakItChatSetUp()
        let long = String(repeating: "a", count: ChatModel.MAX_REQUEST + 1)
        bridge.openCoach(.ask(text: long))
        model.take(from: bridge, in: catalog)
        await breakItChatSettle(model)
        #expect(gateway.messages.isEmpty, "An 8,001-character Ask was sent; the web drops it.")
    }

    // MARK: 3. Stop must really cancel the stream (guards the backlog row "a stream stops on leave")

    /// GUARD, not a suspected break (backlog "4 Chat": a stream stops on leave). Leaving the Chat
    /// calls `stop()`. The request must be cancelled, not only hidden: after `stop()` the gateway's
    /// stream sees its consumer gone (`yield` returns `.terminated`), a late chunk never reaches
    /// the chat, and the stopped words stay once.
    /// STEPS: send; the reply hangs after "Partial"; `stop()`; the gateway yields "LATE".
    /// EXPECTED: yield is `.terminated`; messages are ["Explain WACC", "Partial"]; reply is empty.
    /// Web: embedded.js `stopActivity` on an inactive Coach.
    /// SUSPECT: Apple/Features/Coach/ChatView.swift:399-412.
    @Test func stoppingCancelsTheStreamAndALateChunkChangesNothing() async throws {
        let (model, _, gateway, catalog) = try await breakItChatSetUp()
        gateway.reply.withLock { $0 = .hang("Partial") }
        model.send("Explain WACC", in: catalog)
        for _ in 0..<2_000 where model.reply.isEmpty { await Task.yield() }
        model.stop()
        for _ in 0..<200 { await Task.yield() }
        let late = gateway.open.withLock { $0 }?.yield(.text("LATE"))
        if case .terminated? = late {} else {
            Issue.record("The stream is still being consumed after Stop (yield returned \(String(describing: late))).")
        }
        for _ in 0..<200 { await Task.yield() }
        #expect(model.reply.isEmpty)
        #expect(model.messages.map(\.content) == ["Explain WACC", "Partial"])
        #expect(model.end == .stopped)
    }

    // MARK: 4. A double send sends once (guards the area list "a double send")

    /// GUARD (area 4 list: a double send). Two Send taps in the same turn of the run loop, with
    /// the same text still in the box, must produce one request and one user message.
    /// STEPS: draft "Explain WACC"; `submit(model.draft)` twice with no await between.
    /// EXPECTED: one request; one user message; draft cleared.
    /// SUSPECT: Apple/Features/Coach/ChatView.swift:285-287 (`guard !replying`).
    @Test func aDoubleSendSendsOnce() async throws {
        let (model, _, gateway, catalog) = try await breakItChatSetUp()
        gateway.reply.withLock { $0 = .hang("...") }
        model.draft = "Explain WACC"
        model.submit(model.draft, in: catalog)
        model.submit("Explain WACC", in: catalog)
        for _ in 0..<200 { await Task.yield() }
        #expect(gateway.messages == ["Explain WACC"])
        #expect(model.messages.filter { $0.role == .user }.count == 1)
        #expect(model.draft.isEmpty)
    }
}
