import SwiftUI

/// The redesign's close control for sheets (Figma "Close button"): a quiet 30 pt circle in Row
/// (Tab in dark) with a 12 pt bold xmark in Muted, inside a 44 pt hit area. It replaces the
/// system's glass X; VoiceOver reads "Close".
struct CloseCircle: View {
    var label = "Close"
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(icon: "lucide.x")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.muted)
                .frame(width: 30, height: 30)
                .background(scheme == .dark ? Color.tab : Color.row, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .keyboardShortcut(.cancelAction)
    }
}

/// A sheet's close in its toolbar: the close circle at the trailing edge, with no glass behind it.
/// Use it in place of `Button(role: .close)`; sheets that save something keep Cancel and Save.
struct SheetClose: ToolbarContent {
    var label = "Close"
    let action: () -> Void

    var body: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .topBarTrailing) { CloseCircle(label: label, action: action) }
            .sharedBackgroundVisibility(.hidden)
        #else
        ToolbarItem(placement: .cancellationAction) { Button(role: .close, action: action).accessibilityLabel(label) }
        .sharedBackgroundVisibility(.hidden)
        #endif
    }
}

/// The iPhone's Back on every pushed screen (`plainBack`): a plain chevron in Ink in a 44 pt
/// target, with no glass and no words; VoiceOver reads `label`.
struct BackItem: ToolbarContent {
    var label = "Back"
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button(action: action) {
                Image(icon: "lucide.chevron-left")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.inkStrong)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(label)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

extension View {
    /// A pushed screen's Back on iPhone: the system's glass Back hidden, `BackItem` in its place, and
    /// the swipe from the left edge kept (hiding the system's Back turns it off). With no `action`
    /// the Back pops; a screen whose Back does something of its own passes `action` and gets no
    /// swipe, which would pop past it. `shown: false` is no Back and no swipe. iPad and the Mac keep
    /// the system's Back, unchanged.
    func plainBack(_ label: String = "Back", shown: Bool = true, action: (() -> Void)? = nil) -> some View {
        modifier(PlainBack(label: label, shown: shown, action: action))
    }
}

private struct PlainBack: ViewModifier {
    let label: String
    let shown: Bool
    let action: (() -> Void)?

    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        #if os(iOS)
        // The shell rebuilds when the width class changes, so this branch never flips under a screen.
        if regular {
            content
        } else {
            content
                .navigationBarBackButtonHidden(true)
                .toolbar {
                    if shown { BackItem(label: label) { (action ?? { dismiss() })() } }
                }
                .background(BackSwipeKeeper(swipes: shown && action == nil).frame(width: 0, height: 0).accessibilityHidden(true))
        }
        #else
        content
        #endif
    }
}

#if os(iOS)
/// Puts the back swipe back on a `plainBack` screen. A zero-size controller in the screen: from it
/// the navigation controller's left-edge swipe gets `BackSwipe` as its delegate, which lets it
/// start on this screen.
private struct BackSwipeKeeper: UIViewControllerRepresentable {
    let swipes: Bool

    func makeUIViewController(context: Context) -> Keeper { Keeper() }
    func updateUIViewController(_ keeper: Keeper, context: Context) { keeper.swipes = swipes }

    final class Keeper: UIViewController {
        var swipes = true

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            keep()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            keep()
        }

        private func keep() {
            guard let navigation = navigationController else { return }
            // The left-edge swipe only. iOS 26's swipe anywhere in the content stays as the system
            // has it (off while its Back is hidden): on, it would take the question deck's and
            // every sideways list's own drags.
            if let swipe = navigation.interactivePopGestureRecognizer { BackSwipe.take(swipe, in: navigation) }
        }
    }
}

/// A back swipe's delegate in front of the system's own. On a screen with a `Keeper` it decides: the
/// swipe starts when the Keeper allows it, the stack has a screen to go back to and no push or pop
/// is running. Elsewhere (a stack's root) the system's delegate decides, never at the root. The
/// other documented delegate questions go to the system's delegate; its private ones are not
/// answered (one is a touch check that turns the swipe away whenever the system's Back is hidden:
/// seen on iOS 26, with it answered the swipe never reaches `gestureRecognizerShouldBegin`).
private final class BackSwipe: NSObject, UIGestureRecognizerDelegate {
    private weak var navigation: UINavigationController?
    private nonisolated(unsafe) weak var system: (any UIGestureRecognizerDelegate)?
    private static var key: UInt8 = 0

    static func take(_ swipe: UIGestureRecognizer, in navigation: UINavigationController) {
        swipe.isEnabled = true
        guard !(swipe.delegate is BackSwipe) else { return }
        let delegate = BackSwipe()
        delegate.navigation = navigation
        delegate.system = swipe.delegate
        // The swipe holds its delegate only weakly; it keeps this one as long as it lives.
        objc_setAssociatedObject(swipe, &key, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        swipe.delegate = delegate
    }

    func gestureRecognizerShouldBegin(_ swipe: UIGestureRecognizer) -> Bool {
        guard let navigation, navigation.viewControllers.count > 1 else { return false }
        guard let top = navigation.topViewController, let keeper = Self.keeper(in: top) else {
            return system?.gestureRecognizerShouldBegin?(swipe) ?? true
        }
        return keeper.swipes && navigation.transitionCoordinator == nil
    }

    /// The screen's Keeper, not looking into a stack nested in it.
    private static func keeper(in controller: UIViewController) -> BackSwipeKeeper.Keeper? {
        if let keeper = controller as? BackSwipeKeeper.Keeper { return keeper }
        if controller is UINavigationController { return nil }
        return controller.children.lazy.compactMap { keeper(in: $0) }.first
    }

    nonisolated override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || forwards(selector)
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
        forwards(selector) ? system : super.forwardingTarget(for: selector)
    }

    /// Only the documented delegate calls go on to the system's delegate. Its private ones (names
    /// that start with an underscore) are left unanswered, and none is named here: one of them is
    /// where UIKit turns the swipe away while the system's Back is hidden.
    nonisolated private func forwards(_ selector: Selector) -> Bool {
        !NSStringFromSelector(selector).hasPrefix("_") && system?.responds(to: selector) == true
    }
}
#endif

/// The redesign's sheet header (Figma "Sheet header v2"): the title in Title 1, left at the gutter,
/// with at the trailing edge what the sheet offers (an Edit) and the close circle, the circle's
/// 44 pt hit area centred on the title's first line. The native grabber sits above. A title that
/// wraps (large text) grows downward while the close stays at the top. A sheet that saves
/// something passes no `close` and keeps Cancel and Save in its bar, with this under them.
struct SheetHeader<Trailing: View>: View {
    let title: String
    /// One Callout line under the title (a plan's pace).
    var subtitle: String?
    var closeLabel = "Close"
    var close: (() -> Void)?
    /// Space above: 18 under the grabber, none under a bar's Cancel and Save.
    var top: CGFloat = 18
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: Space.tight) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(verbatim: subtitle)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            trailing
            if let close {
                CloseCircle(label: closeLabel, action: close)
                    // The circle's edge sits 13 pt in from the sheet's, as Figma draws it.
                    .padding(.trailing, -(Space.gutter - 13))
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, top)
    }
}

extension SheetHeader where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, closeLabel: String = "Close", top: CGFloat = 18, close: (() -> Void)? = nil) {
        self.init(title: title, subtitle: subtitle, closeLabel: closeLabel, close: close, top: top, trailing: { EmptyView() })
    }
}

/// One option of a one-of choice in a Form or List (the Chosen Option Rule): the chosen one bold
/// Prep Cyan on Brand Soft, never a check; the selected trait tells VoiceOver. An optional line of
/// detail under the label. The whole row is the button, 44 pt at least.
struct ChoiceRow<Detail: View>: View {
    let label: String
    let chosen: Bool
    let action: () -> Void
    let detail: Detail

    init(_ label: String, chosen: Bool, action: @escaping () -> Void, @ViewBuilder detail: () -> Detail) {
        self.label = label
        self.chosen = chosen
        self.action = action
        self.detail = detail()
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: label)
                    .textStyle(chosen ? .title : .bodyMedium)
                    .foregroundStyle(chosen ? Color.brand : Color.inkStrong)
                detail
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .listRowBackground(chosen ? Color.brandSoft : Color.surface)
    }
}

extension ChoiceRow where Detail == EmptyView {
    init(_ label: String, chosen: Bool, action: @escaping () -> Void) {
        self.init(label, chosen: chosen, action: action) { EmptyView() }
    }
}
