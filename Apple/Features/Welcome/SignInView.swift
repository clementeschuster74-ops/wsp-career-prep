import SwiftUI

// Mock log-in: no server and no checks. Log in always lets the student in, and they stay
// in on this device until Sign out. Only the email (if typed) is kept, to show in the profile.
enum SignIn {
    static let signedInKey = "mock-signed-in"
    static let emailKey = "mock-signed-in-email"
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

/// The welcome's art (Welcome.tsx `.login-art`): the student before the bank, the logo over the
/// art's empty side, as a rounded banner at the top of the log-in and the setup steps.
struct WelcomeBanner: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Corner.card, style: .continuous)
        Color(red: 0.039, green: 0.141, blue: 0.267)
            .overlay(alignment: .leading) {
                Image("login-hero").resizable().scaledToFill().accessibilityHidden(true)
            }
            .overlay {
                LinearGradient(
                    stops: [.init(color: .clear, location: 0.45), .init(color: Color(red: 0.024, green: 0.071, blue: 0.157).opacity(0.55), location: 1)],
                    startPoint: .leading, endPoint: .trailing)
            }
            .overlay(alignment: .trailing) {
                // The white wordmark, in either theme.
                Logo(height: 24).environment(\.colorScheme, .dark).padding(Space.gutter)
            }
            .frame(height: 200)
            .clipShape(shape)
    }
}

struct SignInView: View {
    @AppStorage(SignIn.signedInKey) private var signedIn = false
    @AppStorage(SignIn.emailKey) private var signedInEmail = ""
    @State private var email = ""
    @State private var password = ""
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Field { case email, password }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: Space.loose) {
                // Decorative; it steps aside while typing so the fields and the button stay in view.
                if focus == nil {
                    WelcomeBanner()
                        .padding(.horizontal, Space.snug - Space.gutter)
                        .padding(.bottom, Space.section)
                        .transition(.opacity)
                }
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("Log in")
                        .textStyle(.largeTitle)
                        .foregroundStyle(.inkStrong)
                        .accessibilityAddTraits(.isHeader)
                    Text("Wall Street Prep Interview Prep")
                        .textStyle(.body)
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: Space.base) {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("Email").textStyle(.calloutMedium).foregroundStyle(.inkStrong)
                        TextField("Email", text: $email, prompt: Text(verbatim: ""))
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
                    }
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("Password").textStyle(.calloutMedium).foregroundStyle(.inkStrong)
                        SecureField("Password", text: $password, prompt: Text(verbatim: ""))
                            #if os(iOS)
                            .textContentType(.password)
                            #endif
                            .submitLabel(.go)
                            .focused($focus, equals: .password)
                            .onSubmit(submit)
                            .modifier(SignInFieldStyle(active: focus == .password))
                    }
                    Button(action: submit) {
                        HStack(spacing: Space.tight) {
                            Text("Log in")
                            Image(icon: "lucide.arrow-right")
                                .font(.system(size: 15, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ChunkyButtonStyle(height: 52))
                    .padding(.top, Space.tight)
                    .id(Field.password)
                }
                // The log-in checks nothing; the email typed is kept on this device for the profile.
                Text("Demo log-in: any email and password works.")
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.base)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { Rectangle().fill(Color.cardBorder).frame(height: 1) }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.snug)
            .animation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion), value: focus == nil)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // Keep the fields and the button above the keyboard.
        .onChange(of: focus) { _, field in
            guard field != nil else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) { proxy.scrollTo(Field.password, anchor: .bottom) }
            }
        }
        }
        .background(Color.page.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func submit() {
        focus = nil
        signedInEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        password = ""
        signedIn = true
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
