import SwiftUI

/// "Report a problem" on a bank question (src/components/questions/ReportProblem.tsx). It goes to
/// the Coach runtime's question-reports endpoint, through the gateway, in the same shape the Coach's
/// own Flag sends; its reasons are the Coach's. Only the service's own "accepted" (or "already have
/// it") counts as sent; anything else is a failure, never a quiet success.
enum ReportProblem {
    enum Reason: String, Codable, CaseIterable, Sendable {
        case incorrect, unclear, typo, other

        var label: String {
            switch self {
            case .incorrect: "Incorrect answer"
            case .unclear: "Unclear explanation"
            case .typo: "Typo or formatting"
            case .other: "Something else"
            }
        }
    }

    enum Outcome: String, Sendable {
        case sent, unavailable, rateLimited = "rate-limited", rejected, network
    }

    static let MAX_NOTE = 500
    static let ENDPOINT = "/coach-api/question-reports"
    static let PSEUDONYM_KEY = "wsp-report-pseudonym"
    /// The question catalog the Coach's report service checks reports against: `catalogVersion` of
    /// runtime/coach/src/data/questionBankCatalog.lock.json (the Coach is built from the same
    /// questions). ReportProblemTests fails when the lock file moves on and this doesn't.
    static let catalogVersion = "sha256:8224d07761f8ef6089f20effba3440e51af972efa96ac4646bd0d49b4a4f25cb"

    static let noteHint = "Up to \(MAX_NOTE) characters. Leave out names and anything confidential."

    /// The service's answer, as the web reads it: `status` when it's a string, else nothing.
    private struct Reply: Decodable {
        let status: String?
    }

    struct Payload: Encodable, Sendable {
        struct Report: Encodable, Sendable {
            let clientSubmissionId: String
            var targetType = "question"
            let targetId: String
            let reportCatalogVersion: String
            let reason: Reason
            let details: String
            let clientCreatedAt: String
            let deliveryPseudonym: String
        }

        struct Client: Encodable, Sendable {
            var application = "wsp-interview-prep"
            var version = "1.0.0"
        }

        var protocolVersion = 1
        let report: Report
        var client = Client()
    }

    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    /// The web's `AbortSignal.timeout(15_000)`: a 15 s deadline on the whole exchange.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration)
    }()

    static let live: Transport = { try await ReportProblem.session.data(for: $0) }

    /// A lowercase UUID, as `crypto.randomUUID()` writes it.
    static func newID() -> String { UUID().uuidString.lowercased() }

    /// A random ID for this install, so the service can tell repeat reports apart without knowing
    /// who sent them.
    static func pseudonym(_ defaults: UserDefaults) -> String {
        if let saved = defaults.string(forKey: PSEUDONYM_KEY), !saved.isEmpty { return saved }
        let id = newID()
        defaults.set(id, forKey: PSEUDONYM_KEY)
        return id
    }

    /// The note field's `maxLength`, which counts UTF-16 code units as JavaScript does.
    static func clamp(_ note: String) -> String {
        var note = note
        while note.utf16.count > MAX_NOTE { note.removeLast() }
        return note
    }

    static func request(
        question: Question,
        reason: Reason,
        details: String,
        id: String,
        pseudonym: String,
        baseURL: URL,
        now: Date = .now
    ) -> URLRequest? {
        let payload = Payload(report: Payload.Report(
            clientSubmissionId: id,
            targetId: question.number,
            reportCatalogVersion: catalogVersion,
            reason: reason,
            details: details,
            clientCreatedAt: now.ISO8601Format(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
            deliveryPseudonym: pseudonym
        ))
        guard let body = try? JSONEncoder().encode(payload),
              let url = URL(string: ENDPOINT, relativeTo: baseURL)?.absoluteURL
        else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(id, forHTTPHeaderField: "Idempotency-Key")
        request.httpBody = body
        request.timeoutInterval = 15
        return request
    }

    /// Sends one report and says how it went. No gateway is the web's 404: unavailable.
    static func send(_ request: URLRequest?, transport: Transport) async -> Outcome {
        guard let request else { return .unavailable }
        let reply: (Data, URLResponse)
        do {
            reply = try await transport(request)
        } catch {
            return .network
        }
        guard let http = reply.1 as? HTTPURLResponse else { return .unavailable }
        return outcome(status: http.statusCode, body: reply.0)
    }

    static func outcome(status code: Int, body: Data) -> Outcome {
        let status = (try? JSONDecoder().decode(Reply.self, from: body))?.status
        if (code == 201 && status == "accepted") || (code == 409 && status == "duplicate") { return .sent }
        if code == 429 { return .rateLimited }
        if code == 400 || code == 422 { return .rejected }
        // Not set up here (503), no gateway in front (404), or the service is down
        return .unavailable
    }

    static func sentMessage(_ number: String) -> String {
        "Report sent. Thanks for flagging \(number)."
    }

    /// `Couldn’t send the report. ` and the web's `FAILED` line; nil when it went.
    static func failureMessage(_ outcome: Outcome) -> String? {
        let reason: String? = switch outcome {
        case .sent: nil
        case .unavailable: "Reporting isn’t available here right now. Try again later."
        case .rateLimited: "Too many reports from this browser for now. Try again later."
        case .rejected: "The report service didn’t accept it. Check the note and try again."
        case .network: "Check your connection and try again."
        }
        return reason.map { "Couldn’t send the report. \($0)" }
    }
}

/// The report form's state: the reason, the note, and how the last send went.
@MainActor @Observable
final class ReportProblemModel {
    enum Phase: Equatable {
        case idle, sending, finished(ReportProblem.Outcome)
    }

    let question: Question
    var reason: ReportProblem.Reason?
    var note = ""
    private(set) var phase = Phase.idle

    /// One ID per report as written, so a retry of the same report isn't counted twice.
    @ObservationIgnored private var submission: (key: String, id: String)?
    private let transport: ReportProblem.Transport
    private let defaults: UserDefaults

    init(question: Question, transport: @escaping ReportProblem.Transport = ReportProblem.live, defaults: UserDefaults = StoreFiles.defaults) {
        self.question = question
        self.transport = transport
        self.defaults = defaults
    }

    var sent: Bool { phase == .finished(.sent) }

    var failure: String? {
        guard case .finished(let outcome) = phase else { return nil }
        return ReportProblem.failureMessage(outcome)
    }

    /// Send, unless no reason is chosen or a send is under way. The form stays filled on failure.
    func submit(baseURL: URL?) async {
        guard let reason, phase != .sending else { return }
        let key = "\(reason.rawValue)\n\(note)"
        let id: String
        if let submission, submission.key == key {
            id = submission.id
        } else {
            id = ReportProblem.newID()
            submission = (key, id)
        }
        phase = .sending
        var request: URLRequest?
        if let baseURL {
            request = ReportProblem.request(
                question: question,
                reason: reason,
                details: Utils.trim(note),
                id: id,
                pseudonym: ReportProblem.pseudonym(defaults),
                baseURL: baseURL
            )
        }
        phase = .finished(await ReportProblem.send(request, transport: transport))
    }
}

/// A small sheet: what's wrong, an optional note, Send. It says plainly whether the report went.
/// Present it for bank questions only; it closes itself with Cancel or Done.
///
/// The web's `DialogCard` as a system Form sheet: the title is the inline navigation title, then a
/// "What’s wrong?" section of the four reasons, a "Note (optional)" section with the three-line
/// note, its hint and the Weak failure line in the footer; sent, "Report sent. Thanks for flagging
/// {id}." alone.
/// iPhone (375 px): what moved and why: the dialog's footer buttons (Cancel, Send / Sending…, Done)
/// are the sheet's toolbar buttons, since a sheet's actions live there, and the web's Close × is
/// Cancel; the reasons are the system's checkmark rows. Medium and large detents.
/// iPad and Mac: a form-sized sheet; on the Mac the reasons are a radio group and the toolbar
/// buttons sit at the sheet's bottom right.
///
/// Native touches:
/// - System Form, Picker (`.inline` / `.radioGroup`) and vertical TextField, with their own focus.
/// - `.sensoryFeedback` success or error once it's sent or failed; the result is announced.
struct ReportProblemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isRegularWidth) private var regular
    @State private var model: ReportProblemModel
    @FocusState private var noteFocused: Bool

    private static let failureID = "failure"

    init(question: Question) {
        _model = State(initialValue: ReportProblemModel(question: question))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                form
                    .formStyle(.grouped)
                    .scrollDismissesKeyboard(.interactively)
                    .motion(Motion.reveal, value: model.phase)
                    // Send sits in the toolbar, away from the form's end: bring a failure into view.
                    .onChange(of: model.phase) {
                        guard model.failure != nil else { return }
                        withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) {
                            proxy.scrollTo(Self.failureID, anchor: .bottom)
                        }
                    }
            }
            .navigationTitle("Report a problem with \(model.question.number)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
        }
        .tint(.brand)
        // A half-written report isn't lost to a stray swipe; Cancel still closes it.
        .interactiveDismissDisabled(model.phase == .sending || (!model.sent && !model.note.isEmpty))
        .sensoryFeedback(trigger: model.phase) { _, phase in
            guard case .finished(let outcome) = phase else { return nil }
            return outcome == .sent ? .success : .error
        }
        .onChange(of: model.phase) { _, phase in
            guard case .finished(let outcome) = phase else { return }
            let text = ReportProblem.failureMessage(outcome) ?? ReportProblem.sentMessage(model.question.number)
            AccessibilityNotification.Announcement(text).post()
        }
        .onChange(of: model.note) { _, note in
            let clamped = ReportProblem.clamp(note)
            if clamped != note { model.note = clamped }
        }
        // Detents apply to the compact (iPhone) sheet; iPad and Mac take the form size.
        .presentationDetents([.medium, .large])
        .presentationSizing(.form)
    }

    @ViewBuilder
    private var form: some View {
        if model.sent {
            Form {
                Text(ReportProblem.sentMessage(model.question.number))
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.ink)
                    .transition(Motion.transition(reduceMotion: reduceMotion))
            }
        } else {
            Form {
                SwiftUI.Section {
                    reasonPicker
                } header: {
                    Text("What’s wrong?")
                        .font(.inter(.semibold, size: 13, relativeTo: .subheadline))
                        .foregroundStyle(.inkStrong)
                        .textCase(nil)
                        // On the Mac the radio group carries it as its name.
                        #if os(macOS)
                        .accessibilityHidden(true)
                        #endif
                }
                SwiftUI.Section {
                    TextField("", text: $model.note, axis: .vertical)
                        .lineLimit(3...)
                        .font(.inter(.regular, size: regular ? 14 : 16, relativeTo: .body))
                        .foregroundStyle(.ink)
                        .focused($noteFocused)
                        .labelsHidden()
                        .accessibilityLabel("Note (optional)")
                        .accessibilityHint(ReportProblem.noteHint)
                } header: {
                    Text("Note \(Text("(optional)").font(.inter(.regular, size: 13, relativeTo: .subheadline)).foregroundStyle(.muted))")
                        .font(.inter(.semibold, size: 13, relativeTo: .subheadline))
                        .foregroundStyle(.inkStrong)
                        .textCase(nil)
                        .accessibilityHidden(true)
                } footer: {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(ReportProblem.noteHint)
                            .font(.inter(.regular, size: 12, relativeTo: .caption))
                            .foregroundStyle(.muted)
                            .accessibilityHidden(true)
                        if let failure = model.failure {
                            Text(failure)
                                .font(.inter(.regular, size: 13, relativeTo: .subheadline))
                                .foregroundStyle(.weak)
                                .id(Self.failureID)
                                .transition(Motion.transition(reduceMotion: reduceMotion))
                        }
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.sent {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        } else {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    noteFocused = false
                    Task { [model] in await model.submit(baseURL: GatewaySettings.baseURL) }
                } label: {
                    Text(model.phase == .sending ? "Sending…" : "Send")
                }
                .disabled(model.reason == nil || model.phase == .sending)
            }
        }
    }

    /// The web's four radios as the system's one-of choice; none is picked until one is chosen,
    /// and Send waits for it.
    private var reasonPicker: some View {
        Picker("What’s wrong?", selection: $model.reason) {
            ForEach(ReportProblem.Reason.allCases, id: \.self) { reason in
                Text(reason.label)
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.ink)
                    .tag(Optional(reason))
            }
        }
        #if os(macOS)
        .pickerStyle(.radioGroup)
        #else
        .pickerStyle(.inline)
        #endif
        .labelsHidden()
    }
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    ReportProblemSheet(question: catalog.question(number: "ACC-3")!)
        .environment(\.content, catalog)
}
