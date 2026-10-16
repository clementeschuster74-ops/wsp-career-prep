import SwiftUI

// Port of src/components/coach/ModePicker.tsx (FEATURES C-22, C-23, C-53).
//
// SessionPicker: the Sessions place's type picker, in the composer where a chat app keeps its model
// picker: the web's pill (brand icon, name, muted chevron in the shared `outlineButton`, Control
// Border; 36 pt on the Mac, 44 on iPhone and iPad) opening a menu of Study and Mock interview with a
// Bankers' Green check on the current type. The web's hover fill is the system's pointer highlight. Unlike the web, the
// menu has no Chat (clemente, 2026-10-15: the picker is only for Study and Mock; the switch above is
// the way to the Chat), so C-53 is not ported.
// ModeLabel: inside a conversation the mode is fixed; the composer shows it as a quiet label.
//
// iPhone layout (web at 375 px): nothing moved. The pill stays in the composer's control row
// beside +, as the web's narrow-container rule puts it, and keeps its look. What adapts is the
// interaction: the web's hand-built radio menu becomes the system menu (a native `Menu` with an
// inline picker), which already gives what the web codes by hand (arrows, Home and End, Return
// or Space picks, Escape or a tap outside closes, focus back on the pill, VoiceOver "selected"
// on the current type). The web's under-336 px rule (the name hides, the icon stays) is a
// `ViewThatFits`, so a narrow row or AX5 text drops the name instead of clipping it; the
// accessibility label still names the type. The menu rows are the system's (icon, name, check),
// so their 14 px medium type and the menu's card styling are the platform's, and the chevron does
// not turn while it is open (a system menu does not report that it is open).

/// The session types, in the menu's order.
private let types: [CoachMode.SessionType] = [.study, .mock]

/// The pill and the label say just "Mock" for Mock interview.
private func pickerName(_ mode: CoachMode) -> String { mode == .mock ? "Mock" : mode.name }

private func pickerMode(_ type: CoachMode.SessionType) -> CoachMode {
    switch type {
    case .study: .study
    case .mock: .mock
    }
}

/// The session type's icon at the design's 18 px (3d10cb7), stroke 2: its own glyph at 18 pt
/// medium, or an SF symbol at 17 (SF draws a size larger than Lucide).
private func modeIconFont(_ mode: CoachMode) -> Font {
    .system(size: Image.isWebGlyph(mode.symbol) ? 18 : 17, weight: .medium)
}

/// The web's 13 px medium pill text and 13.5 px label text, at the same size on every device and
/// scaling with Dynamic Type.
private let pillFont = Font.custom(TextStyle.Weight.medium.postScriptName, size: 13, relativeTo: .footnote)
private let labelFont = Font.custom(TextStyle.Weight.regular.postScriptName, size: 13.5, relativeTo: .footnote)

/// Sessions' type picker (C-22): a pill that opens a menu of Study and Mock interview.
struct SessionPicker: View {
    let value: CoachMode.SessionType
    let onChange: (CoachMode.SessionType) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var current: CoachMode { pickerMode(value) }

    var body: some View {
        SwiftUI.Menu {
            Picker("Mode", selection: Binding(get: { value }, set: { onChange($0) })) {
                ForEach(types, id: \.self) { type in
                    Label(pickerMode(type).name, icon: pickerMode(type).symbol)
                        .tag(type)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            // Below the room for the name (the web's under-336 px rule), and at accessibility
            // sizes (design 98cd0e4), the pill shows its icon only; VoiceOver hears the name.
            if typeSize.isAccessibilitySize {
                pill(showName: false)
            } else {
                ViewThatFits(in: .horizontal) {
                    pill(showName: true)
                    pill(showName: false)
                }
            }
        }
        .menuStyle(.button)
        // The shared outline in Control Border: the system's press, pointer hover and Mac focus ring.
        .outlineButton(.capsule, border: .controlBorder)
        .menuIndicator(.hidden)
        .menuOrder(.fixed)
        .fixedSize(horizontal: false, vertical: true)
        .motion(Motion.reveal, value: value)
        .accessibilityLabel("Session type: \(current.name)")
        .sensoryFeedback(.selection, trigger: value)
    }

    private func pill(showName: Bool) -> some View {
        HStack(spacing: 6) {
            // The type crossfades as it changes.
            Image(icon: current.symbol)
                .font(modeIconFont(current))
                .foregroundStyle(.brand)
                .frame(width: 18, height: 18)
                .id(value)
                .transition(.opacity)
            if showName {
                // Both names share one cell, so the pill keeps the longer one's width and the
                // controls after it never shift when the type changes (C-23).
                ZStack(alignment: .leading) {
                    ForEach(types, id: \.self) { type in
                        Text(pickerName(pickerMode(type)))
                            .opacity(type == value ? 1 : 0)
                    }
                }
                .font(pillFont)
                .foregroundStyle(.inkStrong)
                .lineLimit(1)
                .fixedSize()
            }
            // The web's ChevronDown, size-4: its own glyph at 16 pt.
            Image(icon: "lucide.chevron-down")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(.iconMuted)
                .frame(width: 16, height: 16)
        }
    }
}

/// Inside a conversation the mode is set; the composer shows it where the picker would be.
struct ModeLabel: View {
    let mode: CoachMode

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 6) {
            Image(icon: mode.symbol)
                .font(modeIconFont(mode))
                .frame(width: 18, height: 18)
            // At accessibility sizes the icon alone (design 98cd0e4); the label below names it.
            if !typeSize.isAccessibilitySize {
                Text(pickerName(mode))
                    .font(labelFont)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(.muted)
        // The design's `.cz-mode`: 10 before the icon, 12 after the name, more room from the mic.
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .frame(minHeight: 36)
        .help("The mode is set for this conversation")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mode: \(pickerName(mode))")
        .accessibilityHint("The mode is set for this conversation")
    }
}

#Preview("Session picker") {
    @Previewable @State var type = CoachMode.SessionType.study
    VStack(alignment: .leading, spacing: 24) {
        SessionPicker(value: type) { type = $0 }
        ModeLabel(mode: .mock)
        ModeLabel(mode: .study)
    }
    .padding()
    .background(.page)
}
