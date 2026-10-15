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
/// The web's `DialogCard` content inside a native sheet: the 16 px semibold title, "What’s wrong?"
/// (13 px semibold) over the four reasons, "Note (optional)", the three-line note box (Surface,
/// as the web's field) and its 12 px hint, then the 13 px Weak failure line; sent, "Report sent.
/// Thanks for flagging {id}." alone. The note's text is 16 px on iPhone, as the web sets fields on
/// phones, 14 px on iPad and Mac.
/// iPhone and iPad: the reasons are the system's one-of rows, an inline Picker in a plain List
/// (the system checkmark on the picked one, 44 pt rows), so the whole sheet is that List. What
/// moved and why: the dialog's footer buttons (Cancel, Send / Sending…, Done) are the sheet's
/// toolbar buttons, since a sheet's actions live there; the web's Close × is the toolbar's Cancel.
/// Mac: the reasons are the system's radio group; the toolbar buttons sit at the sheet's bottom
/// right, since a Mac sheet can't be swiped away.
///
/// Native touches:
/// - Liquid Glass system chrome: the sheet (its own background, no painted one) and its toolbar
///   as iOS 26 and macOS 26 draw them.
/// - The reasons are the system's Picker (`.inline` rows on iOS, `.radioGroup` on the Mac) with
///   the system's hover and keyboard focus.
/// - Motion through Motion.swift (`Motion.reveal`), a failure scrolled into view; `.sensoryFeedback`
///   success or error once it's sent or failed.
struct ReportProblemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isRegularWidth) private var regular
    @State private var model: ReportProblemModel
    @FocusState private var noteFocused: Bool
    /// The web's `rows={3}` at 14 px `leading-normal`, plus the box's 8 pt padding.
    @ScaledMetric(relativeTo: .body) private var noteHeight: CGFloat = 80

    private static let failureID = "failure"

    init(question: Question) {
        _model = State(initialValue: ReportProblemModel(question: question))
    }

    /// Inter at a web pixel size, scaling with Dynamic Type.
    private static func font(_ size: CGFloat, _ weight: TextStyle.Weight = .regular) -> Font {
        .custom(weight.postScriptName, size: size, relativeTo: size >= 15 ? .body : size >= 13 ? .subheadline : .caption)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                form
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
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 440, minHeight: 440, idealHeight: 480)
        #endif
        .presentationSizing(.form)
    }

    #if os(macOS)
    /// The Mac's form: the web's column in a scroll view, the reasons a radio group.
    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading
                if model.sent {
                    sentText.padding(.top, 8)
                } else {
                    legend.padding(.top, 12)
                    reasonPicker.padding(.top, 6)
                    noteField.padding(.top, 16)
                    failureText
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }
    #else
    /// iPhone and iPad: a plain List, so the reasons are the system's checkmark rows; the other
    /// rows keep the web's column, 20 pt in, with no separators or row fill.
    private var form: some View {
        List {
            Group {
                heading.padding(.top, 20)
                if model.sent {
                    sentText.padding(.top, 8)
                } else {
                    legend.padding(.top, 12).padding(.bottom, 6)
                }
            }
            .webRow()
            if !model.sent {
                // The system's rows and separators, lined up with the column.
                reasonPicker
                    .listRowInsets(.horizontal, 20)
                    .listRowBackground(Color.clear)
                Group {
                    noteField.padding(.top, 16)
                    failureText
                }
                .webRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
    #endif

    private var heading: some View {
        Text("Report a problem with \(model.question.number)")
            .font(Self.font(16, .semibold))
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var sentText: some View {
        Text(ReportProblem.sentMessage(model.question.number))
            .font(Self.font(14))
            .lineSpacing(14 * 0.625 - 3)
            .foregroundStyle(.ink)
            .fixedSize(horizontal: false, vertical: true)
            .transition(Motion.transition(reduceMotion: reduceMotion))
    }

    @ViewBuilder
    private var failureText: some View {
        if let failure = model.failure {
            Text(failure)
                .font(Self.font(13))
                .foregroundStyle(.weak)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
                .id(Self.failureID)
                .transition(Motion.transition(reduceMotion: reduceMotion))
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

    /// The web's legend. On the Mac the radio group carries it as its name, so the text is hidden
    /// there; on iPhone and iPad VoiceOver reads it as the heading over the reason rows.
    private var legend: some View {
        Text("What’s wrong?")
            .font(Self.font(13, .semibold))
            .foregroundStyle(.inkStrong)
            #if os(macOS)
            .accessibilityHidden(true)
            #else
            .accessibilityAddTraits(.isHeader)
            #endif
    }

    /// The web's four radios as the system's one-of choice; none is picked until one is chosen,
    /// and Send waits for it.
    private var reasonPicker: some View {
        Picker("What’s wrong?", selection: $model.reason) {
            ForEach(ReportProblem.Reason.allCases, id: \.self) { reason in
                Text(reason.label)
                    .font(Self.font(14))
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

    private var noteField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Note \(Text("(optional)").font(Self.font(13)).foregroundStyle(.muted))")
                .font(Self.font(13, .semibold))
                .foregroundStyle(.inkStrong)
                .accessibilityHidden(true)
            TextEditor(text: $model.note)
                .font(Self.font(regular ? 14 : 16))
                .foregroundStyle(.ink)
                .scrollContentBackground(.hidden)
                .focused($noteFocused)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .frame(minHeight: noteHeight)
                .background(.surface, in: .rect(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(noteFocused ? Color.focus : Color.controlBorder, lineWidth: noteFocused ? 2 : 1)
                }
                .accessibilityLabel("Note (optional)")
                .accessibilityHint(ReportProblem.noteHint)
            Text(ReportProblem.noteHint)
                .font(Self.font(12))
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
        }
    }
}

#if os(iOS)
private extension View {
    /// A List row in the web's column: 20 pt in, no separator, no row fill.
    func webRow() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
#endif

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    ReportProblemSheet(question: catalog.question(number: "ACC-3")!)
        .environment(\.content, catalog)
}
