import SwiftUI

/// One of an `ActionMenu`'s rows.
struct ActionMenuItem: Identifiable {
    let label: String
    /// An `Image(icon:)` name, the web's own Lucide glyph; nil for a choice with no glyph.
    var icon: String? = nil
    /// A second line under the label, saying what a choice means.
    var detail: String? = nil
    /// The chosen option of a choice: bold Prep Cyan on Brand Soft, with no check (CLAUDE.md).
    var selected = false
    /// Delete and the like, in the web's red.
    var destructive = false
    var disabled = false
    /// A hairline above the row starts a new group, as the web's menus divide theirs.
    var startsGroup = false
    /// A muted heading above the row, naming the group it starts (a filter's "My status").
    var heading: String? = nil
    /// The panel stays open after this row acts, so several can be set in a row (a filter's toggles).
    var keepsOpen = false
    let action: () -> Void

    var id: String { label }

    /// A select's options as rows, the chosen one marked.
    static func choices<Value: Hashable>(_ options: [(value: Value, label: String)], _ selection: Binding<Value>) -> [ActionMenuItem] {
        options.map { option in
            ActionMenuItem(label: option.label, selected: option.value == selection.wrappedValue) { selection.wrappedValue = option.value }
        }
    }
}

/// A button's menu of actions or choices, drawn as the website's (ActionMenu.tsx), not as the
/// system's Liquid Glass menu or popover (owner, 2026-10-31: no glass, the same look as the web
/// platform): a Surface panel with a Card Border hairline, 12 pt corners and the web's
/// `shadow-lg`, 6 pt in, each row 44 pt with a 16 pt Icon Muted glyph and its words in Ink,
/// pressed on Row. It opens downward from its button, as every menu does, unless `opensUp`: a
/// button at the window's foot, as a composer pinned there, has no room under it.
///
/// It shows over the whole window with nothing behind it, so a tap anywhere outside closes it, and
/// it is modal for VoiceOver (its escape closes it, as Escape does). A chosen row acts once the
/// panel has gone, so a sheet it opens can show. When a downward menu has no room under its button,
/// it first scrolls the page up to make room, as the web's `dropDown.ts` does, never flipping up.
struct ActionMenu<Label: View>: View {
    let title: String
    let items: [ActionMenuItem]
    /// A muted line at the panel's top, read as it opens (the Coach response menu's clock).
    var note: (() -> String)? = nil
    var opensUp = false
    @ViewBuilder let label: () -> Label

    @State private var open = false
    @State private var anchor: CGRect = .zero
    @State private var chosen: (() -> Void)?
    /// Waiting for the page to scroll before opening: a second tap then does nothing.
    @State private var pending = false
    #if os(iOS)
    @State private var room = ScrollRoom()
    #endif

    var body: some View {
        // Read here, so the cover is built with where the button is now, not where it first was.
        let at = anchor
        #if os(iOS)
        // The probe sits inside the label, so a bar keeps the button as this view (where it can be
        // measured) instead of turning a plain icon label into its own native bar button.
        Button(action: show) {
            label()
                .background(ScrollRoomProbe(room: room))
        }
        .accessibilityLabel(Text(verbatim: title))
        .fullScreenCover(isPresented: $open, onDismiss: run) {
            ActionMenuPanel(title: title, items: items, note: note?(), anchor: at, opensUp: opensUp, close: choose)
                .presentationBackground(.clear)
        }
        #else
        // The Mac's popover is a plain panel already.
        Button(action: show, label: label)
            .accessibilityLabel(Text(verbatim: title))
            .popover(isPresented: $open, arrowEdge: opensUp ? .bottom : .top) {
                ActionMenuRows(items: items, note: note?(), close: choose).padding(6).frame(minWidth: 220)
            }
            .onChange(of: open) { if !open { run() } }
        #endif
    }

    private func show() {
        guard !open, !pending else { return }
        #if os(iOS)
        if !opensUp, room.makeRoom(Self.height(of: items) + (note == nil ? 0 : 28)) {
            // Opens once the page has scrolled, from where the button then is.
            pending = true
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                pending = false
                present()
            }
            return
        }
        #endif
        present()
    }

    private func present() {
        #if os(iOS)
        // UIKit's frame of the button in the window: SwiftUI's global frame of a bar button can be
        // in the bar's own space, which would open the panel under the status bar.
        if let frame = room.frameInWindow { anchor = frame }
        #endif
        toggle(true)
    }

    /// About how tall the panel will be: 44 pt rows, two more lines for a row's detail, a
    /// hairline's room between groups, 6 pt in.
    static func height(of items: [ActionMenuItem]) -> CGFloat {
        items.reduce(12) { $0 + 44 + ($1.detail == nil ? 0 : 36) + ($1.startsGroup ? 11 : 0) + ($1.heading == nil ? 0 : 24) }
    }

    /// The first choice wins: a tap while the panel is going can't replace or clear it.
    private func choose(_ action: (() -> Void)?) {
        guard open else { return }
        chosen = action
        toggle(false)
    }

    private func run() {
        guard let action = chosen else { return }
        chosen = nil
        action()
    }

    /// Shows or hides the panel at once: the cover's slide would carry it up from the bottom.
    private func toggle(_ shown: Bool) {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { open = shown }
    }
}

extension View {
    /// The same panel, opened from this view by something else: a keyboard bar's button, whose own
    /// view goes when the keyboard does, opens it from the row being typed in.
    func actionMenu(isPresented: Binding<Bool>, title: String, items: [ActionMenuItem]) -> some View {
        modifier(ActionMenuPresenter(isPresented: isPresented, title: title, items: items))
    }
}

private struct ActionMenuPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let items: [ActionMenuItem]

    @State private var open = false
    @State private var anchor: CGRect = .zero
    @State private var chosen: (() -> Void)?
    #if os(iOS)
    @State private var room = ScrollRoom()
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        let at = anchor
        content
            .background(ScrollRoomProbe(room: room))
            .onChange(of: isPresented) {
                guard isPresented else { return }
                Task {
                    // The keyboard that asked for it goes first, and the page settles under it.
                    try? await Task.sleep(for: .milliseconds(350))
                    // Then the page scrolls to make room, as ActionMenu does, and it opens from the
                    // view where it then is.
                    if room.makeRoom(ActionMenu<EmptyView>.height(of: items)) {
                        try? await Task.sleep(for: .milliseconds(320))
                    }
                    guard let frame = room.frameInWindow else { isPresented = false; return }
                    anchor = frame
                    var still = Transaction()
                    still.disablesAnimations = true
                    withTransaction(still) { open = true }
                }
            }
            .fullScreenCover(isPresented: $open, onDismiss: run) {
                ActionMenuPanel(title: title, items: items, note: nil, anchor: at, opensUp: false) { action in
                    guard open else { return }
                    chosen = action
                    var still = Transaction()
                    still.disablesAnimations = true
                    withTransaction(still) { open = false }
                }
                .presentationBackground(.clear)
            }
        #else
        content
            .popover(isPresented: $isPresented, arrowEdge: .top) {
                ActionMenuRows(items: items, note: nil) { action in
                    chosen = action
                    isPresented = false
                }
                .padding(6).frame(minWidth: 220)
            }
            .onChange(of: isPresented) { if !isPresented { run() } }
        #endif
    }

    private func run() {
        isPresented = false
        guard let action = chosen else { return }
        chosen = nil
        action()
    }
}

private struct ActionMenuPanel: View {
    let title: String
    let items: [ActionMenuItem]
    let note: String?
    /// The button's frame in the window.
    let anchor: CGRect
    let opensUp: Bool
    /// A row's action, or nil for a tap outside.
    let close: ((() -> Void)?) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var size: CGSize = .zero
    /// The rows' height at the width they show at, where long words wrap.
    @State private var fitted: CGFloat = 0
    @State private var window: CGSize = .zero
    @State private var shown = false

    var body: some View {
        // `shadow-lg`: ink at 10%, 15 pt blur, 10 pt down (black at 40% in the dark).
        let shadow = colorScheme == .dark ? Color.black.opacity(0.4) : Color.inkStrong.opacity(0.1)
        // The backdrop is the window: the panel and the measuring copy ride on it as overlay and
        // background, so a list taller than the window can't grow it and push the panel up.
        Color.clear
            .contentShape(.rect)
            .onTapGesture { close(nil) }
            .accessibilityHidden(true)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { window = $0 }
            .background(alignment: .topLeading) {
                // The rows at their own size, measured unseen, so the panel can hug them.
                ActionMenuRows(items: items, note: note, close: { _ in })
                    .padding(6)
                    .frame(width: wraps ? Self.wrapWidth : nil)
                    .fixedSize(horizontal: !wraps, vertical: true)
                    .frame(minWidth: 220, alignment: .leading)
                    .hidden()
                    .accessibilityHidden(true)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                // Again at the panel's width, for its height: in a narrow window rows wrap.
                ActionMenuRows(items: items, note: note, close: { _ in })
                    .padding(6)
                    .frame(width: width)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .accessibilityHidden(true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fitted = $0 }
            }
            .overlay(alignment: .topLeading) {
                ScrollView {
                    ActionMenuRows(items: items, note: note, close: close).padding(6)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(width: width, height: height)
                .background(Color.surface, in: .rect(cornerRadius: Corner.menu, style: .continuous))
                // A long menu's rows scroll under the panel's corners, never past them.
                .clipShape(.rect(cornerRadius: Corner.menu, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Corner.menu, style: .continuous).strokeBorder(.cardBorder))
                .shadow(color: shadow, radius: 15, y: 10)
                .offset(origin)
                .opacity(shown && size != .zero ? 1 : 0)
                .scaleEffect(shown || reduceMotion ? 1 : 0.96, anchor: opensUp ? .bottomTrailing : .topTrailing)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityAddTraits(.isModal)
            }
        .ignoresSafeArea()
        .accessibilityAction(.escape) { close(nil) }
        .onKeyPress(.escape) { close(nil); return .handled }
        .onAppear { withAnimation(Motion.crossfade) { shown = true } }
    }

    /// Rows with a second line wrap at this width instead of running as wide as their words.
    static let wrapWidth: CGFloat = 300
    private var wraps: Bool { items.contains { $0.detail != nil } }

    /// As wide as the rows, never wider than the window less 8 pt each side.
    private var width: CGFloat { min(size.width, max(window.width - 16, 0)) }

    /// As tall as the rows, or the room on its side of the button; the rows scroll past that.
    private var height: CGFloat { min(max(fitted, size.height), max(room, 132), max(window.height - 2 * Self.margin, 0)) }

    /// The space between the button and the window's edge on the side it opens to.
    private var room: CGFloat {
        opensUp ? anchor.minY - 4 - Self.margin : window.height - anchor.maxY - 4 - Self.margin
    }

    private static let margin: CGFloat = 12

    /// Right-aligned to the button (the web's `right-0`), 4 pt below it, or above it when it opens
    /// up; kept 8 pt inside the window's sides. Where the side it opens to is too short, it stays
    /// on that side and scrolls rather than flipping over the button.
    private var origin: CGSize {
        let x = min(max(8, anchor.maxX - width), max(8, window.width - 8 - width))
        let y = opensUp ? anchor.minY - 4 - height : anchor.maxY + 4
        // Never past the window's edge: with no room left to scroll, it slides over the button.
        return CGSize(width: x, height: min(max(Self.margin, y), max(Self.margin, window.height - Self.margin - height)))
    }
}

/// The rows: each a 16 pt Icon Muted glyph and its words in Ink, 44 pt tall; a group's first row
/// under a hairline.
private struct ActionMenuRows: View {
    let items: [ActionMenuItem]
    var note: String? = nil
    let close: ((() -> Void)?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let note {
                Text(verbatim: note)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if item.startsGroup, index > 0 {
                    Rectangle()
                        .fill(Color.cardBorder)
                        .frame(height: 1)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 6)
                        .accessibilityHidden(true)
                }
                if let heading = item.heading {
                    Text(verbatim: heading)
                        .font(.inter(.medium, size: 13, relativeTo: .footnote))
                        .foregroundStyle(.muted)
                        .padding(.horizontal, 12)
                        .padding(.top, index == 0 ? 6 : 2)
                        .padding(.bottom, 2)
                        .accessibilityAddTraits(.isHeader)
                }
                Button { if item.keepsOpen { item.action() } else { close(item.action) } } label: { ActionMenuRowLabel(item: item) }
                    .buttonStyle(ActionMenuRow(selected: item.selected))
                    .disabled(item.disabled)
                    .accessibilityAddTraits(item.selected ? .isSelected : [])
            }
        }
    }
}

private struct ActionMenuRowLabel: View {
    let item: ActionMenuItem

    var body: some View {
        let words: Color = item.selected ? .brand : item.destructive ? .weak : .ink
        HStack(alignment: item.detail == nil ? .center : .firstTextBaseline, spacing: 10) {
            if let icon = item.icon {
                Image(icon: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(item.selected ? .brand : item.destructive ? .weak : .iconMuted)
                    .frame(width: 18)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.label)
                    .font(.inter(item.selected ? .semibold : .regular, size: 16, relativeTo: .body))
                    .foregroundStyle(words)
                if let detail = item.detail {
                    Text(verbatim: detail)
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
                        .foregroundStyle(.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .padding(.vertical, item.detail == nil ? 0 : 8)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }
}

/// A row pressed shows Row behind it, and the chosen one Brand Soft, at 6 pt corners (the 12 pt
/// panel less its 6 pt padding, the Nesting Rule; the web's
/// `hover:bg-row`); a row that can't act now fades.
private struct ActionMenuRow: ButtonStyle {
    let selected: Bool
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(selected ? Color.brandSoft : configuration.isPressed ? Color.row : .clear,
                        in: .rect(cornerRadius: Corner.menu - 6, style: .continuous))
            .opacity(enabled ? 1 : 0.4)
    }
}

#if os(iOS)
/// The page a menu's button sits in, found from a plain view behind the button, so the menu can
/// scroll it to make room below the button.
@MainActor private final class ScrollRoom {
    weak var view: UIView?

    /// The button's frame in its window.
    var frameInWindow: CGRect? {
        guard let view, let window = view.window else { return nil }
        return view.convert(view.bounds, to: window)
    }

    /// Scrolls the nearest vertically scrolling page up until `height` fits under the button and
    /// above the page's bottom bars; true when it moved.
    func makeRoom(_ height: CGFloat) -> Bool {
        guard let view else { return false }
        var parent = view.superview
        while let candidate = parent {
            if let page = candidate as? UIScrollView,
               page.contentSize.height + page.adjustedContentInset.top + page.adjustedContentInset.bottom > page.bounds.height + 1 {
                let button = view.convert(view.bounds, to: page)
                let visibleBottom = page.contentOffset.y + page.bounds.height - page.adjustedContentInset.bottom
                let short = button.maxY + 4 + min(height, page.bounds.height * 0.6) + 12 - visibleBottom
                let furthest = page.contentSize.height + page.adjustedContentInset.bottom - page.bounds.height
                // Never so far the button leaves the top of the page.
                let highest = button.minY - page.adjustedContentInset.top - 8
                let target = min(page.contentOffset.y + short, furthest, highest)
                guard short > 0, target > page.contentOffset.y + 1 else { return false }
                page.setContentOffset(CGPoint(x: page.contentOffset.x, y: target), animated: true)
                return true
            }
            parent = candidate.superview
        }
        return false
    }
}

private struct ScrollRoomProbe: UIViewRepresentable {
    let room: ScrollRoom

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        room.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        room.view = view
    }
}
#endif

// MARK: Selects

/// The web's `<select>` as a value in the tint with the web's chevron, 44 pt tall, opening its
/// options in the web's panel (owner 2026-10-31: no Liquid Glass). In place of a menu Picker.
struct SelectButton<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    var body: some View {
        let value = options.first { $0.value == selection }?.label ?? ""
        ActionMenu(title: title, items: ActionMenuItem.choices(options, $selection)) {
            // A value that wraps at large text sizes reads flush left, the chevron on its first line.
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: value)
                    .multilineTextAlignment(.leading)
                Image(icon: "lucide.chevron-down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(.tint)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityValue(value)
    }
}

/// The web's `<select>` as a field: the chosen value in Ink at the leading edge and a down chevron
/// at the end, on Surface inside a Field Border hairline, as wide as it's given. The role picker
/// and the phone's topic select are this.
struct SelectField<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    var body: some View {
        let value = options.first { $0.value == selection }?.label ?? ""
        let shape = RoundedRectangle(cornerRadius: Corner.control, style: .continuous)
        ActionMenu(title: title, items: ActionMenuItem.choices(options, $selection)) {
            HStack(alignment: .firstTextBaseline, spacing: Space.tight) {
                Text(verbatim: value)
                    .textStyle(.calloutMedium)
                    .foregroundStyle(.inkStrong)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(icon: "lucide.chevron-down")
                    .imageScale(.small)
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.snug)
            .padding(.vertical, Space.tight)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Color.surface, in: shape)
            .overlay(shape.strokeBorder(Color.fieldBorder))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityValue(value)
    }
}

/// The role being prepared for, as the web's RolePicker beside a page's title (Path, Questions).
struct RolePicker: View {
    @Environment(RoleStore.self) private var roles

    var body: some View {
        SelectField(
            title: "Preparing for",
            selection: Binding(get: { roles.role }, set: { roles.setRole($0) }),
            options: Curriculum.ROLES.map { (value: $0, label: $0) })
    }
}

/// A page's title on iPhone, as the web's `h1`: its icon in Prep Cyan when it has one, then the name.
struct PageTitle: View {
    let title: String
    var icon: String?

    var body: some View {
        HStack(spacing: Space.tight) {
            if let icon {
                Image(icon: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.brand)
                    .accessibilityHidden(true)
            }
            Text(title)
                .textStyle(.headline)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// A row that opens the web's menu (Figma "Row v2" with a value): the title, the chosen value in
/// Card Body and a down chevron. The menu opens downward from the row, right-aligned to it as the
/// web's selects open. At accessibility sizes the value goes under the title.
struct MenuRow: View {
    let title: String
    let value: String
    let items: [ActionMenuItem]

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ActionMenu(title: title, items: items) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
                : AnyLayout(HStackLayout(spacing: Space.snug))
            HStack(spacing: Space.tight) {
                layout {
                    Text(verbatim: title)
                        .foregroundStyle(.ink)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: Space.snug) }
                    Text(verbatim: value)
                        .foregroundStyle(.cardBody)
                        .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                }
                if typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Image(icon: "lucide.chevron-down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(value)
    }
}

/// A Form's select row: a `MenuRow` over a binding and its options. In place of a Picker that a
/// Form would draw as the system's glass menu.
struct SelectRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    var body: some View {
        MenuRow(title: title, value: options.first { $0.value == selection }?.label ?? "", items: ActionMenuItem.choices(options, $selection))
    }
}
