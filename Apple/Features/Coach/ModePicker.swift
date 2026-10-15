import SwiftUI

// Port of src/components/coach/ModePicker.tsx (FEATURES C-22, C-23, C-53).
//
// SessionPicker: the Sessions place's type picker, in the composer where a chat app keeps its model
// picker: the web's pill (brand icon, name, muted chevron; 36 pt, 1 pt control border, capsule,
// surface fill, row fill on hover) opening a menu of Chat, Study and Mock interview with a
// Bankers' Green check on the current type. Chat is the way back to the Chat tab (C-53): the pick
// goes to `onChange(.ask)` and the host (CoachStartView) switches tabs and focuses its composer.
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

/// The session types, and the menu's modes: Chat first, then the session types.
private let types: [CoachMode.SessionType] = [.study, .mock]
private let modes: [CoachMode] = [.ask, .study, .mock]

/// The pill and the label say just "Mock" for Mock interview.
private func pickerName(_ mode: CoachMode) -> String { mode == .mock ? "Mock" : mode.name }

private func pickerMode(_ type: CoachMode.SessionType) -> CoachMode {
    switch type {
    case .study: .study
    case .mock: .mock
    }
}

/// The web's 13 px medium pill text and 13.5 px label text, at the same size on every device and
/// scaling with Dynamic Type.
private let pillFont = Font.custom(TextStyle.Weight.medium.postScriptName, size: 13, relativeTo: .footnote)
private let labelFont = Font.custom(TextStyle.Weight.regular.postScriptName, size: 13.5, relativeTo: .footnote)

/// Sessions' type picker (C-22): a pill that opens a menu of Chat, Study and Mock interview.
struct SessionPicker: View {
    let value: CoachMode.SessionType
    let onChange: (CoachMode) -> Void

    @State private var hovering = false

    /// Explicit, because the private `@State` would make the memberwise init file-private.
    init(value: CoachMode.SessionType, onChange: @escaping (CoachMode) -> Void) {
        self.value = value
        self.onChange = onChange
    }

    private var current: CoachMode { pickerMode(value) }

    var body: some View {
        SwiftUI.Menu {
            Picker("Mode", selection: Binding(get: { current }, set: { onChange($0) })) {
                ForEach(modes, id: \.self) { mode in
                    SwiftUI.Label(mode.name, systemImage: mode.symbol).tag(mode)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            // Below the room for the name (the web's under-336 px rule) the pill shows its icon only.
            ViewThatFits(in: .horizontal) {
                pill(showName: true)
                pill(showName: false)
            }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .menuOrder(.fixed)
        .fixedSize(horizontal: false, vertical: true)
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        .motion(Motion.reveal, value: value)
        .accessibilityLabel("Session type: \(current.name)")
        .sensoryFeedback(.selection, trigger: value)
    }

    private func pill(showName: Bool) -> some View {
        HStack(spacing: 6) {
            // The type crossfades as it changes. Lucide size-4 at stroke 2 is SF 15 medium, as in
            // Breadcrumb.
            Image(systemName: current.symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.brand)
                .frame(width: 16, height: 16)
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
            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(.iconMuted)
                .frame(width: 16, height: 16)
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(minHeight: 36)
        .background(hovering ? Color.row : Color.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(.controlBorder, lineWidth: 1))
        // The pill is 36 pt tall; its hit area is 44 pt, as the web's ::after keeps.
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Inside a conversation the mode is set; the composer shows it where the picker would be.
struct ModeLabel: View {
    let mode: CoachMode

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: mode.symbol)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 16, height: 16)
            Text(pickerName(mode))
                .font(labelFont)
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(.muted)
        .padding(.horizontal, 8)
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
        SessionPicker(value: type) { mode in
            switch mode {
            case .study: type = .study
            case .mock: type = .mock
            case .ask: break
            }
        }
        ModeLabel(mode: .mock)
        ModeLabel(mode: .study)
    }
    .padding()
    .background(.page)
}
