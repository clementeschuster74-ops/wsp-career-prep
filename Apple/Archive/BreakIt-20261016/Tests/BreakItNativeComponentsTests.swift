import Foundation
import Testing

// Break-it, area 9 (YAGNI: native components). A hand-built control that SwiftUI already has is
// redundant code (CLAUDE.md "How to work"; spec "Native components first"; break-it-plan.md "The
// YAGNI check"). These tests read the app's Swift sources through #filePath and fail, one issue per
// site, naming the file, the line and the SwiftUI replacement.
//
// The sources are plain files on disk in the macOS test host and the simulator host alike. When the
// Apple/ folder can't be found next to this file, every test is disabled with a message saying so.
//
// ALLOWLIST (changes only in a review-thread commit, each entry with its reason):
// - Shared/Design/ButtonStyles.swift, TouchTargetBorderless: a PrimitiveButtonStyle that wraps the
//   system `.borderless` Button only to give it the 44 pt target (that style ignores controlSize);
//   look, press and hover stay the system's (added in 4292150; reviews/coach-152914b.md MAJOR 1 and
//   open-findings.md name it as the shared 44 pt path of the system borderless pill).
// - Shared/Components/CoachMark.swift, CoachMarkShape: the web's stroked chat bubble and sparkles
//   (the Coach mark, which is the chat bubble) from an SVG; no SF Symbol draws it.
// - Features/Questions/PaperLboView.swift: Paper LBO's sensitivity table of selectable cells, until
//   `Grid` is tried.
// - Shared/Design/ButtonStyles.swift, OutlineButtonStyle: the one shared outline on the system
//   borderless Button (b915ccd; review ruling 16:12Z).
// - Features/Questions/FilterControls.swift, ChipLabelStyle: Label's icon and title 6 pt apart in
//   List rows, where .titleAndIcon keeps the row's icon column (review of questions 30a8bf7).
// - Features/Progress/DashboardView.swift, MeterStyle: the web's meter on the system ProgressView,
//   keeping its VoiceOver value (coordinator ruling 15:48Z).
// - Shared/Speech/Waveform.swift: live microphone levels, which no system view draws.
// - Features/Questions/QuestionBankView.swift, ChipToggleStyle: the bank's Mastered, Weak and
//   Starred toggles as the system Button in the shared outline; `.toggleStyle(.button)` drew a
//   second selected capsule over the outline (clemente 09:11Z; review of questions 63afb49).
// - Features/Resume/Editor/ResumeDesignView.swift (selectors): colour swatches and the template
//   gallery, choices no Picker can draw (break-it 791ddaf triage).
// - Shared/Components/AIComposer.swift (focus): the Coach start composer's 2 pt Focus ring, the
//   plain field's only focus mark on iPhone (design 98cd0e4; break-it 791ddaf triage).

/// The app's sources, comment-stripped, one entry per file, line numbers kept.
private enum BreakItNativeComponentsSources {
    struct File: Sendable {
        /// Relative to Apple/, e.g. "Shared/Design/ButtonStyles.swift".
        let path: String
        /// Source lines with `//` comments removed; index + 1 is the line number.
        let lines: [String]
    }

    struct Allowed: Sendable {
        /// Suffix of the relative path.
        let file: String
        /// The type the entry covers; nil covers the whole file.
        let type: String?
        let reason: String
    }

    static let folders = ["App", "Features", "Platform", "Shared"]

    /// Apple/, found by walking up from this file; nil when the sources aren't on disk.
    static let root: URL? = {
        let fm = FileManager.default
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            if folders.allSatisfy({ fm.fileExists(atPath: dir.appendingPathComponent($0).path) }) { return dir }
            dir = dir.deletingLastPathComponent()
        }
        return nil
    }()

    static let found = root != nil
    static let skip: Comment = "the Apple/ source folder (App, Features, Platform, Shared) was not found by walking up from this test file's #filePath"

    static let files: [File] = {
        guard let root else { return [] }
        let fm = FileManager.default
        var out: [File] = []
        for folder in folders {
            let base = root.appendingPathComponent(folder)
            guard let walk = fm.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in walk where url.pathExtension == "swift" {
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                let lines = text.components(separatedBy: "\n").map {
                    $0.replacingOccurrences(of: "(^|\\s)//.*$", with: "", options: .regularExpression)
                }
                out.append(File(path: String(url.path.dropFirst(root.path.count + 1)), lines: lines))
            }
        }
        return out.sorted { $0.path < $1.path }
    }()

    static func file(_ suffix: String) -> File? { files.first { $0.path.hasSuffix(suffix) } }

    /// The capture groups of the first match of `pattern` in `text` (group 0 first), or nil.
    static func captures(_ pattern: String, in text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let whole = NSRange(text.startIndex..., in: text)
        guard let m = re.firstMatch(in: text, range: whole) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            Range(m.range(at: i), in: text).map { String(text[$0]) } ?? ""
        }
    }

    static func has(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    /// The brace-balanced block that starts on line index `start` (at most `limit` lines).
    static func block(_ lines: [String], from start: Int, limit: Int = 80) -> String {
        var depth = 0
        var opened = false
        var out: [String] = []
        for j in start..<min(lines.count, start + limit) {
            out.append(lines[j])
            var inString = false
            var previous: Character = " "
            for ch in lines[j] {
                if ch == "\"" && previous != "\\" {
                    inString.toggle()
                } else if !inString {
                    if ch == "{" { depth += 1; opened = true } else if ch == "}" { depth -= 1 }
                }
                previous = ch
            }
            if opened && depth <= 0 { break }
        }
        return out.joined(separator: "\n")
    }

    static func allowed(_ list: [Allowed], file: String, type: String? = nil) -> Bool {
        list.contains { file.hasSuffix($0.file) && ($0.type == nil || $0.type == type) }
    }

    /// Hand-rolled selectors: a ForEach of buttons or chips that mark one as selected, or an
    /// HStack/VStack/ZStack holding two or more Buttons, a capsule or rounded fill and a selected
    /// state. Returns "path:line" pairs for the files given.
    static func selectorRows(in files: [File], allowing list: [Allowed]) -> [(file: String, line: Int, kind: String)] {
        var out: [(file: String, line: Int, kind: String)] = []
        for f in files where !allowed(list, file: f.path) {
            for (i, text) in f.lines.enumerated() {
                if has("\\bForEach\\b", in: text) {
                    let body = block(f.lines, from: i)
                    if has("\\bButton\\b|onTapGesture|[cC]hip\\(|[tT]ab\\(|[sS]egment\\(", in: body),
                       has("\\b(selected|chosen|isSelected|isOn)\\b", in: body) {
                        out.append((f.path, i + 1, "a ForEach of buttons or chips marking one as selected"))
                    }
                } else if has("\\b(HStack|VStack|ZStack|LazyHStack)\\b.*\\{", in: text) {
                    let body = block(f.lines, from: i)
                    let buttons = (try? NSRegularExpression(pattern: "\\bButton\\b"))?.numberOfMatches(in: body, range: NSRange(body.startIndex..., in: body)) ?? 0
                    if buttons >= 2,
                       has("\\b(selected|chosen|isSelected|mode)\\b", in: body),
                       has("Capsule|RoundedRectangle", in: body) {
                        out.append((f.path, i + 1, "a stack of buttons with a selected capsule or fill"))
                    }
                }
            }
        }
        return out
    }
}

struct BreakItNativeComponentsTests {
    private typealias Src = BreakItNativeComponentsSources

    private static let styleProtocols = [
        "ButtonStyle", "PrimitiveButtonStyle", "ToggleStyle", "PickerStyle", "LabelStyle", "GroupBoxStyle",
        "DisclosureGroupStyle", "ProgressViewStyle", "GaugeStyle", "MenuStyle", "TextFieldStyle",
    ]

    private static func replacement(for proto: String) -> String {
        switch proto {
        case "ButtonStyle", "PrimitiveButtonStyle":
            "a system Button with .buttonStyle(.bordered, .borderedProminent, .borderless or .plain), .buttonBorderShape(.capsule), .tint and .controlSize; hover, press and the focus ring come from the system"
        case "ToggleStyle": "Toggle with .toggleStyle(.button) or .toggleStyle(.switch), tinted"
        case "PickerStyle": "Picker with .pickerStyle(.segmented), .menu or .inline"
        case "LabelStyle": "Label with the built-in .labelStyle(.titleAndIcon) or .iconOnly"
        case "GroupBoxStyle": "GroupBox, or a Section in a Form"
        case "DisclosureGroupStyle": "the system DisclosureGroup"
        case "ProgressViewStyle", "GaugeStyle": "ProgressView or Gauge with a built-in style"
        case "MenuStyle": "Menu with a built-in .menuStyle"
        default: "TextField with .textFieldStyle(.roundedBorder) or .plain"
        }
    }

    // Allowlist: see the header.
    private static let styleAllowlist = [
        BreakItNativeComponentsSources.Allowed(
            file: "Shared/Design/ButtonStyles.swift", type: "TouchTargetBorderless",
            reason: "wraps the system .borderless Button only to give it the 44 pt target (4292150; reviews/coach-152914b.md MAJOR 1)"),
        BreakItNativeComponentsSources.Allowed(
            file: "Shared/Design/ButtonStyles.swift", type: "OutlineButtonStyle",
            reason: "the one shared outline (b915ccd, review ruling 16:12Z): the system .borderless Button with the web's hairline, fill and touch size on its label; press, hover and focus stay the system's"),
        BreakItNativeComponentsSources.Allowed(
            file: "Features/Questions/FilterControls.swift", type: "ChipLabelStyle",
            reason: "Label's own icon and title 6 pt apart; in a List row .titleAndIcon keeps the row's wide icon column (review of questions 30a8bf7)"),
        BreakItNativeComponentsSources.Allowed(
            file: "Shared/Design/MeterStyle.swift", type: "MeterStyle",
            reason: "the web's 6 pt meter on the system ProgressView, which keeps its value for VoiceOver (coordinator ruling 15:48Z; home 552d356; moved to Shared by P-29)"),
        BreakItNativeComponentsSources.Allowed(
            file: "Shared/Design/ButtonStyles.swift", type: "Prominent",
            reason: "the system .borderedProminent Button with its label colour set inside the label, which the Mac's bezel otherwise overrides (P-05, accepted 22:35Z)"),
        BreakItNativeComponentsSources.Allowed(
            file: "Features/Questions/QuestionBankView.swift", type: "ChipToggleStyle",
            reason: "the bank's state toggles as the system Button in the shared outline, keeping the toggle trait; .toggleStyle(.button) drew a second capsule (clemente 09:11Z; review of questions 63afb49)"),
    ]

    /// BREAKS: a custom `ButtonStyle`, `PrimitiveButtonStyle`, `ToggleStyle`, `PickerStyle`,
    /// `LabelStyle` or `GroupBoxStyle` (and the other `*Style` protocols) is hand-built chrome that
    /// the system control already gives, so it is redundant code and risks the fidelity bugs the
    /// reviews keep finding (hover, press, focus ring, the Mac's push-button look).
    /// STEPS: scan App, Features, Platform, Shared for `struct/class/enum/extension X: ...Style`.
    /// EXPECTED: none, except the allowlisted styles. The system `Button` with
    /// `.buttonStyle(.bordered / .borderless / .plain)`, `.buttonBorderShape(.capsule)`, `.tint` and
    /// `.controlSize` replaces them (break-it-plan.md "The YAGNI check"; CLAUDE.md "How to work";
    /// open-findings: ChipStyle, TopRowStyle, outlinedPill, SignDisclosureStyle were all removed as YAGNI).
    /// SUSPECT today: Apple/Platform/Sidebar.swift:689 (PanelRowStyle),
    /// Apple/Shared/Components/AIComposer.swift:631 (RoundControl),
    /// Apple/Shared/Components/VoiceView.swift:225 (OrbButtonStyle).
    @Test(.enabled(if: BreakItNativeComponentsSources.found, BreakItNativeComponentsSources.skip))
    func noCustomControlStyleConformances() {
        let kinds = Self.styleProtocols.joined(separator: "|")
        let pattern = "\\b(?:struct|class|enum|extension)\\s+(\\w+)[^{]*:[^{]*\\b(\(kinds))\\b"
        var found = 0
        for f in Src.files {
            for (i, text) in f.lines.enumerated() {
                guard let c = Src.captures(pattern, in: text), c.count == 3 else { continue }
                found += 1
                if Src.allowed(Self.styleAllowlist, file: f.path, type: c[1]) { continue }
                Issue.record("Apple/\(f.path):\(i + 1): custom \(c[2]) \(c[1]). Use \(Self.replacement(for: c[2])).")
            }
        }
        #expect(found > 0, "the scan found no style conformance at all, not even the allowlisted one: the pattern or the source walk is broken")
    }

    /// BREAKS: a focus ring drawn by hand (an `.overlay` stroke tied to `isFocused` or a
    /// `@FocusState`, or the Progress Green `.focus` token used as a stroke or fill) duplicates the
    /// system focus ring, which a plain `Button`/`Toggle`/`Picker` draws itself on the Mac and iPad.
    /// STEPS: scan for `stroke`/`strokeBorder` lines with a `...Focused` flag or the `.focus` colour
    /// in the line or the four before it, and for `fill(... .focus)`.
    /// EXPECTED: none. Use the system control and its own focus effect (drop `.focusEffectDisabled()`
    /// and the overlay); the web's ring is the system's (DESIGN.md focus: 2 pt Progress Green is
    /// the app tint via `.tint`, spec "Native components first").
    /// SUSPECT today: Apple/Platform/Sidebar.swift:718, Apple/Shared/Components/AIComposer.swift:672,
    /// Apple/Shared/Components/VoiceView.swift:165, Apple/Shared/Components/ChapterTabs.swift:258,
    /// Apple/Features/Mock/MockQuestionCard.swift:208, Apple/Features/Questions/QuestionDetailView.swift:1821.
    @Test(.enabled(if: BreakItNativeComponentsSources.found, BreakItNativeComponentsSources.skip))
    func noHandDrawnFocusRings() {
        for f in Src.files where !Src.allowed(Self.focusAllowlist, file: f.path) {
            for (i, text) in f.lines.enumerated() {
                let drawsStroke = Src.has("\\b(stroke|strokeBorder)\\(", in: text)
                let context = f.lines[max(0, i - 4)...i].joined(separator: "\n")
                let ringed = drawsStroke && Src.has("\\b\\w*Focused\\b|@FocusState|\\.focus\\b", in: context)
                let filled = Src.has("\\bfill\\(.*\\.focus\\b", in: text)
                guard ringed || filled else { continue }
                Issue.record("Apple/\(f.path):\(i + 1): hand-drawn focus indicator (`\(text.trimmingCharacters(in: .whitespaces))`). Use the system focus ring of a plain Button/Toggle/Picker (remove .focusEffectDisabled() and the overlay), or .focusable() with the system effect.")
            }
        }
    }

    private static let selectorAllowlist = [
        BreakItNativeComponentsSources.Allowed(
            file: "Features/Questions/PaperLboView.swift", type: nil,
            reason: "Paper LBO's sensitivity table of selectable cells, until Grid is tried"),
        BreakItNativeComponentsSources.Allowed(
            file: "Features/Resume/Editor/ResumeDesignView.swift", type: nil,
            reason: "the web's colour swatches and template gallery: choices drawn as colours and rendered pages, which a segmented or menu Picker can't show; each is a Button with the selected trait (break-it 791ddaf triage)"),
    ]

    /// Owner-approved focus indicators (each with its reason).
    private static let focusAllowlist = [
        BreakItNativeComponentsSources.Allowed(
            file: "Shared/Components/AIComposer.swift", type: nil,
            reason: "the AI Coach start composer's 2 pt Focus ring (surface style, design 98cd0e4, accepted in review): a plain text field has no system ring on iPhone, so it is the field's only focus mark besides the caret (break-it 791ddaf triage)"),
    ]

    /// BREAKS: a tab or segmented row built from Buttons (a `ForEach` of chips or buttons that mark
    /// one as selected, or a stack of Buttons with a capsule fill) is what `Picker(.segmented)`,
    /// `Picker(.menu)` or `TabView` already are, with the arrow keys, VoiceOver's selected trait and
    /// the focus ring for free.
    /// STEPS: scan for such rows outside the Paper LBO table.
    /// EXPECTED: none. The web's topic tablist (src/components/home/ChapterTabs.tsx:29) is a
    /// `Picker` (`.segmented` where it fits, `.menu` otherwise), as the Questions view tabs and the
    /// Coach switch already are (QuestionBankView.swift:548, CoachStartView.swift:185).
    /// SUSPECT today: Apple/Shared/Components/ChapterTabs.swift:149 (the iPad and Mac chip row with a
    /// matchedGeometryEffect highlight, roving focus and a hand-drawn ring).
    @Test(.enabled(if: BreakItNativeComponentsSources.found, BreakItNativeComponentsSources.skip))
    func noHandRolledTabOrSegmentedRows() {
        for hit in Src.selectorRows(in: Src.files, allowing: Self.selectorAllowlist) {
            Issue.record("Apple/\(hit.file):\(hit.line): hand-rolled selector (\(hit.kind)). Use Picker with .pickerStyle(.segmented) (or .menu when the choices don't fit), or TabView for pages; List(selection:) or Toggle(.button) for multi-select.")
        }
    }

    /// GUARD for backlog row 9 ("The Chat / Study mode switch is a SwiftUI Picker (segmented), not a
    /// hand-built capsule; NativeComponentsTests catches a custom capsule switch"). Passes today.
    /// EXPECTED: CoachStartView builds the switch as `Picker` with `.pickerStyle(.segmented)` and has
    /// no stack of Buttons with a capsule fill (web: CoachSwitch.tsx, C-02).
    /// SUSPECT if it fails: Apple/Features/Coach/CoachStartView.swift:185.
    @Test(.enabled(if: BreakItNativeComponentsSources.found, BreakItNativeComponentsSources.skip))
    func chatStudySwitchIsASegmentedPickerNotACapsuleOfButtons() throws {
        let f = try #require(Src.file("Features/Coach/CoachStartView.swift"), "CoachStartView.swift not found")
        let all = f.lines.joined(separator: "\n")
        #expect(Src.has("\\bPicker\\(", in: all) && all.contains(".pickerStyle(.segmented)"),
                "Apple/\(f.path): the Chat / Study switch is no longer a segmented Picker. Use Picker(...).pickerStyle(.segmented).")
        for hit in Src.selectorRows(in: [f], allowing: []) {
            Issue.record("Apple/\(hit.file):\(hit.line): hand-built switch (\(hit.kind)). Use Picker with .pickerStyle(.segmented).")
        }
    }

    /// GUARD for clemente's design direction (2026-10-16, "too much liquid glass, we want a clear
    /// design direction"): Liquid Glass is the system chrome's alone (tab bar, toolbars, sheets and
    /// popovers draw it themselves). Content cards, rows, panels and the buttons in them are the
    /// web's flat surfaces (Card + Card Border, `outlineButton`, `pillButton`), so no view asks for
    /// glass itself.
    /// STEPS: scan App, Features, Platform, Shared for `.glassEffect`, `GlassEffectContainer`,
    /// `.glassEffectID`, `.buttonStyle(.glass…)` and `Glass.` values.
    /// EXPECTED: none. SUSPECT today: ChatView.swift Jump to latest (`.glass`), QuestionDetailView.swift
    /// Next in the steps bar (`.glassProminent`).
    @Test(.enabled(if: BreakItNativeComponentsSources.found, BreakItNativeComponentsSources.skip))
    func noGlassOutsideSystemChrome() {
        let glass = "\\.glassEffect\\b|\\bGlassEffectContainer\\b|\\.glassEffectID\\b|buttonStyle\\(\\s*\\.glass|\\bGlass\\.(regular|clear|identity)\\b"
        for f in Src.files {
            for (i, line) in f.lines.enumerated() where Src.has(glass, in: line) {
                Issue.record("Apple/\(f.path):\(i + 1): asks for Liquid Glass in content. Glass is the system chrome's only; use the web's flat surface (Card + Card Border, outlineButton, or pillButton).")
            }
        }
    }

    // Allowlist: the Coach mark (which is the chat bubble) and Paper LBO's table; see the header.
    private static let drawingAllowlist = [
        BreakItNativeComponentsSources.Allowed(
            file: "Shared/Components/CoachMark.swift", type: nil,
            reason: "the web's stroked chat bubble and sparkles from an SVG; no SF Symbol draws the Coach mark"),
        BreakItNativeComponentsSources.Allowed(
            file: "Features/Questions/PaperLboView.swift", type: nil,
            reason: "Paper LBO's table, until Grid is tried"),
        BreakItNativeComponentsSources.Allowed(
            file: "Shared/Speech/Waveform.swift", type: nil,
            reason: "live microphone level bars; no system view draws live audio levels, and Swift Charts would be more code"),
    ]

    /// BREAKS: a `Canvas` or a custom `Shape` conformance draws what a system view already draws
    /// (an SF Symbol, `Capsule`/`RoundedRectangle`/`Circle`, `ProgressView`, `Gauge`, Swift Charts),
    /// so it is hand-built chrome with its own accessibility, Dynamic Type and dark-mode burden.
    /// STEPS: scan for `Canvas {`/`Canvas(` and `struct/class/enum X: Shape/InsettableShape`.
    /// EXPECTED: none outside the allowlist (Coach mark, chat bubble, Paper LBO table, live Waveform). A new
    /// entry needs a review-thread commit with the reason SwiftUI has no equivalent.
    /// SUSPECT today: Apple/Shared/Components/MetaIcons.swift:230 (MarkShape) and :327
    /// (DifficultyBar; use SF Symbols, or Gauge/ProgressView).
    @Test(.enabled(if: BreakItNativeComponentsSources.found, BreakItNativeComponentsSources.skip))
    func noCanvasOrCustomShapeOutsideTheAllowlist() {
        let shape = "\\b(?:struct|class|enum|extension)\\s+(\\w+)[^{]*:[^{]*\\b(Shape|InsettableShape)\\b"
        for f in Src.files {
            for (i, text) in f.lines.enumerated() {
                if let c = Src.captures(shape, in: text), c.count == 3 {
                    if Src.allowed(Self.drawingAllowlist, file: f.path, type: c[1]) { continue }
                    Issue.record("Apple/\(f.path):\(i + 1): custom \(c[2]) \(c[1]). Use an SF Symbol (Image(systemName:)) or the built-in Capsule, RoundedRectangle or Circle; Gauge or ProgressView for a level.")
                } else if Src.has("\\bCanvas\\s*[({]", in: text) {
                    if Src.allowed(Self.drawingAllowlist, file: f.path) { continue }
                    Issue.record("Apple/\(f.path):\(i + 1): Canvas drawing. Use Swift Charts (BarMark/RuleMark), ProgressView/Gauge, or an SF Symbol with .symbolEffect.")
                }
            }
        }
    }
}
