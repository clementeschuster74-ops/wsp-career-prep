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

/// Profile › Gateway: where the app reaches AI and voice (the workspace gateway's address, the
/// Wall Street Prep gateway the website uses unless it's changed here), the optional sign-in
/// (username and password) a closed gateway asks for, and the optional owner key it sends to that
/// gateway's paid paths. The web reads all of it from the page's own origin and a key set by hand in
/// `localStorage`; natively they're set here.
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

    private enum Field { case address, username, password, key }

    init(paintsPage: Bool = true) {
        self.paintsPage = paintsPage
    }

    var body: some View {
        Form {
            SwiftUI.Section {
                // A long address wraps onto a second line rather than being cut; Return still saves.
                TextField("Gateway address", text: $model.address, prompt: Text("https://").foregroundStyle(Color(Token.placeholder)), axis: .vertical)
                    .labelsHidden()
                    .lineLimit(1...5)
                    .onChange(of: model.address) { _, now in
                        guard now.contains(where: \.isNewline) else { return }
                        model.address = now.filter { !$0.isNewline }
                        save()
                    }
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
                if model.isCustom {
                    Button("Use the Wall Street Prep gateway", action: model.useDefault)
                        .textStyle(.body)
                        .foregroundStyle(.brand)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .buttonStyle(.borderless)
                }
            } header: {
                heading("Gateway address")
            } footer: {
                footnote(model.addressProblem, otherwise: "The Wall Street Prep workspace this app sends AI and voice requests to. It starts on the one the website uses; change it only to use a workspace of your own. If it can't be reached, drills score by matching key terms, mocks use scripted replies, and study sessions show that the Coach is not connected.")
            }
            .listRowBackground(Color(Token.surface))

            SwiftUI.Section {
                TextField("Username", text: $model.username, prompt: Text("Username").foregroundStyle(Color(Token.placeholder)))
                    .labelsHidden()
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    #endif
                    .submitLabel(.next)
                    .focused($focus, equals: .username)
                    .onSubmit { focus = .password }
                    .frame(minHeight: 44)
                SecureField("Password", text: $model.password, prompt: Text("Password").foregroundStyle(Color(Token.placeholder)))
                    .labelsHidden()
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textContentType(.password)
                    .textInputAutocapitalization(.never)
                    #endif
                    .submitLabel(.done)
                    .focused($focus, equals: .password)
                    .onSubmit(save)
                    .frame(minHeight: 44)
            } header: {
                heading("Gateway account")
            } footer: {
                footnote(model.loginProblem, otherwise: "Only for a gateway that asks for one. Kept in this device's Keychain and sent only to this gateway, never after a redirect. Clear both fields to remove it.")
            }
            .listRowBackground(Color(Token.surface))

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
                        Image(icon: "lucide.refresh-cw")
                            .foregroundStyle(.muted)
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
        .formStyle(.grouped)
        #if os(iOS)
        .listSectionSpacing(Space.loose)
        #endif
        .scrollContentBackground(.hidden)
        .background(paintsPage ? Color.page : .clear)
        .navigationTitle("Gateway")
        #if os(iOS)
        // The pushed page's title is Title 1 at the gutter under the bar (Figma 97), not the
        // bar's centred one; its back button and Save stay the system's.
        .toolbar(removing: .title)
        .safeAreaInset(edge: .top, spacing: 0) {
            SheetHeader("Gateway", top: 0)
                .background(paintsPage ? Color.page : .clear)
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .disabled(!model.changed)
                    .keyboardShortcut("s", modifiers: .command)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        #endif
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
        } else if let problem = model.loginProblem {
            focus = .username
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
    static func result(_ status: GatewaySettingsModel.Status) -> (symbol: String, text: String, tint: Color)? {
        switch status {
        case .unchecked, .checking: nil
        case .reached(ai: true, voice: true): ("checkmark.circle", "Connected. AI and voice are on.", Color.brand)
        case .reached(ai: true, voice: false): ("exclamationmark.circle", "Connected. AI is on, but voice isn't set up on this gateway, so this device's own voice is used.", Color.shaky)
        case .reached(ai: false, _): ("exclamationmark.circle", "Connected, but AI isn't set up on this gateway.", Color.shaky)
        case .signInRequired: ("lock", "This gateway needs a sign-in. Enter its username and password above, then save.", Color.weak)
        case .unreachable: ("wifi.exclamationmark", "Couldn't reach the gateway. The app works without AI until it's back.", Color.weak)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .textStyle(.title)
            .foregroundStyle(.inkStrong)
            .textCase(nil)
            // The grouped list insets its headers 16 pt past its cards: back to the card's edge.
            .padding(.leading, -Space.base)
    }

    /// The section's explanation, or the problem that stopped a save in its place.
    @ViewBuilder private func footnote(_ problem: String?, otherwise text: String) -> some View {
        if let problem {
            SwiftUI.Label {
                Text(problem)
                    .textStyle(.callout)
                    .foregroundStyle(.weak)
            } icon: {
                Image(icon: "lucide.circle-alert")
                    .foregroundStyle(.weak)
            }
        } else {
            Text(text)
                .textStyle(.callout)
                .foregroundStyle(.muted)
        }
    }
}

/// The address, sign-in and key being edited, what's saved, and the last connection check.
@MainActor @Observable final class GatewaySettingsModel {
    enum Status: Equatable {
        case unchecked, checking, reached(ai: Bool, voice: Bool), signInRequired, unreachable
    }

    var address: String
    var username: String
    var password: String
    var key: String
    /// The gateway in use: the saved address, else the default.
    private(set) var origin: URL
    private var savedLogin: (username: String, password: String)
    private var savedKey: String
    private(set) var addressProblem: String?
    private(set) var loginProblem: String?
    private(set) var keyProblem: String?
    private(set) var status = Status.unchecked
    /// Counts successful saves, for the success haptic.
    private(set) var saves = 0
    /// Bumped to ask for a new connection check; the view runs it with `.task(id:)`.
    private(set) var checkRequest = 0

    private let defaults: UserDefaults
    private let client: APIClient

    init(defaults: UserDefaults = StoreFiles.defaults, client: APIClient = .shared) {
        self.defaults = defaults
        self.client = client
        let origin = GatewaySettings.savedOrigin(in: defaults) ?? GatewaySettings.defaultOrigin
        let login = GatewayLogin.read(for: origin) ?? ("", "")
        let key = OwnerKey.read(for: origin) ?? ""
        self.origin = origin
        savedLogin = login
        savedKey = key
        address = origin.absoluteString
        username = login.username
        password = login.password
        self.key = key
    }

    private var trimmedAddress: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedUsername: String { username.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The gateway in use isn't the default one.
    var isCustom: Bool { origin != GatewaySettings.defaultOrigin }

    var changed: Bool {
        trimmedAddress != origin.absoluteString || trimmedKey != savedKey
            || trimmedUsername != savedLogin.username || password != savedLogin.password
    }

    /// Goes back to the Wall Street Prep gateway at once; its own key and sign-in come with it.
    func useDefault() {
        address = GatewaySettings.defaultOrigin.absoluteString
        save()
    }

    /// Saves the address, sign-in and key. An empty address means the default gateway. A sign-in or
    /// key left as it was doesn't follow the address to a different gateway, so it's never sent
    /// somewhere it wasn't entered for. An empty key, or both sign-in fields empty, deletes it.
    /// Nothing is saved while any of it is invalid.
    func save() {
        addressProblem = nil
        loginProblem = nil
        keyProblem = nil
        guard changed else { return }
        let target: URL
        if trimmedAddress.isEmpty {
            target = GatewaySettings.defaultOrigin
        } else if let parsed = GatewaySettings.origin(trimmedAddress) {
            target = parsed
        } else {
            addressProblem = "Enter a full address that starts with https://, with no path. http:// works only for localhost, 127.0.0.1 or ::1."
            return
        }
        let same = target == origin
        let key = same || trimmedKey != savedKey ? trimmedKey : ""
        let login = same || (trimmedUsername, password) != (savedLogin.username, savedLogin.password)
            ? (trimmedUsername, password) : ("", "")
        if !key.isEmpty, !OwnerKey.isValid(key) {
            keyProblem = "An owner key can only use letters, numbers and standard symbols."
            return
        }
        let hasLogin = !(login.0.isEmpty && login.1.isEmpty)
        if hasLogin, !GatewayLogin.isValid(username: login.0, password: login.1) {
            loginProblem = "Enter both a username and a password. A username can't contain a colon."
            return
        }
        if hasLogin ? !GatewayLogin.save(username: login.0, password: login.1, for: target) : !GatewayLogin.remove() {
            loginProblem = "Couldn't save the sign-in in the Keychain. Try again."
            return
        }
        if key.isEmpty ? !OwnerKey.remove() : !OwnerKey.save(key, for: target) {
            // The saved key and address stay as they were.
            keyProblem = "Couldn't save the owner key in the Keychain. Try again."
            return
        }
        GatewaySettings.save(target, in: defaults)
        origin = target
        savedLogin = login
        savedKey = key
        address = target.absoluteString
        username = login.0
        password = login.1
        self.key = key
        saves += 1
        checkRequest += 1
    }

    func recheck() { checkRequest += 1 }

    /// Asks the saved gateway whether it's reachable, whether it needs a sign-in, and whether it has
    /// AI and voice set up. Run by the view's `.task(id: checkRequest)`, so a newer check, a save or
    /// leaving the screen cancels it and a cancelled check changes nothing.
    func check() async {
        status = .checking
        async let ai = client.send("/api/drill/status", method: "GET", body: nil, timeout: .seconds(5))
        async let voice = client.send("/api/voice/status", method: "GET", body: nil, timeout: .seconds(5))
        let (drill, speech) = await (ai, voice)
        guard !Task.isCancelled else { return }
        status = Self.status(ai: drill, voice: speech)
    }

    /// The check's result from the two status replies. A 401 (`AUTH_REQUIRED`) on either is the
    /// gateway asking for a sign-in.
    nonisolated static func status(ai: APIClient.Response?, voice: APIClient.Response?) -> Status {
        if ai?.status == 401 || voice?.status == 401 { return .signInRequired }
        guard let ai, (200..<300).contains(ai.status),
              let reply = try? JSONDecoder().decode(AIStatus.self, from: ai.data)
        else { return .unreachable }
        let speaks = voice.flatMap { (200..<300).contains($0.status) ? try? JSONDecoder().decode(VoiceStatus.self, from: $0.data) : nil }
        return .reached(ai: reply.ai, voice: speaks?.voice ?? false)
    }

    private struct AIStatus: Decodable, Sendable { var ai: Bool }
    private struct VoiceStatus: Decodable, Sendable { var voice: Bool }
}

#Preview("Gateway") {
    NavigationStack {
        GatewaySettingsView()
    }
}
