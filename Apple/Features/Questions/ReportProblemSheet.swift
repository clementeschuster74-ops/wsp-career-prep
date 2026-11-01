import SwiftUI

/// "Report a problem" on a bank question and "Send feedback" about the app
/// (src/components/questions/ReportProblem.tsx). Both go to the gateway's `/api/reports`, which keeps
/// every report for the owner (resume-builder/reports.py), in the Coach's protocol-v1 shape; the
/// reasons are the gateway's (reportReasons.ts). Only the service's own "accepted" (or "already have
/// it") counts as sent; anything else is a failure, never a quiet success.
enum ReportProblem {
    /// What a report is about: a bank question (by its number), or the app at the screen the
    /// student was on (its path, as `screenPath` writes it).
    enum Target: Equatable, Sendable {
        case question(String)
        case app(path: String)
    }

    enum Reason: String, Codable, CaseIterable, Sendable {
        case incorrect, unclear, typo, classification, bug, confusing, suggestion, other

        var label: String {
            switch self {
            case .incorrect: "Incorrect answer"
            case .unclear: "Unclear wording or explanation"
            case .typo: "Typo or broken formatting"
            case .classification: "Wrong topic or difficulty"
            case .bug: "Something’s broken"
            case .confusing: "Something’s confusing"
            case .suggestion: "A suggestion"
            case .other: "Something else"
            }
        }

        /// The reasons the gateway accepts for a question, and for the app (`reportReasons.ts`).
        static let question: [Reason] = [.incorrect, .unclear, .typo, .classification, .other]
        static let app: [Reason] = [.bug, .confusing, .suggestion, .other]
    }

    enum Outcome: String, Sendable {
        case sent, unavailable, rateLimited = "rate-limited", rejected, network
    }

    static let MAX_NOTE = 1000
    static let ENDPOINT = "/api/reports"
    static let PSEUDONYM_KEY = "wsp-report-pseudonym"
    /// The web's `AbortSignal.timeout(15_000)`: a 15 s deadline on the whole exchange.
    static let deadline: Duration = .seconds(15)

    static let noteHint = "Up to \(MAX_NOTE) characters. Leave out names and anything confidential."

    /// The service's answer, as the web reads it: `status` when it's a string, else nothing.
    private struct Reply: Decodable {
        let status: String?
    }

    struct Payload: Encodable, Sendable {
        struct Report: Encodable, Sendable {
            let clientSubmissionId: String
            let targetType: String
            let targetId: String
            /// A question's report names the catalog it was read from; the app's has none.
            let reportCatalogVersion: String?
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

    /// A lowercase UUID, as `crypto.randomUUID()` writes it.
    static func newID() -> String { UUID().uuidString.lowercased() }

    /// A random ID for this install, kept for good, so the service can tell repeat reports apart
    /// without knowing who sent them.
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

    /// A note the gateway accepts: it refuses control characters other than tab and newline.
    static func cleaned(_ note: String) -> String {
        String(String.UnicodeScalarView(note.unicodeScalars.filter {
            $0 == "\t" || $0 == "\n" || $0.properties.generalCategory != .control
        }))
    }

    /// The screen's address for "Send feedback", in the form the gateway accepts
    /// (`^/[A-Za-z0-9/._%-]{0,199}$`): what the student was looking at, as the web's `location.pathname`
    /// (the addresses of src/lib/routes.ts: /sessions, /mock-interviews and /ask are the Coach's screens;
    /// a list tab or study set is /questions, as the web keeps those in the query).
    static func screenPath(page: Page, route: Route?) -> String {
        let path: String
        switch route {
        case .question(let number, _, _)?: path = "/questions/\(number)"
        case .studySet?: path = "/questions"
        case .placementTest?: path = "/home/test"
        case .yourPath?: path = "/path"
        case .achievements?: path = "/home/achievements"
        case .chat?: path = "/ask"
        case .studyLibrary?: path = "/sessions"
        case .studySession(let lesson, _, _, _, _)?: path = "/sessions/\(lesson)"
        case .mockHome?: path = "/mock-interviews"
        case .mockSetup?: path = "/mock-interviews/new"
        case .mock(let id)?: path = "/mock-interviews/\(id)"
        case nil:
            switch page {
            case .progress: path = "/home"
            case .path: path = "/path"
            case .questions: path = "/questions"
            case .coach: path = "/coach"
            case .resume: path = "/resume-builder"
            case .networking: path = "/networking"
            case .applications: path = "/applications"
            case .books: path = "/books"
            }
        }
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789/._%-")
        return String(path.filter { allowed.contains($0) }.prefix(200))
    }

    /// The request body for one report.
    static func payload(
        target: Target,
        reason: Reason,
        details: String,
        id: String,
        pseudonym: String,
        catalogVersion: String?,
        now: Date = .now
    ) -> Payload {
        let (type, targetId, version): (String, String, String?) = switch target {
        case .question(let number): ("question", number, catalogVersion)
        case .app(let path): ("app", path, nil)
        }
        return Payload(report: Payload.Report(
            clientSubmissionId: id,
            targetType: type,
            targetId: targetId,
            reportCatalogVersion: version,
            reason: reason,
            details: details,
            clientCreatedAt: now.ISO8601Format(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
            deliveryPseudonym: pseudonym
        ))
    }

    /// Sends one report (its `Idempotency-Key` is its submission id) and says how it went.
    static func send(_ payload: Payload, via client: APIClient = .shared) async -> Outcome {
        guard let body = try? JSONEncoder().encode(payload) else { return .rejected }
        guard let reply = await client.send(
            ENDPOINT, method: "POST", body: body,
            headers: ["Accept": "application/json", "Idempotency-Key": payload.report.clientSubmissionId],
            timeout: deadline
        ) else { return .network }
        return outcome(status: reply.status, body: reply.data)
    }

    static func outcome(status code: Int, body: Data) -> Outcome {
        let status = (try? JSONDecoder().decode(Reply.self, from: body))?.status
        if (code == 201 && status == "accepted") || (code == 409 && status == "duplicate") { return .sent }
        if code == 429 { return .rateLimited }
        if code == 400 || code == 422 { return .rejected }
        // Not set up here (503), no gateway in front (404), or the service is down
        return .unavailable
    }

    static func sentMessage(_ target: Target) -> String {
        switch target {
        case .question(let number): "Report sent. Thanks for flagging \(number)."
        case .app: "Feedback sent. Thanks for letting us know."
        }
    }

    /// `Couldn’t send the report. ` and the web's `FAILED` line; nil when it went.
    static func failureMessage(_ outcome: Outcome) -> String? {
        let reason: String? = switch outcome {
        case .sent: nil
        case .unavailable: "Reporting isn’t available here right now. Try again later."
        case .rateLimited: "Too many reports from this device for now. Try again later."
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

    let target: ReportProblem.Target
    var reason: ReportProblem.Reason?
    var note = ""
    private(set) var phase = Phase.idle

    /// One ID per report as written, so a retry of the same report isn't counted twice.
    @ObservationIgnored private var submission: (key: String, id: String)?
    private let client: APIClient
    private let defaults: UserDefaults
    private let catalogVersion: @Sendable () async -> String?

    init(
        target: ReportProblem.Target,
        client: APIClient = .shared,
        defaults: UserDefaults = StoreFiles.defaults,
        catalogVersion: @escaping @Sendable () async -> String? = { await CatalogVersion.shared.current() }
    ) {
        self.target = target
        self.client = client
        self.defaults = defaults
        self.catalogVersion = catalogVersion
    }

    var isQuestion: Bool {
        if case .question = target { true } else { false }
    }

    var reasons: [ReportProblem.Reason] { isQuestion ? ReportProblem.Reason.question : ReportProblem.Reason.app }

    var title: String {
        if case .question(let number) = target { "Report a problem with \(number)" } else { "Send feedback" }
    }

    /// The note field's label: optional for a question, needed for the app.
    var noteLabel: String { isQuestion ? "Note (optional)" : "Your feedback" }

    var sent: Bool { phase == .finished(.sent) }

    var failure: String? {
        guard case .finished(let outcome) = phase else { return nil }
        return ReportProblem.failureMessage(outcome)
    }

    /// A reason is chosen, the app's feedback has words, and no send is under way.
    var canSend: Bool {
        reason != nil && phase != .sending && (isQuestion || !Utils.trim(note).isEmpty)
    }

    /// Send, unless it can't be sent yet. The form stays filled on failure.
    func submit() async {
        guard canSend, let reason else { return }
        let key = "\(reason.rawValue)\n\(note)"
        let id: String
        if let submission, submission.key == key {
            id = submission.id
        } else {
            id = ReportProblem.newID()
            submission = (key, id)
        }
        phase = .sending
        let version = isQuestion ? await catalogVersion() : nil
        let report = ReportProblem.payload(
            target: target,
            reason: reason,
            details: ReportProblem.cleaned(Utils.trim(note)),
            id: id,
            pseudonym: ReportProblem.pseudonym(defaults),
            catalogVersion: version
        )
        phase = .finished(await ReportProblem.send(report, via: client))
    }
}

/// A small sheet: what's wrong, a note (optional for a question, needed for the app), Send. It says
/// plainly whether the report went. Present it for a bank question (`init(question:)`, not the
/// student's own) or from the profile menu's Send feedback (`init(feedbackFrom:)`); it closes itself
/// with Cancel or Done.
///
/// The web's `DialogCard` as a system Form sheet: the title is the inline navigation title, then a
/// "What’s wrong?" section of the reasons, a "Note (optional)" ("Your feedback") section with the
/// three-line note, its hint and the Weak failure line in the footer; sent, "Report sent. Thanks for
/// flagging {id}." ("Feedback sent. Thanks for letting us know.") alone.
/// iPhone (375 px): what moved and why: the dialog's footer buttons (Cancel, Send / Sending…, Done)
/// are the sheet's toolbar buttons, since a sheet's actions live there, and the web's Close × is
/// Cancel; the reasons are rows, the chosen one bold Prep Cyan on Brand Soft. Medium and large detents.
/// iPad and Mac: a form-sized sheet; on the Mac the reasons are a radio group and the toolbar
/// buttons sit at the sheet's bottom right.
///
/// Native touches:
/// - System Form, the Mac's radio-group Picker and vertical TextField, with their own focus.
/// - `.sensoryFeedback` success or error once it's sent or failed; the result is announced.
struct ReportProblemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isRegularWidth) private var regular
    @State private var model: ReportProblemModel
    @FocusState private var noteFocused: Bool

    private static let failureID = "failure"

    init(question: Question) {
        _model = State(initialValue: ReportProblemModel(target: .question(question.number)))
    }

    /// Send feedback about the app, from the screen at `path` (`ReportProblem.screenPath`).
    init(feedbackFrom path: String) {
        _model = State(initialValue: ReportProblemModel(target: .app(path: path)))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                form
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    .background(.page)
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
            .navigationTitle(model.isQuestion ? "" : model.title)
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
            let text = ReportProblem.failureMessage(outcome) ?? ReportProblem.sentMessage(model.target)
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

    /// "Report a problem with ACC-1" is cut to "Report a problem wi…" as an inline title between Cancel
    /// and Send on a phone, so a question's title heads the form instead, where it wraps as the web's
    /// dialog title does. The app's "Send feedback" fits the bar.
    @ViewBuilder
    private var heading: some View {
        if model.isQuestion {
            Text(model.title)
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
        }
    }

    @ViewBuilder
    private var form: some View {
        if model.sent {
            Form {
                heading
                Text(ReportProblem.sentMessage(model.target))
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .transition(Motion.transition(reduceMotion: reduceMotion))
            }
        } else {
            Form {
                heading
                SwiftUI.Section {
                    reasonPicker
                } header: {
                    Text("What’s wrong?")
                        .textStyle(.title)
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
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                        .focused($noteFocused)
                        .labelsHidden()
                        .accessibilityLabel(model.noteLabel)
                        .accessibilityHint(ReportProblem.noteHint)
                } header: {
                    noteHeader
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                        .textCase(nil)
                        .accessibilityHidden(true)
                } footer: {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(ReportProblem.noteHint)
                            .textStyle(.callout)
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
            SheetClose(label: "Close") { dismiss() }
        } else {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    noteFocused = false
                    Task { [model] in await model.submit() }
                } label: {
                    Text(model.phase == .sending ? "Sending…" : "Send")
                }
                .disabled(!model.canSend)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    /// "Note (optional)" for a question, "Your feedback" for the app.
    private var noteHeader: Text {
        model.isQuestion
            ? Text("Note \(Text("(optional)").font(.inter(.regular, size: 13, relativeTo: .subheadline)).foregroundStyle(.muted))")
            : Text("Your feedback")
    }

    /// The web's radios; none is picked until one is chosen, and Send waits for it. The Mac's are
    /// its radio group; elsewhere each reason is a row, the chosen one bold Prep Cyan on Brand Soft
    /// with no check (the app's chosen-option style, as FilterControls' rows).
    @ViewBuilder
    private var reasonPicker: some View {
        #if os(macOS)
        Picker("What’s wrong?", selection: $model.reason) {
            ForEach(model.reasons, id: \.self) { reason in
                Text(reason.label)
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .tag(Optional(reason))
            }
        }
        .pickerStyle(.radioGroup)
        .labelsHidden()
        #else
        ForEach(model.reasons, id: \.self) { reason in
            let on = model.reason == reason
            Button { model.reason = reason } label: {
                Text(reason.label)
                    .textStyle(.body)
                    .fontWeight(on ? .bold : .regular)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(on ? Color.brand : .ink)
            .listRowBackground(on ? Color.brandSoft : nil)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        #endif
    }
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    ReportProblemSheet(question: catalog.question(number: "ACC-3")!)
        .environment(\.content, catalog)
}
