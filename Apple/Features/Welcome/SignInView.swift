import SwiftUI

// Mock sign-in: no server. Any valid-looking email and a password of at least six characters
// stays signed in on this device until Sign out; only the email is saved.
enum SignIn {
    static let emailKey = "mock-signed-in-email"

    static func validEmail(_ email: String) -> Bool {
        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.range(of: #"^[^\s@]+@[^\s@.]+(?:\.[^\s@.]+)+$"#, options: .regularExpression) != nil
    }

    static func validPassword(_ password: String) -> Bool { password.count >= 6 }
}

struct BrandSplash: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.page.ignoresSafeArea()
            Logo(height: 32)
                .opacity(shown ? 1 : 0)
                .scaleEffect(shown || reduceMotion ? 1 : 0.92)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .onAppear {
            withAnimation(reduceMotion ? Motion.crossfade : Motion.reveal) { shown = true }
        }
    }
}

struct SignInView: View {
    @AppStorage(SignIn.emailKey) private var signedInEmail = ""
    @State private var email = ""
    @State private var password = ""
    @State private var creating = false
    @State private var submitted = false
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Field { case email, password }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: Space.loose) {
                // Decorative; it steps aside while typing so the fields and errors stay in view.
                if focus == nil {
                    Image("path-your-story")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 220, maxHeight: 150)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(creating ? "Create your account" : "Sign in")
                        .textStyle(.display)
                        .foregroundStyle(.inkStrong)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(creating ? "Your progress is saved on this device." : "Sign in to pick up your interview preparation.")
                        .textStyle(.body)
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: Space.base) {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("Email").textStyle(.title).foregroundStyle(.inkStrong)
                        TextField("Email", text: $email, prompt: Text("name@example.com"))
                            #if os(iOS)
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                            .submitLabel(.next)
                            .focused($focus, equals: .email)
                            .onSubmit { focus = .password }
                            .modifier(SignInFieldStyle(active: focus == .email))
                        if submitted && !SignIn.validEmail(email) {
                            error("Enter a valid email address.")
                        }
                    }
                    .id(Field.email)
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("Password").textStyle(.title).foregroundStyle(.inkStrong)
                        SecureField("Password", text: $password, prompt: Text("At least 6 characters"))
                            #if os(iOS)
                            .textContentType(creating ? .newPassword : .password)
                            #endif
                            .submitLabel(.go)
                            .focused($focus, equals: .password)
                            .onSubmit(submit)
                            .modifier(SignInFieldStyle(active: focus == .password))
                        if submitted && !SignIn.validPassword(password) {
                            error("Enter a password of at least 6 characters.")
                        }
                    }
                    .id(Field.password)
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.loose)
            .animation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion), value: focus == nil)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // Keep the field being typed in above the keyboard and the pinned button.
        .onChange(of: focus) { _, field in
            guard let field else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) { proxy.scrollTo(field, anchor: .bottom) }
            }
        }
        }
        .background(Color.page.ignoresSafeArea())
        .safeAreaBar(edge: .top, spacing: 0) {
            Logo(height: 21.5)
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.base)
                .frame(maxWidth: .infinity)
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: Space.tight) {
                Button(action: submit) {
                    Text(creating ? "Create account" : "Sign in").frame(maxWidth: .infinity)
                }
                .buttonStyle(ChunkyButtonStyle(height: 52))
                Button {
                    creating.toggle()
                    submitted = false
                } label: {
                    Text(creating ? "Back to sign in" : "Create an account")
                }
                .pillButton(.tertiary)
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.base)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background(.page)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func error(_ message: String) -> some View {
        Text(message)
            .textStyle(.body)
            .foregroundStyle(.weak)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func submit() {
        submitted = true
        let emailOK = SignIn.validEmail(email), passwordOK = SignIn.validPassword(password)
        guard emailOK, passwordOK else {
            // Send the student, and VoiceOver, to the first field to fix.
            focus = emailOK ? .password : .email
            AccessibilityNotification.Announcement(
                emailOK ? "Enter a password of at least 6 characters." : "Enter a valid email address."
            ).post()
            return
        }
        signedInEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        password = ""
    }
}

private struct SignInFieldStyle: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Corner.tile, style: .continuous)
        content
            .textStyle(.body)
            .foregroundStyle(.inkStrong)
            .tint(.brand)
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(Color.surface, in: shape)
            .overlay(shape.strokeBorder(active ? Color.brand : .controlBorder, lineWidth: active ? 2 : 1))
    }
}
