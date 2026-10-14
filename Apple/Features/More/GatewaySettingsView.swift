import SwiftUI

/// More › Gateway: where the app reaches AI (the workspace gateway's address) and the optional owner
/// key it sends to that gateway's paid paths. The web reads both from the page's own origin and a
/// key set by hand in `localStorage`; natively they're set here. With no address, drills, study
/// sessions, mocks and the plan use their offline paths (X-52).
///
/// Pushed from the More tab and shown in the Mac Settings window; it has no route of its own.
struct GatewaySettingsView: View {
    @State private var model = GatewaySettingsModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Form {
            SwiftUI.Section {
                TextField("Gateway address", text: $model.address, prompt: Text("https://").foregroundStyle(Color(Token.placeholder)))
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .submitLabel(.done)
                    .onSubmit { model.save() }
                    .frame(minHeight: 44)
            } header: {
                heading("Gateway address")
            } footer: {
                footnote(model.addressProblem, otherwise: "The Wall Street Prep workspace this app sends AI requests to. Leave it empty to use the app without AI: drills score by matching key terms, and study sessions and mocks use scripted replies.")
            }
            .listRowBackground(Color(Token.surface))

            if model.hasAddress {
                SwiftUI.Section {
                    SecureField("Owner key", text: $model.key, prompt: Text("Optional").foregroundStyle(Color(Token.placeholder)))
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        #endif
                        .submitLabel(.done)
                        .onSubmit { model.save() }
                        .frame(minHeight: 44)
                } header: {
                    heading("Owner key")
                } footer: {
                    footnote(model.keyProblem, otherwise: "Kept in this device's Keychain and sent only to this gateway's AI requests, never after a redirect. Without it, the gateway's normal limits apply.")
                }
                .listRowBackground(Color(Token.surface))
                .transition(Motion.transition(reduceMotion: reduceMotion))
            }

            if model.savedOrigin != nil {
                SwiftUI.Section {
                    status
                    Button("Check connection") {
                        Task { await model.check() }
                    }
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                    .disabled(model.status == .checking)
                } header: {
                    heading("Connection")
                }
                .listRowBackground(Color(Token.surface))
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(.page)
        .navigationTitle("Gateway")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { model.save() }
                    .disabled(!model.changed)
                    .keyboardShortcut("s", modifiers: .command)
            }
        }
        .motion(Motion.disclosure, value: model.hasAddress)
        .motion(Motion.reveal, value: model.status)
        .sensoryFeedback(.success, trigger: model.saves)
        .task { await model.check() }
    }

    /// The last check's result in one line, with an icon so it never rests on color alone.
    @ViewBuilder private var status: some View {
        switch model.status {
        case .unchecked:
            EmptyView()
        case .checking:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Checking…")
                    .textStyle(.body)
                    .foregroundStyle(.muted)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        case .reached(let ai):
            line(
                ai ? "checkmark.circle" : "exclamationmark.circle",
                ai ? "Connected. AI is on." : "Connected, but AI isn't set up on this gateway.",
                ai ? .brand : .shaky)
        case .unreachable:
            line(
                "wifi.exclamationmark",
                "Couldn't reach the gateway. The app works without AI until it's back.",
                .weak)
        }
    }

    private func line(_ symbol: String, _ text: String, _ tint: Color) -> some View {
        SwiftUI.Label {
            Text(text)
                .textStyle(.body)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(tint)
        }
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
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
    private var checks = 0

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
        guard hasAddress else {
            GatewaySettings.save(nil)
            OwnerKey.remove()
            savedOrigin = nil
            savedKey = ""
            key = ""
            address = ""
            status = .unchecked
            checks += 1
            saves += 1
            return
        }
        guard let origin = GatewaySettings.origin(trimmedAddress) else {
            addressProblem = "Enter a full address that starts with http:// or https://, with no path."
            return
        }
        let key = origin == savedOrigin || trimmedKey != savedKey ? trimmedKey : ""
        if !key.isEmpty, !OwnerKey.isValid(key) {
            keyProblem = "An owner key can only use letters, numbers and standard symbols."
            return
        }
        if key.isEmpty ? !OwnerKey.remove() : !OwnerKey.save(key, for: origin) {
            keyProblem = "Couldn't save the owner key in the Keychain. Try again."
            return
        }
        GatewaySettings.save(origin)
        savedOrigin = origin
        savedKey = key
        address = origin.absoluteString
        self.key = key
        saves += 1
        Task { await check() }
    }

    /// Asks the saved gateway whether it's reachable and has AI set up. A newer check or save wins.
    func check() async {
        guard savedOrigin != nil else { return }
        checks += 1
        let current = checks
        status = .checking
        let reply: GatewayAIStatus? = await APIClient.shared.get("/api/drill/status", timeout: .seconds(5))
        guard current == checks, !Task.isCancelled else { return }
        status = reply.map { .reached(ai: $0.ai) } ?? .unreachable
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
