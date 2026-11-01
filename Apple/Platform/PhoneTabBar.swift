import SwiftUI

// The iPhone tab bar, drawn by the app (the owner's Home mockup, 2026-11-01: "remove the liquid
// glass", "make the bottom bar bigger"). iOS's own bar is always glass, so it stays hidden and this
// one floats over the bottom edge as the system's does, 21 pt above it: a Surface capsule with a
// hairline and a faint shadow, 18 pt in from the sides; five equal tabs, 24 pt icons over 12 pt
// names, the one showing on a Tab grey capsule with its icon and name in Prep Cyan.
//
// It is drawn once, over the tab view (`phoneTabBar`); each screen keeps room for it under its
// content (`tabBarSpace`, on every root and pushed screen: an inset outside a navigation stack
// doesn't reach the screens inside it). Screens hide it with `tabBarHidden` (focus screens, runners,
// the Coach's open composer, long pages scrolled down), and the keyboard hides it.
//
// Native touches: the system bar's slide (press and drag across the tabs, the pill following the
// finger with a spring, a tick per tab, letting go opens it), the selected trait for VoiceOver, the
// Large Content Viewer in place of bigger text (as the system's bar), the bar sliding away and back.

extension View {
    /// Hides the iPhone tab bar while this view shows and `hidden` holds (no bar elsewhere).
    func tabBarHidden(_ hidden: Bool = true) -> some View {
        #if os(iOS)
        modifier(TabBarHider(hidden: hidden))
        #else
        self
        #endif
    }

    /// Room under a screen's content for the iPhone tab bar while it shows (none elsewhere).
    func tabBarSpace() -> some View {
        #if os(iOS)
        modifier(TabBarSpace())
        #else
        self
        #endif
    }

    /// The tab view with the app's bar over its bottom edge and the system's hidden (iPhone; the
    /// Mac never shows the tab shell). `systemBarHidden` goes on each tab's content.
    @ViewBuilder func phoneTabBar(_ tabs: [PhoneTab], selection: Binding<ShellRules.CompactTab>) -> some View {
        #if os(iOS)
        overlay(alignment: .bottom) {
            PhoneTabBarSlot(tabs: tabs, selection: selection)
        }
        #else
        self
        #endif
    }

    /// A tab's content, with the system's glass bar hidden under it.
    @ViewBuilder func systemTabBarHidden() -> some View {
        #if os(iOS)
        toolbarVisibility(.hidden, for: .tabBar)
        #else
        self
        #endif
    }
}

/// What hides the bar right now (the views asking, `tabBarHidden`, and the keyboard), and how much
/// room it takes above the screens' safe area.
@MainActor @Observable final class TabBarState {
    fileprivate var hiders: Set<UUID> = []
    fileprivate var keyboard = false
    fileprivate var space: CGFloat = 0
    var hidden: Bool { keyboard || !hiders.isEmpty }
}

/// One tab: what it selects, its name and its icon.
struct PhoneTab: Identifiable {
    let id: ShellRules.CompactTab
    let label: String
    let icon: Image
}

#if os(iOS)
private struct TabBarHider: ViewModifier {
    let hidden: Bool

    @Environment(TabBarState.self) private var bar: TabBarState?
    @State private var id = UUID()
    /// On screen: a screen under another, or in a tab not showing, never hides the bar.
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .onAppear { showing = true; sync(true) }
            .onDisappear { showing = false; sync(false) }
            .onChange(of: hidden) { sync(showing) }
    }

    private func sync(_ showing: Bool) {
        if showing && hidden { bar?.hiders.insert(id) } else { bar?.hiders.remove(id) }
    }
}

private struct TabBarSpace: ViewModifier {
    @Environment(TabBarState.self) private var bar: TabBarState?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            // Eased with the bar, so the content follows it rather than jumping after it.
            Color.clear
                .frame(height: bar.map { $0.hidden ? 0 : $0.space } ?? 0)
                .animation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion), value: bar?.hidden)
                .accessibilityHidden(true)
        }
    }
}

/// The bar, or nothing while something hides it. It reaches into the home indicator's band as the
/// system's bar does, 21 pt above the screen's edge; with no band (Touch ID phones), 8 pt above it.
private struct PhoneTabBarSlot: View {
    let tabs: [PhoneTab]
    let selection: Binding<ShellRules.CompactTab>

    @Environment(TabBarState.self) private var bar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var band: CGFloat = 0
    @State private var height: CGFloat = 0

    private var lift: CGFloat { band > 0 ? 21 : 8 }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
            if !bar.hidden {
                PhoneTabBar(tabs: tabs, selection: selection)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    .padding(.bottom, lift - band)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { band = $0 }
        .ignoresSafeArea(.keyboard)
        .animation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion), value: bar.hidden)
        .onChange(of: height + lift - band, initial: true) { _, space in bar.space = max(0, space) }
        // This app's keyboard only (not another app's beside it on iPad).
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            bar.keyboard = note.userInfo?[UIResponder.keyboardIsLocalUserInfoKey] as? Bool ?? true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            bar.keyboard = false
        }
    }
}

private struct PhoneTabBar: View {
    let tabs: [PhoneTab]
    let selection: Binding<ShellRules.CompactTab>

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSize
    /// The row's width, and where the finger is along it while it presses the bar (gone when the
    /// touch ends or the system takes it).
    @State private var width: CGFloat = 0
    @GestureState private var finger: CGFloat?

    /// The bar's padding around its row.
    private let inset: CGFloat = 10
    private var selected: Int { tabs.firstIndex { $0.id == selection.wrappedValue } ?? 0 }
    private var item: CGFloat { width / CGFloat(max(tabs.count, 1)) }
    /// Landscape: the icon beside the name, in a shorter bar.
    private var compact: Bool { verticalSize == .compact }

    private func index(at x: CGFloat) -> Int {
        guard item > 0 else { return selected }
        return min(tabs.count - 1, max(0, Int(x / item)))
    }

    var body: some View {
        // As the system's bar: press and slide across the tabs, the pill following the finger, and
        // letting go opens the tab under it; a tap is the same, without the slide.
        let lit = finger.map(index(at:)) ?? selected
        let spring: Animation = reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.72)
        HStack(spacing: 0) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { i, tab in
                label(tab, at: i, on: i == lit, pressed: finger != nil && i == lit)
            }
        }
        .background(alignment: .leading) {
            // A touch wider than its tab, as the mockup's (4 pt into the bar's side padding).
            Capsule(style: .continuous)
                .fill(Color.tab)
                .frame(width: item + 8)
                .scaleEffect(finger == nil || reduceMotion ? 1 : 1.06)
                .offset(x: (finger.map { min(max($0 - item / 2, 0), width - item) } ?? CGFloat(selected) * item) - 4)
                .opacity(width > 0 ? 1 : 0)
        }
        .animation(spring, value: finger)
        .animation(spring, value: selected)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .padding(.horizontal, inset)
        .padding(.vertical, 6)
        // The whole capsule takes the touch, its rim too.
        .contentShape(.capsule)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($finger) { value, finger, _ in finger = value.location.x - inset }
                .onEnded { value in
                    // Setting the tab that shows again takes it to its top (the shell's binding).
                    selection.wrappedValue = tabs[index(at: value.location.x - inset)].id
                }
        )
        .sensoryFeedback(.selection, trigger: finger.map(index(at:))) { old, new in old != nil && new != nil }
        // Fixed, as the system's bar: the Large Content Viewer shows each tab bigger.
        .dynamicTypeSize(.large)
        .background(Color.surface, in: .capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.cardBorder))
        .shadow(color: .black.opacity(0.05), radius: 12, y: 4)
        .padding(.horizontal, 18)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tab bar")
    }

    /// A tab's icon over its name (beside it in landscape), Prep Cyan where the pill is, a touch
    /// bigger while pressed. For VoiceOver and Voice Control, a button that opens it, "3 of 5".
    private func label(_ tab: PhoneTab, at i: Int, on: Bool, pressed: Bool) -> some View {
        let layout = compact ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 4))
        return layout {
            tab.icon
                .font(.system(size: compact ? 20 : 24))
                .frame(height: compact ? 24 : 28)
                .scaleEffect(pressed && !reduceMotion ? 1.1 : 1)
            Text(tab.label)
                .font(.inter(.medium, size: 12, relativeTo: .caption2))
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(on ? Color.brand : Color.inkStrong)
        .frame(maxWidth: .infinity, minHeight: compact ? 40 : 58)
        .environment(\.symbolVariants, .none)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.label)
        .accessibilityValue("\(i + 1) of \(tabs.count)")
        .accessibilityAddTraits(tab.id == selection.wrappedValue ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { selection.wrappedValue = tab.id }
        .accessibilityShowsLargeContentViewer {
            tab.icon
            Text(tab.label)
        }
    }
}
#endif
