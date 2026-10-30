import SwiftUI

// Port of src/components/coach/ModePicker.tsx (FEATURES C-22, C-23, C-53).
//
// SessionTypeChoice: the Sessions place's type picker. The web keeps it as a pill in the composer
// where a chat app keeps its model picker; Composer v2 (one 52 pt capsule, Figma "Redesign ·
// Coach") has no room for it, so it is the first rows of the composer's + menu: the system's inline
// picker of Study and Mock interview with its check on the current type, which already gives
// what the web codes by hand (arrows, Return or Space picks, Escape or a tap outside closes,
// VoiceOver "selected" on the current type). Unlike the web, it has no Chat (clemente, 2026-10-15:
// the picker is only for Study and Mock; the switch above is the way to the Chat), so C-53 is not
// ported.
// ModeLabel: inside a conversation the mode is fixed; the `.filled` composer shows it as a quiet
// label.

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

/// The web's 13.5 px label text, at the same size on every device and scaling with Dynamic Type.
private let labelFont = Font.custom(TextStyle.Weight.regular.postScriptName, size: 13.5, relativeTo: .footnote)

/// Sessions' type picker (C-22): Study and Mock interview as an inline picker, for the top of the
/// composer's + menu.
struct SessionTypeChoice: View {
    let value: CoachMode.SessionType
    let onChange: (CoachMode.SessionType) -> Void

    var body: some View {
        Picker("Session type", selection: Binding(get: { value }, set: { onChange($0) })) {
            ForEach(types, id: \.self) { type in
                Label(pickerMode(type).name, icon: pickerMode(type).symbol)
                    .tag(type)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
        .sensoryFeedback(.selection, trigger: value)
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

#Preview("Mode label") {
    VStack(alignment: .leading, spacing: 24) {
        ModeLabel(mode: .mock)
        ModeLabel(mode: .study)
    }
    .padding()
    .background(.page)
}
