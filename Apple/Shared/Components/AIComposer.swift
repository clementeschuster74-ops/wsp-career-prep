import SwiftUI
#if os(macOS)
import AppKit
#endif

// One composer for every AI conversation (src/components/shared/AIComposer.tsx + AIComposer.css):
// drills, the AI Coach's Chat and start screen, study sessions and mock interviews. Its host puts
// it in `.safeAreaBar(edge: .bottom)` with `.scrollDismissesKeyboard(.interactively)`, so it
// rides above the keyboard; never an overlay.
//
// Dictating, it turns into a recorder, as in ChatGPT: Cancel (the words go, the draft comes back)
// in place of +, the waveform across the field, Stop (the words land in the field, ready to edit)
// and Send. With voice on it stays the same pill, as on a call: the field still takes typing
// (Return sends it), and Mute and End take the place of dictate, voice and send.
//
// Every width keeps the web's narrow layout (its container at 480 pt or less: the field on its own
// row, + on the left and mode, mic and send on the right under it), as ChatGPT's composer, also on
// iPad and the Mac where the web puts them in one row (clemente, 2026-10-16). Its 16 px field on 24 px lines
// growing to min(192 px, 25% of the visible height), its 13 px status line and 20 px icons in
// 44 pt circles. What adapts is interaction only: the + menu is the
// system menu, and the on-screen keyboard's Return starts a new line (Send sends; a hardware
// keyboard's Return sends, as on the web). With a keyboard, ⌘↩ also sends, and Esc stops a reply
// where Stop has taken Send's place (`onStop`).

/// One row of the + menu: an icon, the title, and a short line under it.
struct ComposerAction {
    /// An `Image(icon:)` name: an SF Symbol or one of the web's glyphs.
    var icon: String
    var label: String
    var detail: String? = nil
    var action: @MainActor () -> Void

    /// Chat, study and drills attach a bank question the same way (X-36).
    static func attachQuestion(_ action: @escaping @MainActor () -> Void) -> ComposerAction {
        ComposerAction(icon: "lucide.book-open", label: "Attach question", detail: "Choose from Questions", action: action)
    }

    /// Text files staged for the next message, as Chat stages them (X-37). The host keeps the files
    /// and whether the importer is showing as `@State`, shows `ComposerFileChips` in the
    /// composer's attachment slot, and adds `.composerFileImporter(…)`; this row opens it.
    static func addFiles(_ action: @escaping @MainActor () -> Void) -> ComposerAction {
        #if os(macOS)
        return ComposerAction(icon: "lucide.paperclip", label: "Add files", detail: "Upload from computer", action: action)
        #else
        return ComposerAction(icon: "lucide.paperclip", label: "Add files", detail: "Choose from Files", action: action)
        #endif
    }
}

struct AIComposer: View {
    /// How long a silence ends a spoken answer in study and setup (the words are in the field). The
    /// recognizer reports words as they're heard and nothing during silence, so this is time since
    /// the last word. Explaining a concept out loud has thinking pauses of two to three seconds;
    /// 3.5s lets those pass without a long wait (X-32).
    nonisolated static let PAUSE_TO_SEND: Duration = .milliseconds(3500)

    /// src/lib/liveVoice.ts's `VOICE_UNAVAILABLE`, for a gateway with no GPT-Live (LiveVoice.swift).
    nonisolated static let VOICE_UNAVAILABLE = LiveVoiceRules.VOICE_UNAVAILABLE

    /// The web's "in this browser" reads "on this device" here, since there's no browser.
    nonisolated static let DICTATION_UNAVAILABLE = "Dictation is unavailable on this device. You can keep typing."

    /// The keyboard comes up only when the student taps the field, as in ChatGPT's iOS app (owner,
    /// 2026-10-23: "if I have not clicked on the input bar hide the keyboard"): no action focuses
    /// the field on iPhone or iPad. The Mac has no on-screen keyboard, so there focus still
    /// follows an action into the field.
    nonisolated static let focusesUnasked: Bool = {
        #if os(macOS)
        true
        #else
        false
        #endif
    }()

    // MARK: Pure rules (pinned by AIComposerTests)

    /// Which controls sit after the field.
    enum Controls: Equatable, Sendable {
        /// Dictating with voice off: Cancel, the waveform, Stop, Send.
        case recorder
        /// Voice on: Mute and End voice, in the dictate and voice slots.
        case voice
        /// Dictate, voice (when there is one) and Send.
        case idle
    }

    nonisolated static func controls(dictating: Bool, voiceActive: Bool) -> Controls {
        voiceActive ? .voice : dictating ? .recorder : .idle
    }

    /// The status line: an error, else a notice, else "Listening" while recording.
    nonisolated static func status(error: String?, notice: String, recording: Bool) -> String {
        if let error, !error.isEmpty { return error }
        if !notice.isEmpty { return notice }
        return recording ? "Listening" : ""
    }

    /// The recorder speaks for itself; only VoiceOver hears "Listening".
    nonisolated static func quietStatus(error: String?, notice: String, recording: Bool) -> Bool {
        recording && (error ?? "").isEmpty && notice.isEmpty
    }

    /// Send is ready with words, or with an attachment that can go without them (X-24).
    nonisolated static func ready(disabled: Bool, busy: Bool, sendEmpty: Bool, value: String) -> Bool {
        !disabled && !busy && (sendEmpty || !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    /// Voice on, the field says typing works too ("Type", as ChatGPT's voice mode).
    nonisolated static func placeholder(_ placeholder: String, voiceActive: Bool, dictating: Bool) -> String {
        guard voiceActive else { return placeholder }
        return dictating ? "Listening… pause to send" : "Type"
    }

    /// Voice on with the words arriving in the field (study, setup): a pause sends them, as in
    /// conversation. Drills and mock interviews hear the answer themselves (voice off here) and
    /// keep the field for typing.
    nonisolated static func sendsOnPause(voiceActive: Bool, voiceMicOff: Bool, dictating: Bool, value: String) -> Bool {
        voiceActive && !voiceMicOff && dictating && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    enum RecorderSend: Equatable, Sendable { case send, stop }

    /// The recorder's Send is ready the moment the mic opens; with nothing heard yet it just stops.
    nonisolated static func recorderSend(value: String) -> RecorderSend {
        value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .stop : .send
    }

    nonisolated static func dictationNotice(speechSupported: Bool) -> String {
        speechSupported ? "" : DICTATION_UNAVAILABLE
    }

    nonisolated static func voiceNotice(voiceReady: Bool) -> String {
        voiceReady ? "" : VOICE_UNAVAILABLE
    }

    /// How the pill is drawn. Never glass: the composer is content (DESIGN.md).
    enum Style: Sendable {
        /// Page with 6% Ink and no box; the caret marks focus. Every conversation.
        case filled
        /// The AI Coach's empty chat and Chat, as ChatGPT's (design 98cd0e4): Surface inside a 1 pt Card
        /// Border hairline with a soft shadow, darkening to Control Border while the field has focus; with
        /// nothing to send, Talk in solid Ink takes Send's place (a Row circle for Send without voice).
        case surface
    }

    // MARK: Parameters

    let value: String
    let onChange: (String) -> Void
    let onSend: () -> Void
    let onStop: (() -> Void)?
    let label: String
    let placeholder: String
    let field: FocusState<Bool>.Binding?
    let busy: Bool
    let disabled: Bool
    let dictating: Bool
    let transcribing: Bool
    let onCancelDictate: (() -> Void)?
    let level: @MainActor () -> Double?
    let onDictate: () -> Void
    let onVoice: (() -> Void)?
    let voiceReady: Bool
    let actions: [ComposerAction]
    let error: String?
    let voiceActive: Bool
    let voiceMicOff: Bool
    let onMuteVoice: (() -> Void)?
    let onEndVoice: (() -> Void)?
    let voiceOrb: AnyView?
    let mode: AnyView?
    let attachment: AnyView?
    let sendEmpty: Bool
    let popover: AnyView?
    let style: Style

    /// - Parameters:
    ///   - onStop: stops the reply in progress: while `busy`, Send's slot is Stop (the web's
    ///     `.coach-stop`), and Esc stops. Without it, Send stays, disabled while busy.
    ///   - field: the host's focus for the field, to focus it itself (after removing a file or an
    ///     attachment); without it the composer keeps its own.
    ///   - level: the mic's level for the recorder's waveform: pass `{ speech.level() }`.
    ///   - transcribing: dictation has stopped and its last words are still on their way (pass
    ///     `speech.transcribing`): the recorder says so and waits, since Stop and Send would miss them.
    ///   - onCancelDictate: the recorder's Cancel, which drops the words still on their way (pass
    ///     `{ speech.abort() }`); without it Cancel presses `onDictate`.
    ///   - voiceReady: whether this device can run the voice behind `onVoice`.
    ///   - voiceMicOff: the mic is off: muted, or closed on the student's turn (typing, nothing
    ///     heard, a mic error). The toggle then shows muted, and pressing it opens the mic.
    ///   - voiceOrb: the live session's orb, centred above the composer while voice is on, as
    ///     ChatGPT's voice mode has it, with the conversation above it; its state is spoken by the host.
    ///   - mode: sits in the free space before the controls: the AI Coach's mode chip, or the
    ///     fixed mode inside a conversation (X-39).
    ///   - attachment: a row above the field (a question attached in study, the file chips).
    ///   - sendEmpty: the attachment can be sent without words.
    ///   - popover: a panel that rises from the composer (the AI Coach's question picker).
    ///   - style: the pill's look (`Style`).
    /// Without `onVoice` there is no voice button; without `actions`, no + menu.
    init(
        value: String,
        onChange: @escaping (String) -> Void,
        onSend: @escaping () -> Void,
        onStop: (() -> Void)? = nil,
        label: String,
        placeholder: String = "Ask Coach",
        field: FocusState<Bool>.Binding? = nil,
        busy: Bool = false,
        disabled: Bool = false,
        dictating: Bool = false,
        transcribing: Bool = false,
        onCancelDictate: (() -> Void)? = nil,
        level: @escaping @MainActor () -> Double? = { nil },
        onDictate: @escaping () -> Void,
        onVoice: (() -> Void)? = nil,
        voiceReady: Bool = SpeechRecognizer.speechSupported && SpeechVoice.voiceSupported,
        actions: [ComposerAction],
        error: String? = nil,
        voiceActive: Bool = false,
        voiceMicOff: Bool = false,
        onMuteVoice: (() -> Void)? = nil,
        onEndVoice: (() -> Void)? = nil,
        voiceOrb: AnyView? = nil,
        mode: AnyView? = nil,
        attachment: AnyView? = nil,
        sendEmpty: Bool = false,
        popover: AnyView? = nil,
        style: Style = .filled
    ) {
        self.value = value
        self.onChange = onChange
        self.onSend = onSend
        self.onStop = onStop
        self.label = label
        self.placeholder = placeholder
        self.field = field
        self.busy = busy
        self.disabled = disabled
        self.dictating = dictating
        self.transcribing = transcribing
        self.onCancelDictate = onCancelDictate
        self.level = level
        self.onDictate = onDictate
        self.onVoice = onVoice
        self.voiceReady = voiceReady
        self.actions = actions
        self.error = error
        self.voiceActive = voiceActive
        self.voiceMicOff = voiceMicOff
        self.onMuteVoice = onMuteVoice
        self.onEndVoice = onEndVoice
        self.voiceOrb = voiceOrb
        self.mode = mode
        self.attachment = attachment
        self.sendEmpty = sendEmpty
        self.popover = popover
        self.style = style
    }

    // MARK: State

    /// The control slots. Voice on and off share the control in each slot (mic and Mute, voice and
    /// End voice), so focus moves to the one now in its place.
    private enum Slot: Hashable { case mic, voice, stop }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var notice = ""
    /// The draft before dictation started, which Cancel brings back.
    @State private var before = ""
    @State private var selection: TextSelection?
    /// Cancel or Stop was pressed: the field gets focus back once the recorder gives way to it.
    @State private var backToField = false
    /// The slot a voice control was pressed in, focused again once voice starts or ends.
    @State private var refocus: Slot?
    @State private var sends = 0
    @FocusState private var ownFocus: Bool
    @FocusState private var controlFocus: Slot?
    @AccessibilityFocusState private var spoken: Slot?
    /// The visible height (the web's `dvh`), for the field's cap.
    @State private var viewport: CGFloat = 0
    /// The field's 24 px line, scaling with its text.
    @ScaledMetric(relativeTo: .body) private var line: CGFloat = 24

    private var focus: FocusState<Bool>.Binding { field ?? $ownFocus }
    private var controls: Controls { Self.controls(dictating: dictating, voiceActive: voiceActive) }
    private var recording: Bool { controls == .recorder }
    private var status: String { Self.status(error: error, notice: notice, recording: recording) }
    private var quiet: Bool { Self.quietStatus(error: error, notice: notice, recording: recording) }
    private var ready: Bool { Self.ready(disabled: disabled, busy: busy, sendEmpty: sendEmpty, value: value) }

    private func send() {
        guard ready else { return }
        sends += 1
        onSend()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let popover { popover.padding(.bottom, 8) }
            if controls == .voice, let voiceOrb {
                voiceOrb
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 20)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
            statusLine
            pill
        }
        .motion(Motion.reveal, value: controls == .voice)
        .frame(maxWidth: .infinity)
        // The window's (or the screen's container's) height, measured by a view as tall as it.
        .background {
            Color.clear
                .containerRelativeFrame(.vertical)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewport = $0 }
                .hidden()
                .accessibilityHidden(true)
        }
        // A pause sends the spoken words; any change (a new word, the mic closing) restarts it.
        // `ready` is in the key so a send that turns busy or disabled meanwhile cancels it (the
        // task holds this render's values; the web reads the latest at the deadline).
        .task(id: PauseKey(voiceActive: voiceActive, voiceMicOff: voiceMicOff, dictating: dictating, value: value, ready: ready)) {
            guard Self.sendsOnPause(voiceActive: voiceActive, voiceMicOff: voiceMicOff, dictating: dictating, value: value) else { return }
            try? await Task.sleep(for: Self.PAUSE_TO_SEND)
            if !Task.isCancelled { send() }
        }
        .onChange(of: recording) { _, now in
            if now {
                // Starting, focus moves to Stop.
                controlFocus = .stop
                spoken = .stop
            } else if backToField {
                // Back to the field, the caret after the words.
                backToField = false
                selection = TextSelection(insertionPoint: value.endIndex)
                if Self.focusesUnasked { focus.wrappedValue = true }
            }
        }
        .onChange(of: voiceActive) {
            guard let slot = refocus else { return }
            refocus = nil
            controlFocus = slot
            spoken = slot
        }
        .onChange(of: status) { _, new in
            if !new.isEmpty { AccessibilityNotification.Announcement(new).post() }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: sends)
    }

    private struct PauseKey: Equatable {
        var voiceActive: Bool
        var voiceMicOff: Bool
        var dictating: Bool
        var value: String
        var ready: Bool
    }

    // MARK: Status (X-38)

    /// Above the pill; each new status fades in over the last. "Listening" alone is announced
    /// without showing.
    private var statusLine: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !status.isEmpty && !quiet {
                Text(status)
                    // 13 px regular on a 20 px line (`.wsp-composer-status`).
                    .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                    .lineSpacing(20 - 13 * Self.INTER_LINE)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .padding(.bottom, 6)
                    .id(status)
                    .transition(.opacity)
            }
        }
        .motion(Motion.reveal, value: status)
    }

    // MARK: The pill

    /// The pill (`style`). Its rows: an attachment, then the field over a row of + and the mode and
    /// controls (the web's narrow layout, X-40, at every width). The recorder is one row.
    private var pill: some View {
        // 22 pt, a little squarer than a pill, as ChatGPT's composer (owner, 2026-10-23).
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 4) {
            if let attachment {
                attachment.padding(.top, 4)
            }
            if recording {
                HStack(spacing: 8) {
                    cancelButton
                    if transcribing {
                        transcribingStatus
                    } else {
                        WaveformView(heard: value, level: level)
                            .transition(.opacity)
                    }
                    stopButton
                    recorderSendButton
                }
            } else {
                // Its own row, starting at the pill's padding as on the web.
                textField
                HStack(spacing: 8) {
                    if !actions.isEmpty { actionsMenu }
                    Spacer(minLength: 0)
                    trailing
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .background { pillBackground(shape) }
        .motion(Motion.reveal, value: recording)
    }

    @ViewBuilder private func pillBackground(_ shape: RoundedRectangle) -> some View {
        switch style {
        case .filled:
            shape.fill(.page).overlay { shape.fill(Color.ink.opacity(0.06)) }
        case .surface:
            // Focus darkens the hairline to Control Border, neutral as ChatGPT's (owner, 2026-10-23:
            // no cyan ring); the caret marks the field. Same width, so focus moves nothing.
            let focused = focus.wrappedValue
            shape.fill(.surface)
                .shadow(color: Color.ink.opacity(0.06), radius: 10, y: 6)
                .overlay {
                    shape.strokeBorder(focused ? Color.controlBorder : Color.cardBorder, lineWidth: 1)
                }
        }
    }

    /// Inter's natural line height, in ems (ascender plus descender).
    nonisolated static let INTER_LINE: CGFloat = 1.21

    /// How many lines the field shows before it scrolls: as many 24 px lines (plus its 10 px
    /// padding above and below) as fit in min(192 px, 25% of the visible height), the web's
    /// `max-height: min(192px, 25dvh)`; at least one.
    nonisolated static func maxLines(viewport: CGFloat, line: CGFloat) -> Int {
        let cap = viewport > 0 ? min(192, viewport * 0.25) : 192
        return max(1, Int(((cap - 20) / max(line, 1)).rounded(.down)))
    }

    /// Grows with its input up to the web's cap; Return sends, Shift-Return starts a new line (X-23).
    private var textField: some View {
        TextField(
            label,
            text: Binding(get: { value }, set: { onChange($0) }),
            selection: $selection,
            prompt: Text(Self.placeholder(placeholder, voiceActive: voiceActive, dictating: dictating))
                // Spelled out: SwiftUI has its own `.placeholder` style.
                .foregroundStyle(Color.placeholder),
            axis: .vertical
        )
        .textFieldStyle(.plain)
        // 16 px on a 24 px line at every size, as the web's field.
        .font(.custom(TextStyle.Weight.regular.postScriptName, size: 16, relativeTo: .body))
        .lineSpacing(line - 16 * Self.INTER_LINE * line / 24)
        .foregroundStyle(.ink)
        .lineLimit(1...Self.maxLines(viewport: viewport, line: line))
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .focused(focus)
        .disabled(disabled)
        .accessibilityHint(status)
        .onKeyPress(.return, phases: [.down, .repeat]) { press in
            #if os(macOS)
            // An input method still composing (a Japanese or Chinese candidate) takes Return itself.
            if (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() == true { return .ignored }
            #endif
            if press.modifiers.contains(.shift) {
                newline()
            } else {
                send()
            }
            return .handled
        }
    }

    /// Shift-Return: a new line at the caret, replacing any selected text.
    private func newline() {
        var text = value
        var offset = text.count
        if case .selection(let range)? = selection?.indices,
           range.lowerBound >= text.startIndex, range.upperBound <= text.endIndex
        {
            offset = text.distance(from: text.startIndex, to: range.lowerBound)
            text.replaceSubrange(range, with: "\n")
        } else {
            text.append("\n")
        }
        onChange(text)
        // A "\r" before it can join the new line into one character, so the caret stops at the end.
        let caret = text.index(text.startIndex, offsetBy: offset + 1, limitedBy: text.endIndex) ?? text.endIndex
        selection = TextSelection(insertionPoint: caret)
    }

    /// The mode slot (hidden while recording) and the controls for the current state.
    @ViewBuilder private var trailing: some View {
        HStack(spacing: 8) {
            if let mode { mode }
            switch controls {
            case .voice: voiceControls
            case .idle, .recorder: idleControls
            }
        }
    }

    // MARK: Controls

    /// Dictate, voice and Send (X-26, X-30, X-24). In the AI Coach's surface style, ChatGPT's end
    /// slot: Talk as the solid Ink circle while there is nothing to send, Send (or Stop) once there is.
    @ViewBuilder private var idleControls: some View {
        let stopping = busy && onStop != nil
        let talkLast = Self.talksInSendSlot(style: style, voice: onVoice != nil, stopping: stopping, ready: ready)
        Button {
            notice = Self.dictationNotice(speechSupported: SpeechRecognizer.speechSupported)
            before = value
            if SpeechRecognizer.speechSupported { onDictate() }
        } label: {
            Image(icon: "lucide.mic")
        }
        .roundControl()
        .disabled(disabled || busy)
        .focused($controlFocus, equals: .mic)
        .accessibilityFocused($spoken, equals: .mic)
        .accessibilityLabel("Start dictation")
        .help("Start dictation")
        .composerHover()

        // Unavailable, it stays in place, dimmed, and says why on hover, focus and press (D-11).
        if let onVoice, style != .surface || talkLast {
            Button {
                notice = Self.voiceNotice(voiceReady: voiceReady)
                guard voiceReady else { return }
                refocus = .voice
                onVoice()
            } label: {
                Image(icon: "lucide.audio-lines")
            }
            // Unavailable, a Muted icon that still says why; in Send's slot, solid Ink Strong, as
            // ChatGPT's black (dark: white) voice button and the app's primary button.
            .roundControl(
                fill: talkLast && voiceReady ? .inkStrong : nil,
                border: talkLast && voiceReady ? .inkStrong : .clear,
                foreground: talkLast && voiceReady ? .onInk : voiceReady ? .ink : .muted)
            .disabled(disabled || busy)
            .focused($controlFocus, equals: .voice)
            .accessibilityFocused($spoken, equals: .voice)
            .accessibilityLabel("Start voice conversation")
            .accessibilityHint(voiceReady ? "" : Self.VOICE_UNAVAILABLE)
            .help(voiceReady ? "Start voice conversation" : Self.VOICE_UNAVAILABLE)
            .composerHover()
        }

        // While a reply comes in, Stop takes Send's place; ⌘↩ sends, Esc stops.
        if !talkLast {
        Button {
            if stopping { onStop?() } else { send() }
        } label: {
            Image(icon: stopping ? "lucide.square.fill" : "lucide.arrow-up")
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
        }
        .motion(Motion.control, value: stopping)
        // Send, the one solid Bankers' Green control; with nothing to send, its hairline only, or
        // in the surface style a Row circle with no hairline.
        .roundControl(
            fill: .brand,
            border: stopping || ready ? .brand : style == .surface ? .clear : .cardBorderHover,
            foreground: .onInk
        )
        .background(style == .surface && !stopping && !ready ? Color.row : .clear, in: .circle)
        .disabled(!stopping && !ready)
        .keyboardShortcut(stopping ? KeyboardShortcut(.escape, modifiers: []) : KeyboardShortcut(.return, modifiers: .command))
        .accessibilityLabel(stopping ? "Stop" : "Send")
        .composerHover()
        }
    }

    /// ChatGPT's end slot (the surface style with a voice button): Talk while there is nothing to
    /// send and no reply to stop.
    nonisolated static func talksInSendSlot(style: Style, voice: Bool, stopping: Bool, ready: Bool) -> Bool {
        style == .surface && voice && !stopping && !ready
    }

    /// Voice on: Mute (one name, its state as a toggle) and End voice (X-31).
    @ViewBuilder private var voiceControls: some View {
        Button {
            onMuteVoice?()
        } label: {
            Image(icon: "lucide.mic-off")
        }
        // Live, a quiet ink-tinted circle; off, solid Weak red with the Paper icon.
        .roundControl(
            fill: voiceMicOff ? .weak : Color.ink.opacity(0.10), foreground: voiceMicOff ? .page : .ink
        )
        .disabled(disabled)
        .focused($controlFocus, equals: .mic)
        .accessibilityFocused($spoken, equals: .mic)
        .accessibilityLabel("Mute microphone")
        .accessibilityAddTraits(voiceMicOff ? [.isToggle, .isSelected] : .isToggle)
        .help("Mute microphone")
        .composerHover()

        // Typing while voice is on: Send appears with the words (the keyboard's Return only starts
        // a new line on iPhone); the voice answers the typed turn aloud.
        if ready {
            Button {
                send()
            } label: {
                Image(icon: "lucide.arrow-up")
            }
            .roundControl(fill: .brand, border: .brand, foreground: .onInk)
            .keyboardShortcut(KeyboardShortcut(.return, modifiers: .command))
            .accessibilityLabel("Send")
            .help("Send")
            .composerHover()
        }

        Button {
            refocus = .voice
            onEndVoice?()
        } label: {
            Image(icon: "lucide.x")
        }
        // Solid Brand, as ChatGPT's blue End.
        .roundControl(fill: .brand, border: .brand, foreground: .onInk)
        .disabled(disabled)
        .focused($controlFocus, equals: .voice)
        .accessibilityFocused($spoken, equals: .voice)
        .accessibilityLabel("End voice")
        .help("End voice")
        .composerHover()
    }

    /// The recorder's Cancel, in the + slot: the words go, the draft comes back exactly (X-27).
    private var cancelButton: some View {
        Button {
            (onCancelDictate ?? onDictate)()
            onChange(before)
            backToField = true
        } label: {
            Image(icon: "lucide.x")
        }
        .roundControl(border: .controlBorder)
        .accessibilityLabel("Cancel dictation")
        .help("Cancel dictation")
        .composerHover()
    }

    /// Stop: the words land in the field, ready to edit.
    private var stopButton: some View {
        Button {
            onDictate()
            backToField = true
        } label: {
            Image(icon: "lucide.square.fill").font(.system(size: 14))
        }
        .roundControl(border: .controlBorder)
        .disabled(transcribing)
        .focused($controlFocus, equals: .stop)
        .accessibilityFocused($spoken, equals: .stop)
        .accessibilityLabel("Stop dictation")
        .help("Stop dictation")
        .composerHover()
    }

    /// Where the waveform was, once the mic has closed and the last words are being turned into text.
    private var transcribingStatus: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("Transcribing…")
                .textStyle(.body)
                .foregroundStyle(.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var recorderSendButton: some View {
        Button {
            switch Self.recorderSend(value: value) {
            case .send: send()
            case .stop:
                onDictate()
                backToField = true
            }
        } label: {
            Image(icon: "lucide.arrow-up")
        }
        .roundControl(fill: .brand, border: .brand, foreground: .onInk)
        .disabled(disabled || busy || transcribing)
        .accessibilityLabel("Send")
        .composerHover()
    }

    /// The + menu (X-35): the system menu, rising from the composer, with arrow keys, Escape and
    /// focus back to + built in. While the composer is busy its rows stay, dimmed, and do nothing.
    private var actionsMenu: some View {
        Menu {
            ForEach(actions, id: \.label) { item in
                Button {
                    item.action()
                } label: {
                    Label(icon: item.icon) {
                        Text(item.label)
                        if let detail = item.detail { Text(detail) }
                    }
                }
                .disabled(busy || disabled)
            }
        } label: {
            Image(icon: "lucide.plus")
                .font(.system(size: 20))
                .foregroundStyle(.ink)
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Coach actions")
        .help("Coach actions")
        .composerHover()
    }
}

// MARK: - Round controls

private extension View {
    /// The composer's 44 pt round controls (AIComposer.css) on the shared outline, so press, hover
    /// and focus are the system button's: the web's 20 px icon, no fill or border unless given.
    func roundControl(fill: Color? = nil, border: Color = .clear, foreground: Color = .ink) -> some View {
        font(.system(size: 20)).outlineButton(.circle, fill: fill, border: border, foreground: foreground)
    }
}

private extension View {
    /// The pointer's highlight on iPad, and the large content viewer at accessibility sizes (the
    /// controls keep the web's fixed 20 px icons, so this is how they read at AX sizes).
    func composerHover() -> some View {
        #if os(iOS)
        return self
            .contentShape(.hoverEffect, Circle())
            .hoverEffect(.highlight)
            .accessibilityShowsLargeContentViewer()
        #else
        return self
        #endif
    }
}

// MARK: - Files (X-37)

/// The staged files as removable chips in a wrapping row, for the composer's attachment slot.
/// Removing one clears the status notice (and, on the Mac, gives the field its focus back).
struct ComposerFileChips: View {
    @Binding var files: [CoachBridge.CoachFile]
    @Binding var notice: String
    var field: FocusState<Bool>.Binding

    var body: some View {
        if !files.isEmpty {
            // The web's flex-wrap, 6 px (AIComposer.css:394-398): removing one moves no other row.
            Flow(spacing: 6) { chips }
                .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Attached files")
        }
    }

    private var chips: some View {
        ForEach(Array(files.enumerated()), id: \.offset) { index, file in
            HStack(spacing: 2) {
                Text(file.name)
                    .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Button {
                    guard files.indices.contains(index) else { return }
                    files.remove(at: index)
                    notice = ""
                    if AIComposer.focusesUnasked { field.wrappedValue = true }
                } label: {
                    // Lucide X at 16 px.
                    Image(icon: "lucide.x")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.inkStrong)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.capsule)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove \(file.name)")
                .help("Remove \(file.name)")
                #if os(iOS)
                .hoverEffect(.highlight)
                #endif
            }
            .padding(.leading, 14)
            .frame(minHeight: 44)
            .background { Capsule().fill(.row) }
        }
    }
}

extension View {
    /// The system file importer behind the + menu's Add files row: the Chat's rules
    /// (`CoachBridge.addCoachFiles`), the refusal on the status line (`notice`), and, on the Mac,
    /// focus back to the field once files are added.
    func composerFileImporter(
        isPresented: Binding<Bool>,
        files: Binding<[CoachBridge.CoachFile]>,
        text: String,
        notice: Binding<String>,
        field: FocusState<Bool>.Binding
    ) -> some View {
        fileImporter(
            isPresented: isPresented,
            allowedContentTypes: CoachBridge.COACH_FILE_ACCEPT,
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let picked) = result, !picked.isEmpty else { return }
            let staged = files.wrappedValue
            Task { @MainActor in
                switch await CoachBridge.addCoachFiles(staged, picked: picked, text: text) {
                case .notice(let message):
                    notice.wrappedValue = message
                case .files(let next):
                    files.wrappedValue = next
                    notice.wrappedValue = ""
                    if AIComposer.focusesUnasked { field.wrappedValue = true }
                }
            }
        }
    }
}

// MARK: - Typing (X-41)

/// The calm "working on it" mark in every AI conversation: three dots that fade in turn, still
/// under Reduce Motion. `text` is shown beside them; otherwise `label` is for VoiceOver only.
struct Typing: View {
    let label: String
    var text: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One dot's opacity `t` seconds in: 0.3 → 1 → 0.3 over 1.2s, each dot 0.2s after the last.
    nonisolated static func opacity(dot: Int, at t: Double) -> Double {
        let phase = ((t - 0.2 * Double(dot)) / 1.2).truncatingRemainder(dividingBy: 1)
        return 0.3 + 0.7 * (0.5 - 0.5 * cos(2 * .pi * phase))
    }

    var body: some View {
        HStack(spacing: 8) {
            if let text {
                Text(text).textStyle(.label).foregroundStyle(.muted)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { dot in
                        Circle()
                            .fill(.iconMuted)
                            .frame(width: 6, height: 6)
                            .opacity(reduceMotion ? 0.6 : Self.opacity(dot: dot, at: t))
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        // Visible text is what VoiceOver reads; `label` stands in when there is none.
        .accessibilityLabel(text ?? label)
    }
}

// MARK: - Conversation voice (X-33)

/// What the voice loop needs from speech in (`SpeechRecognizer`), so tests can drive it.
@MainActor protocol ConversationSpeech: AnyObject {
    var listening: Bool { get }
    var transcript: String { get set }
    var error: String? { get }
    func start(from: String)
    func stop()
    /// Ends listening and drops the words still on their way.
    func abort()
    func level() -> Double?
}

extension ConversationSpeech {
    func abort() { stop() }
}

/// What the voice loop needs from speech out (`SpeechVoice`).
@MainActor protocol ConversationSpeaker: AnyObject {
    var speaking: Bool { get }
    @discardableResult func say(_ text: String, onEnd: (@MainActor () -> Void)?) -> Task<Void, Never>
    func hush()
}

extension SpeechRecognizer: ConversationSpeech {}
extension SpeechVoice: ConversationSpeaker {}

/// Voice in study and setup (the web's `useConversationVoice`): each reply is read aloud, then the
/// mic opens and the words fill the field (a pause sends them, see `AIComposer`). Mute turns off
/// only the mic; typing takes over from the mic until the next reply or a press of the mic toggle.
/// Plain dictation (voice off) never sends an unfinished draft.
///
/// A screen owns one (`@State private var audio = ConversationVoice()`), links it with
/// `.conversationVoice(audio, draft: $draft, reply: lastReply, active: …)`, shows
/// `audio.speech.listening ? audio.speech.transcript : draft` in the composer, passes the members
/// below to it, and calls `beforeSend()` as it sends.
@MainActor @Observable final class ConversationVoice {
    let speech: any ConversationSpeech
    let voice: any ConversationSpeaker

    /// Voice is on.
    private(set) var voiceActive = false
    private var muted = false
    /// Waiting on the coach: a reply being read aloud, or a sent answer not yet answered. The mic
    /// opens by itself after that, so it isn't "off".
    private var waiting = false
    @ObservationIgnored private var live = false
    /// Bumped by every new line, end and send, so a line that finishes late can't open the mic.
    @ObservationIgnored private var playback = 0
    @ObservationIgnored private var reply = ""
    /// The screen's draft; `.conversationVoice` sets it.
    @ObservationIgnored var draft: Binding<String> = .constant("")

    init(speech: any ConversationSpeech = SpeechRecognizer(), voice: any ConversationSpeaker = SpeechVoice()) {
        self.speech = speech
        self.voice = voice
    }

    /// Dictation has stopped and its last words are still on their way (the composer waits).
    var transcribing: Bool { speech.transcribing }

    /// The mic is off: muted, or closed on the student's turn.
    var voiceMicOff: Bool { voiceActive && (muted || (!waiting && !speech.listening)) }

    /// On, reading the latest reply aloud; or, with a message just sent, waiting for its reply.
    func onVoice(awaitingReply: Bool = false) {
        live = true
        voiceActive = true
        if awaitingReply { waiting = true } else { speakReply(reply) }
    }

    func onEndVoice() { end() }

    func onMuteVoice() {
        muted = !voiceMicOff
        if muted {
            stopListening()
        } else if !voice.speaking {
            waiting = false
            speech.start(from: draft.wrappedValue)
        }
    }

    /// Typing: it takes over from the mic while voice is on.
    func onChange(_ value: String) {
        // Typing takes over: the words still on their way would overwrite it.
        if live && speech.listening { speech.abort() }
        draft.wrappedValue = value
    }

    func onDictate() {
        if speech.listening {
            // The gateway's last words land a moment after the mic stops.
            Task { draft.wrappedValue = await speech.finish() }
        } else {
            voice.hush()
            speech.start(from: draft.wrappedValue)
        }
    }

    /// Before a send: while dictating, waits for the last words and puts them in the draft, so the
    /// send isn't missing them.
    func finishListening() async {
        if speech.listening { draft.wrappedValue = await speech.finish() }
    }

    func beforeSend() {
        playback += 1
        if live { waiting = true }
        speech.stop()
        voice.hush()
        speech.transcript = ""
    }

    /// A new reply: read aloud while voice is on.
    func replyChanged(_ text: String) {
        reply = text
        speakReply(text)
    }

    /// Keeps what the mic hears in the draft.
    func remember() {
        if speech.listening { draft.wrappedValue = speech.transcript }
    }

    /// Leaving the screen stops the mic and playback.
    func deactivate() { end() }

    private func speakReply(_ text: String) {
        guard live else { return }
        playback += 1
        let turn = playback
        speech.stop()
        waiting = true
        voice.say(text) { [weak self] in
            guard let self, turn == self.playback, self.live else { return }
            self.waiting = false
            // The draft as it is now. The web reopens from the draft as the reply began, which
            // drops words typed during playback (owner question; the native keeps them).
            if !self.muted { self.speech.start(from: self.draft.wrappedValue) }
        }
    }

    /// Closes the mic, keeping what it heard in the draft.
    private func stopListening() {
        if speech.listening { draft.wrappedValue = speech.transcript }
        speech.stop()
        // The gateway's last words land after the mic closes.
        if speech.transcribing { Task { draft.wrappedValue = await speech.finish() } }
    }

    private func end() {
        live = false
        playback += 1
        stopListening()
        voice.hush()
        voiceActive = false
        muted = false
        waiting = false
    }
}

extension View {
    /// Links a `ConversationVoice` to its screen: the draft, each new reply, the mic's words, and
    /// leaving (`active` false, or the screen going away).
    func conversationVoice(_ voice: ConversationVoice, draft: Binding<String>, reply: String, active: Bool = true) -> some View {
        modifier(ConversationVoiceLink(voice: voice, draft: draft, reply: reply, active: active))
    }
}

private struct ConversationVoiceLink: ViewModifier {
    let voice: ConversationVoice
    let draft: Binding<String>
    let reply: String
    let active: Bool

    private struct Heard: Equatable {
        var listening: Bool
        var transcript: String
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: active, initial: true) { _, on in
                voice.draft = draft
                if !on { voice.deactivate() }
            }
            .onChange(of: reply, initial: true) { _, text in
                voice.draft = draft
                voice.replyChanged(text)
            }
            .onChange(of: Heard(listening: voice.speech.listening, transcript: voice.speech.transcript)) {
                voice.remember()
            }
            .onDisappear { voice.deactivate() }
    }
}

#Preview {
    @Previewable @State var draft = ""
    @Previewable @State var files: [CoachBridge.CoachFile] = []
    @Previewable @State var notice = ""
    @Previewable @State var picking = false
    @Previewable @FocusState var field: Bool
    VStack(spacing: 16) {
        Spacer()
        Typing(label: "Coach is thinking")
        AIComposer(
            value: draft,
            onChange: { draft = $0; notice = "" },
            onSend: { draft = "" },
            label: "Message",
            field: $field,
            onDictate: {},
            onVoice: {},
            actions: [ComposerAction.addFiles { picking = true }, .attachQuestion {}],
            error: notice,
            attachment: files.isEmpty ? nil : AnyView(ComposerFileChips(files: $files, notice: $notice, field: $field))
        )
        .composerFileImporter(isPresented: $picking, files: $files, text: draft, notice: $notice, field: $field)
    }
    .padding(16)
    .background(.page)
}
