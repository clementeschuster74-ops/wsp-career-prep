import SwiftUI

// A native-only screen: the web has no counterpart, since it reaches the gateway at its own
// origin. iPhone: the "AI connection" row of the profile sheet (a tab root's initials), pushed in
// that sheet's navigation stack with Save in the navigation bar. iPad at full width (the sidebar,
// no tab bar): the same row of the sidebar's profile popover pushes it inside the popover's own
// stack (ProfileMenu.swift's `ProfileSections`); there it paints no background, so the system
// draws the popover. Mac: a tab of the Settings window (⌘,), with its own Save. Nothing moved from
// a web screen, so there is no 375 px reference to compare.
//
// Native touches: a grouped form of system text fields, pushed with the system back button, Save
// in the navigation bar (iOS) or ⌘S (Mac), the result read out to VoiceOver, a success haptic on
// save.

extension GatewaySettings {
    /// This build runs on the Mac, where the Settings window holds the gateway.
    static let isMac: Bool = {
        #if os(macOS)
        true
        #else
        false
        #endif
    }()

    /// Where this screen opens, as copy that sends the student to it ("set its address …"): the
    /// Mac's Settings window, the iPad sidebar's profile menu at regular width, else the profile
    /// sheet from a tab root's initials (iPhone, and an iPad in compact width, which shows the tab
    /// bar).
    static func place(regularWidth: Bool, mac: Bool = isMac) -> String {
        if mac { return "in Settings › Gateway" }
        return regularWidth ? "under Gateway in the profile menu" : "in Profile › Gateway"
    }
}

/// Profile › Gateway: where the app reaches AI (the workspace gateway's address) and the optional owner
/// key it sends to that gateway's paid paths. The web reads both from the page's own origin and a
/// key set by hand in `localStorage`; natively they're set here. With no address, drills, study
/// sessions, mocks and the plan use their offline paths (X-52).
///
/// Pushed in the iPhone profile sheet and the iPad's profile popover, and a tab of the Mac Settings
/// window; it has no route of its own.
struct GatewaySettingsView: View {
    /// Pushed in the profile sheet and in the Settings window it paints Page, as the profile's list
    /// does; in the iPad's popover it paints nothing, so the system draws the popover.
    private let paintsPage: Bool

    @State private var model = GatewaySettingsModel()
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Field { case address, key }

    init(paintsPage: Bool = true) {
        self.paintsPage = paintsPage
    }

    var body: some View {
        Form {
            SwiftUI.Section {
                TextField("Gateway address", text: $model.address, prompt: Text("https://").foregroundStyle(Color(Token.placeholder)))
                    .labelsHidden()
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .submitLabel(.done)
                    .focused($focus, equals: .address)
                    .onSubmit(save)
                    .frame(minHeight: 44)
            } header: {
                heading("Gateway address")
            } footer: {
                footnote(model.addressProblem, otherwise: "The Wall Street Prep workspace this app sends AI requests to. Leave it empty to use the app without AI: drills score by matching key terms, mocks use scripted replies, and study sessions show that the Coach is not connected.")
            }
            .listRowBackground(Color(Token.surface))

            if model.hasAddress {
                SwiftUI.Section {
                    SecureField("Owner key", text: $model.key, prompt: Text("Optional").foregroundStyle(Color(Token.placeholder)))
                        .labelsHidden()
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .submitLabel(.done)
                        .focused($focus, equals: .key)
                        .onSubmit(save)
                        .frame(minHeight: 44)
                } header: {
                    heading("Owner key")
                } footer: {
                    footnote(model.keyProblem, otherwise: "Kept in this device's Keychain and sent only to this gateway's AI requests, never after a redirect. Without it, the gateway's normal limits apply.")
                }
                .listRowBackground(Color(Token.surface))
                .transition(Motion.transition(reduceMotion: reduceMotion))
            }

            #if os(macOS)
            // The Settings window has no navigation bar for the toolbar's Save.
            SwiftUI.Section {
                Button("Save", action: save)
                    .pillButton(.primary)
                    .disabled(!model.changed)
                    .keyboardShortcut("s", modifiers: .command)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .listRowBackground(Color(Token.page))
            #endif

            if model.savedOrigin != nil {
                SwiftUI.Section {
                    status
                    Button {
                        model.recheck()
                    } label: {
                        SwiftUI.Label {
                            Text("Check connection")
                                .textStyle(.body)
                                .foregroundStyle(.ink)
                        } icon: {
                            Image(systemName: "arrow.clockwise")
                                .foregroundStyle(.iconMuted)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .disabled(model.status == .checking)
                } header: {
                    heading("Connection")
                }
                .listRowBackground(Color(Token.surface))
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(paintsPage ? Color.page : .clear)
        .navigationTitle("Gateway")
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .disabled(!model.changed)
                    .keyboardShortcut("s", modifiers: .command)
            }
        }
        #endif
        .motion(Motion.disclosure, value: model.hasAddress)
        .motion(Motion.reveal, value: model.status)
        .sensoryFeedback(.success, trigger: model.saves)
        .onChange(of: model.status) { _, status in
            if let result = Self.result(status) { AccessibilityNotification.Announcement(result.text).post() }
        }
        // One check at a time: a new request (or leaving the screen) cancels the one before.
        .task(id: model.checkRequest) { await model.check() }
    }

    /// Saves, then moves focus to the field whose problem stopped the save and reads it out.
    private func save() {
        model.save()
        if let problem = model.addressProblem {
            focus = .address
            AccessibilityNotification.Announcement(problem).post()
        } else if let problem = model.keyProblem {
            focus = .key
            AccessibilityNotification.Announcement(problem).post()
        }
    }

    /// The last check's result in one line, with an icon so it never rests on color alone.
    @ViewBuilder private var status: some View {
        if model.status == .checking {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Checking…")
                    .textStyle(.body)
                    .foregroundStyle(.muted)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        } else if let result = Self.result(model.status) {
            SwiftUI.Label {
                Text(result.text)
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: result.symbol)
                    .foregroundStyle(result.tint)
            }
            .frame(minHeight: 44, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    /// A finished check's icon, line and tint; nil before one finishes.
    private static func result(_ status: GatewaySettingsModel.Status) -> (symbol: String, text: String, tint: Color)? {
        switch status {
        case .unchecked, .checking: nil
        case .reached(ai: true): ("checkmark.circle", "Connected. AI is on.", Color.brand)
        case .reached(ai: false): ("exclamationmark.circle", "Connected, but AI isn't set up on this gateway.", Color.shaky)
        case .unreachable: ("wifi.exclamationmark", "Couldn't reach the gateway. The app works without AI until it's back.", Color.weak)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .textStyle(.label)
            .foregroundStyle(.inkStrong)
            .textCase(nil)
    }

    /// The section's explanation, or the problem that stopped a save in its place.
    @ViewBuilder private func footnote(_ problem: String?, otherwise text: String) -> some View {
        if let problem {
            SwiftUI.Label {
                Text(problem)
                    .textStyle(.label)
                    .foregroundStyle(.weak)
            } icon: {
                Image(systemName: "exclamationmark.circle")
                    .foregroundStyle(.weak)
            }
        } else {
            Text(text)
                .textStyle(.label)
                .foregroundStyle(.muted)
        }
    }
}

/// The address and key being edited, what's saved, and the last connection check.
@MainActor @Observable final class GatewaySettingsModel {
    enum Status: Equatable {
        case unchecked, checking, reached(ai: Bool), unreachable
    }

    var address: String
    var key: String
    private(set) var savedOrigin: URL?
    private var savedKey: String
    private(set) var addressProblem: String?
    private(set) var keyProblem: String?
    private(set) var status = Status.unchecked
    /// Counts successful saves, for the success haptic.
    private(set) var saves = 0
    /// Bumped to ask for a new connection check; the view runs it with `.task(id:)`.
    private(set) var checkRequest = 0

    init() {
        let origin = GatewaySettings.baseURL
        let key = origin.flatMap { OwnerKey.read(for: $0) } ?? ""
        savedOrigin = origin
        savedKey = key
        address = origin?.absoluteString ?? ""
        self.key = key
    }

    private var trimmedAddress: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var hasAddress: Bool { !trimmedAddress.isEmpty }

    var changed: Bool {
        trimmedAddress != (savedOrigin?.absoluteString ?? "") || (hasAddress && trimmedKey != savedKey)
    }

    /// Saves the address and key. An empty address turns AI off and deletes the key; an empty key
    /// deletes it. A key left as it was doesn't follow the address to a different gateway, so it's
    /// never sent somewhere it wasn't entered for. Nothing is saved while either is invalid.
    func save() {
        addressProblem = nil
        keyProblem = nil
        guard changed else { return }
        guard hasAddress else {
            GatewaySettings.save(nil)
            OwnerKey.remove()
            savedOrigin = nil
            savedKey = ""
            key = ""
            address = ""
            status = .unchecked
            checkRequest += 1
            saves += 1
            return
        }
        guard let origin = GatewaySettings.origin(trimmedAddress) else {
            addressProblem = "Enter a full address that starts with https://, with no path. http:// works only for localhost, 127.0.0.1 or ::1."
            return
        }
        let key = origin == savedOrigin || trimmedKey != savedKey ? trimmedKey : ""
        if !key.isEmpty, !OwnerKey.isValid(key) {
            keyProblem = "An owner key can only use letters, numbers and standard symbols."
            return
        }
        if key.isEmpty ? !OwnerKey.remove() : !OwnerKey.save(key, for: origin) {
            // The saved key and address stay as they were.
            keyProblem = "Couldn't save the owner key in the Keychain. Try again."
            return
        }
        GatewaySettings.save(origin)
        savedOrigin = origin
        savedKey = key
        address = origin.absoluteString
        self.key = key
        saves += 1
        checkRequest += 1
    }

    func recheck() { checkRequest += 1 }

    /// Asks the saved gateway whether it's reachable and has AI set up. Run by the view's
    /// `.task(id: checkRequest)`, so a newer check, a save or leaving the screen cancels it and a
    /// cancelled check changes nothing.
    func check() async {
        guard savedOrigin != nil else { return }
        status = .checking
        let reply: GatewayAIStatus? = await APIClient.shared.get("/api/drill/status", timeout: .seconds(5))
        guard !Task.isCancelled else { return }
        status = reply.map { Status.reached(ai: $0.ai) } ?? .unreachable
    }
}

/// `/api/drill/status`: whether the gateway has an AI key set up.
private struct GatewayAIStatus: Decodable, Sendable {
    var ai: Bool
}

#Preview("Gateway") {
    NavigationStack {
        GatewaySettingsView()
    }
}
