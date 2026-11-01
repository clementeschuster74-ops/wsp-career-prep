import PDFKit
import SwiftUI

// resume-builder/app/app.js `renderDesignControls`, `applyResumePresentation` and the template
// gallery (app.js:1099-1290, design.json, presentation.mjs `resolveDesign`) as the design
// prototype's Design tab (design/ResumeDesign.dc.html): a system Form whose sections are the web's
// collapsible groups, in its order and with its labels, every group open but "More typography".
// Each control shows the value the resume renders with: the template's own value until the
// student sets one (`resolved`). Each change is one undoable step, as on the web.
//
// Controls (rb-notes "ResumeDesign"): the web's selects are menu rows opening the web's own menu
// (`MenuRow`, no Liquid Glass, owner 2026-10-31); Name case, Contact
// separator and List style are segmented (a menu where their words won't fit the row, at a narrow
// width or a larger text size); the web's slider and number field are one Stepper showing the exact value, at the
// web's steps and limits, spacing stored in points and shown in inches as the web shows it; the
// two switches are Toggles; "Show work experience by" is an inline Picker with the web's little
// diagrams; the role styles are button-style Toggles, Normal clearing them. The web's hidden hints
// show as footnotes. Reset formatting resets at once, as on the web; Undo brings it back.
//
// Pinned at the top: the engine's own render of the page (`ResumeRenderedPage`), the template's
// name, font and accent, and Templates, which opens the web's gallery as a sheet (a side sheet
// on the web; HIG) of the four templates, each rendered with the student's resume, one render at a
// time and the last few kept (`ResumePageRenders`).
//
// Custom views, where SwiftUI has none: the color swatches (`ResumeColorRow`, Buttons drawing the
// web's 11 colors beside the system ColorPicker) and the rendered page (PDFKit's page image, the
// library's sketch until it arrives).

struct ResumeDesignView: View {
    @State private var library = ResumeLibrary.shared
    @State private var choosingTemplate = false
    /// The web's open groups: all but "More typography".
    @State private var open: Set<String> = Set(Self.groups.dropLast().map(\.name))
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.resumeReport) private var report
    @Environment(\.dynamicTypeSize) private var typeSize

    init() {}

    /// The web's groups, in its order.
    static let groups: [(name: String, keys: [String])] = [
        ("Typography", ["paper", "font", "fontSize", "lineHeight", "marginX", "marginY", "accentColor", "linkColor", "nameCase", "delimiter", "bulletStyle", "dateStyle"]),
        ("Vertical spacing", ["sectionGap", "contactGap", "sectionAfter", "entryGap", "detailGap", "roleGap", "bulletGap"]),
        ("Horizontal spacing", ["contactSpacing", "bulletIndent", "subBulletIndent"]),
        ("Personal information", ["groupWorkPreferences"]),
        ("Work experience", ["experienceGrouping", "roleStyle"]),
        ("Education", ["educationCurrentDate"]),
        ("More typography", ["nameSize", "contactSize", "sectionSize", "headerAlign", "headingCase", "headingLine", "bulletAlign"]),
    ]

    /// The web's labels where they differ from design.json's.
    static let labels = [
        "paper": "Paper", "fontSize": "Font size", "marginX": "Side margins", "marginY": "Top & bottom",
        "accentColor": "Accent color", "linkColor": "Link color", "nameCase": "Name case", "delimiter": "Contact separator",
        "dateStyle": "Date format", "sectionGap": "Between sections", "contactGap": "Name to contact details",
        "sectionAfter": "Section title to content", "entryGap": "Between entries", "detailGap": "Between details",
        "roleGap": "Role to bullet points", "bulletGap": "Between bullet points", "contactSpacing": "Between contact details",
    ]

    /// The web's hints.
    static let hints = [
        "sectionGap": "Space before each section heading.", "contactGap": "Space below your name.",
        "sectionAfter": "Space below a section heading.", "entryGap": "Space between activities or positions.",
        "detailGap": "Space between education or skills details.", "roleGap": "Space below a position title.",
        "bulletGap": "Space between bullet points.", "contactSpacing": "Extra space on each side of a header separator.",
        "groupWorkPreferences": "Show work preferences on their own header line. Add them under Resume → Personal information.",
        "educationCurrentDate": "Display the current month for ongoing education. Your saved dates stay unchanged.",
    ]

    /// design.json's option order (the engine's JSON arrives as an unordered object).
    static let optionOrder = [
        "paper": ["letter", "a4"], "font": ["garamond", "times", "georgia", "arial", "verdana", "courier"],
        "roleStyle": ["normal", "italic", "bold", "underline", "strike"], "headerAlign": ["auto", "left", "center", "right"],
        "nameCase": ["original", "capitalize", "upper", "lower"], "headingCase": ["auto", "original", "upper"],
        "headingLine": ["solid", "none"], "delimiter": ["bar", "dot", "dash", "diamond", "floral", "none"],
        "dateStyle": ["original", "long", "short", "numeric", "dotted", "shortYear", "slash", "year"],
        "bulletStyle": ["square", "disc", "circle", "dash", "number", "none"], "bulletAlign": ["justify", "left"],
        "experienceGrouping": ["organization", "position"],
    ]

    /// The segmented choices' faces and VoiceOver names.
    static let segments: [String: [String: (face: String, name: String)]] = [
        "delimiter": ["bar": ("|", "Vertical bar"), "dot": ("•", "Dot"), "dash": ("–", "Dash"), "diamond": ("◇", "Diamond"),
                      "floral": ("❖", "Floral diamond"), "none": ("None", "None")],
        "bulletStyle": ["square": ("▪", "Square"), "disc": ("•", "Bullet"), "circle": ("○", "Circle"), "dash": ("–", "Dash"),
                        "number": ("1.", "Numbered"), "none": ("None", "None")],
        "nameCase": ["original": ("As written", "As written"), "capitalize": ("Capitalize", "Capitalize"),
                     "upper": ("Uppercase", "Uppercase"), "lower": ("Lowercase", "Lowercase")],
    ]

    /// `TEMPLATE_CHOICES`.
    static let templates: [(id: String, name: String, detail: String)] = [
        ("classic", "Finance", "Traditional serif · centered header"),
        ("modern", "Modern", "Clean type · open section headings"),
        ("compact", "Compact", "Tighter spacing · more room for experience"),
        ("workday", "Workday", "Simple hierarchy · understated details"),
    ]

    static let roleKeys: [(key: String, style: String)] = [
        ("roleBold", "bold"), ("roleItalic", "italic"), ("roleUnderline", "underline"), ("roleStrike", "strike"),
    ]

    /// The accents' colors (`resolveDesign`) and names.
    static let accents = [
        "ink": ("#303030", "Ink"), "primary-blue": ("#0B8ECC", "Blue"), "program-blue": ("#203766", "Navy"),
        "corporate-slate": ("#22384E", "Slate"), "orange": ("#FF501A", "Orange"),
    ]

    /// A group's first row opens and closes it with a plus and a minus, the same marks the Resume
    /// tab's section rows use, in place of the system chevron (clemente, 2026-10-18). The whole row
    /// is the button; VoiceOver hears the name with Expanded or Collapsed.
    private func groupHeader(_ name: String) -> some View {
        let expanded = open.contains(name)
        return Button {
            withAnimation(reduceMotion ? nil : Motion.reveal) {
                if expanded { open.remove(name) } else { open.insert(name) }
            }
        } label: {
            HStack {
                Text(name)
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
                Spacer(minLength: 12)
                Image(icon: expanded ? "lucide.minus" : "lucide.plus")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
    }

    var body: some View {
        if let engine = library.engine, let resume = library.current {
            let fields = engine.designFields
            let format = Self.resolved(resume["presentation"], template: engine.template, fields: fields)
            Form {
                ForEach(Self.groups, id: \.name) { group in
                    Section {
                        groupHeader(group.name)
                        if open.contains(group.name) {
                            ForEach(group.keys, id: \.self) { key in
                                if fields[key]?.fields != nil {
                                    row(key, format: format, fields: fields, engine: engine)
                                }
                            }
                        }
                    }
                    .listRowBackground(Color.card)
                }
                Section {
                    Button("Reset formatting", role: .destructive) { change { try library.resetFormatting() } }
                        .font(.inter(.medium, size: 16, relativeTo: .body))
                        .listRowBackground(Color.card)
                }
            }
            .font(.inter(.regular, size: 16, relativeTo: .body))
            // The groups 16 pt apart and 12 pt under the header, as the Review tab's cards sit.
            #if os(iOS)
            .listSectionSpacing(Space.base)
            #endif
            .contentMargins(.top, Space.snug, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(.page)
            .safeAreaInset(edge: .top, spacing: 0) { header(resume, format: format, fields: fields) }
            .sheet(isPresented: $choosingTemplate) { ResumeTemplateSheet() }
        }
    }

    // MARK: Header

    private func header(_ resume: JSONValue, format: [String: JSONValue], fields: JSONValue) -> some View {
        let preset = Self.preset(resume["presentation"])
        let name = Self.templates.first(where: { $0.id == preset })?.name ?? "Wall Street Prep"
        let font = fields["font"]?["options"]?[format["font"]?.textValue ?? ""]?.textValue ?? ""
        let size = Self.display("fontSize", format["fontSize"], fields: fields)
        return HStack(spacing: 12) {
            ResumeRenderedPage(resume: resume)
                .frame(width: 72)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(name) template")
                    .font(.inter(.semibold, size: 16, relativeTo: .headline))
                    .foregroundStyle(.inkStrong)
                Text(verbatim: "\(font) · \(size)")
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
                Text(verbatim: "\(Self.accentName(resume["presentation"])) accent")
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
            }
            Spacer(minLength: 0)
            Button { choosingTemplate = true } label: {
                if typeSize.isAccessibilitySize {
                    Label("Templates", icon: "web.rb-templates").labelStyle(.iconOnly)
                } else {
                    // Never broken mid-word; the template's name beside it wraps instead.
                    Label("Templates", icon: "web.rb-templates").fixedSize()
                }
            }
            .outlineButton()
            .font(.inter(.medium, size: 15, relativeTo: .subheadline))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.page)
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: Rows

    @ViewBuilder
    private func row(_ key: String, format: [String: JSONValue], fields: JSONValue, engine: ResumeLibrary.Engine) -> some View {
        let field = fields[key] ?? .null
        let label = Self.labels[key] ?? field.text("label")
        if key == "groupWorkPreferences" || key == "educationCurrentDate" {
            Toggle(isOn: Binding(get: { format[key]?.textValue == "on" }, set: { set(key, .string($0 ? "on" : "off")) })) {
                described(label, Self.hints[key])
            }
        } else if key == "experienceGrouping" {
            grouping(label, format: format, field: field)
        } else if key == "roleStyle" {
            roleStyles(format: format, fields: fields)
        } else if field["color"]?.flagValue == true {
            ResumeColorRow(label: label, value: format[key]?.textValue ?? field.text("default")) { set(key, .string($0)) }
        } else if field["options"]?.fields != nil {
            let options = Self.options(key, fields: fields, fonts: engine.fonts, delimiters: engine.contactDelimiters)
            // headerAlign shows the student's own choice, "Template default" until then (the web).
            let value = key == "headerAlign"
                ? library.current?["presentation"]?["format"]?["headerAlign"]?.textValue ?? "auto"
                : format[key]?.textValue ?? ""
            let selection = Binding(get: { value }, set: { set(key, .string($0)) })
            if let faces = Self.segments[key] {
                ResumeFaceRow(label: label, options: options, faces: faces, selection: selection)
            } else {
                MenuRow(title: label, value: options.first { $0.id == value }?.label ?? value,
                              items: options.map { option in
                                  ActionMenuItem(label: option.label, selected: option.id == value) { selection.wrappedValue = option.id }
                              })
                              // As tall as the stepper rows beside it; the row still taps at 44 pt.
                              .padding(.vertical, -7)
                if key == "dateStyle", value == "shortYear" {
                    Text("Two-digit years may not read in ATS parsers.")
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
                        .foregroundStyle(.muted)
                }
            }
        } else if case .number(let min) = field["min"], case .number(let max) = field["max"], case .number(let step) = field["step"] {
            let shown = Self.display(key, format[key], fields: fields)
            Stepper(value: Binding(
                get: { Self.number(format[key]) ?? min },
                set: { set(key, .number(Swift.min(max, Swift.max(min, ($0 * 1_000_000).rounded() / 1_000_000)))) }
            ), in: min...max, step: step) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    described(label, Self.hints[key])
                    Spacer(minLength: 0)
                    Text(verbatim: shown)
                        .monospacedDigit()
                        .foregroundStyle(.cardBody)
                }
            }
            .accessibilityValue(Text(verbatim: shown))
        }
    }

    private func described(_ label: String, _ hint: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
            if let hint {
                Text(hint)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
            }
        }
    }

    /// "Show work experience by", with the web's diagrams.
    @ViewBuilder private func grouping(_ label: String, format: [String: JSONValue], field: JSONValue) -> some View {
        Text(label)
        Picker(label, selection: Binding(get: { format["experienceGrouping"]?.textValue ?? "position" },
                                         set: { set("experienceGrouping", .string($0)) })) {
            ForEach(Self.optionOrder["experienceGrouping"] ?? [], id: \.self) { id in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: field["options"]?[id]?.textValue ?? id)
                    SwiftUI.Group {
                        if id == "organization" {
                            Text("**Organization**\nPosition  *Dates*\nAnother position  *Dates*")
                        } else {
                            Text("**Organization  *Dates***\nPosition\n**Organization  *Dates***\nAnother position")
                        }
                    }
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
                    .accessibilityHidden(true)
                }
                .accessibilityHint(id == "organization" ? "Combine positions under one employer." : "Show each position with its employer.")
                .tag(id)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }

    /// "Role description font style": Normal, then each mark as its own toggle, drawn in its style.
    private func roleStyles(format: [String: JSONValue], fields: JSONValue) -> some View {
        let marked = Self.roleKeys.filter { format[$0.key] == .number(1) }.map(\.key)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Role description font style")
            Flow(spacing: 8) {
                Toggle("Normal", isOn: Binding(get: { marked.isEmpty }, set: { _ in change { try library.clearRoleStyle() } }))
                    .outlineButton(fill: marked.isEmpty ? .row : nil, border: marked.isEmpty ? .ink : .cardBorderHover)
                ForEach(Self.roleKeys, id: \.key) { role in
                    let on = marked.contains(role.key)
                    Toggle(isOn: Binding(get: { on }, set: { set(role.key, .number($0 ? 1 : 0)) })) {
                        Text(verbatim: fields[role.key]?.text("label") ?? role.style)
                            .bold(role.style == "bold")
                            .italic(role.style == "italic")
                            .underline(role.style == "underline")
                            .strikethrough(role.style == "strike")
                    }
                    // The shared outline (44 pt on iOS); on reads as a filled pill with an ink edge.
                    .outlineButton(fill: on ? .row : nil, border: on ? .ink : .cardBorderHover)
                }
            }
            .toggleStyle(.button)
            Text("Combine styles, or choose Normal to clear them.")
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
        }
    }

    // MARK: Changes

    private func set(_ key: String, _ value: JSONValue) {
        change { try library.setFormatting(key, value) }
    }

    private func change(_ action: () throws -> Void) {
        do { try action() } catch { report(error.localizedDescription) }
    }

    // MARK: Rules

    /// `resumePresentation`'s preset: a known one, else classic.
    static func preset(_ presentation: JSONValue?) -> String {
        let preset = presentation?.text("preset") ?? ""
        return ResumeRules.presets.contains(preset) ? preset : "classic"
    }

    /// The accent's name, or the custom color's swatch name ("Custom" for any other color).
    static func accentName(_ presentation: JSONValue?) -> String {
        if let custom = presentation?["format"]?["accentColor"]?.textValue {
            return ResumeColorRow.swatches.first(where: { $0.hex == custom.lowercased() })?.name ?? "Custom"
        }
        return accents[presentation?.text("accent") ?? ""]?.1 ?? "Ink"
    }

    /// `resolveDesign`'s format: design.json's defaults, the accent's color, the template's name
    /// size and gaps, the template's own format, then the student's; the role marks follow the
    /// role style unless one was set.
    static func resolved(_ presentation: JSONValue?, template: JSONValue, fields: JSONValue) -> [String: JSONValue] {
        let spec = template["presets"]?[preset(presentation)]
        var format = (fields.fields ?? [:]).compactMapValues { $0["default"] }
        let accent = presentation?.text("accent") ?? ""
        format["accentColor"] = .string(accents[accent]?.0 ?? "#303030")
        let spacing = { (key: String) in spec?["spacing"]?[key] ?? template["spacing"]?[key] }
        let derived = [
            "nameSize": spec?["roles"]?["name"]?["sizePt"] ?? template["typography"]?["roles"]?["name"]?["sizePt"],
            "sectionGap": spacing("sectionBeforePt"), "entryGap": spacing("entryBeforePt"), "contactGap": spacing("contactBeforePt"),
        ]
        for case let (key, value?) in derived { format[key] = value }
        let overrides = (spec?["format"]?.fields ?? [:]).merging(presentation?["format"]?.fields ?? [:]) { $1 }
        format.merge(overrides) { $1 }
        for role in roleKeys {
            format[role.key] = overrides[role.key] ?? .number(format["roleStyle"]?.textValue == role.style ? 1 : 0)
        }
        return format
    }

    /// A field's options in design.json's order with the web's labels, fonts and separators kept to
    /// the ones the engine serves.
    static func options(_ key: String, fields: JSONValue, fonts: [String], delimiters: [String]?) -> [(id: String, label: String)] {
        let labels = fields[key]?["options"]?.fields ?? [:]
        let known = optionOrder[key] ?? labels.keys.sorted()
        return (known + labels.keys.filter { !known.contains($0) }.sorted())
            .filter { labels[$0] != nil }
            .filter { key != "font" || fonts.contains($0) }
            .filter { key != "delimiter" || delimiters?.contains($0) ?? true }
            .map { id in
                let label = key == "paper" ? id == "letter" ? "Letter (8.5 × 11 in)" : "A4 (210 × 297 mm)" : labels[id]?.textValue ?? id
                return (id, label)
            }
    }

    static func number(_ value: JSONValue?) -> Double? {
        if case .number(let number) = value { number } else { nil }
    }

    /// `designDisplayValue` with its unit: spacing in inches (points / 72), the rest as stored.
    static func display(_ key: String, _ value: JSONValue?, fields: JSONValue) -> String {
        guard case .number(let number) = value else { return "" }
        let group = fields[key]?.text("group") ?? ""
        let inches = group.contains("Spacing") || group == "Horizontal spacing"
        let shown = (inches ? number / 72 : number).formatted(.number.precision(.fractionLength(0...4)).grouping(.never).locale(Locale(identifier: "en_US")))
        let unit = inches ? "in" : fields[key]?.text("unit") ?? ""
        return unit.isEmpty ? shown : "\(shown) \(unit)"
    }
}

/// A choice drawn as the web's segmented control (Name case, Contact separator, List style), or as
/// a menu row when its words wouldn't fit the row at this width and text size (never truncated).
private struct ResumeFaceRow: View {
    let label: String
    let options: [(id: String, label: String)]
    let faces: [String: (face: String, name: String)]
    let selection: Binding<String>

    @State private var width: CGFloat = 0
    /// About one character of a segment's 13 pt label, and a segment's side padding.
    @ScaledMetric(relativeTo: .footnote) private var glyph: CGFloat = 7.5
    @ScaledMetric(relativeTo: .footnote) private var padding: CGFloat = 14
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Every segment as wide as the longest face, as the system draws them.
    private var fits: Bool {
        guard !typeSize.isAccessibilitySize else { return false }
        let longest = options.map { (faces[$0.id]?.face ?? $0.label).count }.max() ?? 1
        return width == 0 || width >= CGFloat(options.count) * (CGFloat(longest) * glyph + padding)
    }

    var body: some View {
        SwiftUI.Group {
            if fits {
                VStack(alignment: .leading, spacing: 8) {
                    Text(label)
                    Picker(label, selection: selection) {
                        ForEach(options, id: \.id) { option in
                            Text(verbatim: faces[option.id]?.face ?? option.label)
                                .accessibilityLabel(faces[option.id]?.name ?? option.label)
                                .tag(option.id)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            } else {
                MenuRow(title: label, value: options.first { $0.id == selection.wrappedValue }?.label ?? selection.wrappedValue,
                        items: options.map { option in
                            ActionMenuItem(label: option.label, selected: option.id == selection.wrappedValue) { selection.wrappedValue = option.id }
                        })
                        // As tall as the stepper rows beside it; the row still taps at 44 pt.
                        .padding(.vertical, -7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// Accent color and Link color: the web's 11 swatches, then the system ColorPicker for any other.
/// The picker reports every color while it's open, so its choice is saved once it settles.
struct ResumeColorRow: View {
    let label: String
    /// The color in use, `#rrggbb`.
    let value: String
    let onChoose: (String) -> Void

    @State private var custom: Color
    @State private var pending: String?
    @Environment(\.self) private var environment

    init(label: String, value: String, onChoose: @escaping (String) -> Void) {
        self.label = label
        self.value = value
        self.onChoose = onChoose
        _custom = State(initialValue: Self.color(value))
    }

    static let swatches: [(hex: String, name: String)] = [
        ("#303030", "Ink"), ("#0b8ecc", "Blue"), ("#203766", "Navy"), ("#22384e", "Slate"), ("#7c3aed", "Purple"),
        ("#27c9bf", "Teal"), ("#22b783", "Green"), ("#f5a623", "Amber"), ("#ff501a", "Orange"), ("#ff5661", "Coral"), ("#f9394b", "Red"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 4) {
                ForEach(Self.swatches, id: \.hex) { swatch in
                    let chosen = value.lowercased() == swatch.hex
                    Button { onChoose(swatch.hex) } label: {
                        Circle()
                            .fill(Self.color(swatch.hex))
                            .frame(width: 28, height: 28)
                            .padding(3)
                            .overlay { if chosen { Circle().strokeBorder(Color.brand, lineWidth: 2) } }
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(label): \(swatch.name)")
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
                ColorPicker("Custom \(label.lowercased())", selection: $custom, supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 44, height: 44)
            }
        }
        .onChange(of: value) { _, new in
            if hex(custom) != new.lowercased() { custom = Self.color(new) }
        }
        .onChange(of: custom) { _, new in
            let chosen = hex(new)
            pending = chosen == value.lowercased() ? nil : chosen
        }
        .task(id: pending) {
            guard let pending else { return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self.pending = nil
            onChoose(pending)
        }
    }

    private func hex(_ color: Color) -> String {
        let resolved = color.resolve(in: environment)
        let byte = { (part: Float) in Int((Swift.min(1, Swift.max(0, part)) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", byte(resolved.red), byte(resolved.green), byte(resolved.blue))
    }

    /// `#rrggbb` as an sRGB color.
    static func color(_ hex: String) -> Color {
        let number = Int(hex.dropFirst(), radix: 16) ?? 0x303030
        return Color(.sRGB, red: Double((number >> 16) & 0xff) / 255, green: Double((number >> 8) & 0xff) / 255,
                     blue: Double(number & 0xff) / 255)
    }
}

/// The web's template gallery: each template drawn with the student's resume, the current one
/// checked; choosing one applies it with the custom formatting cleared (`applyTemplate`).
private struct ResumeTemplateSheet: View {
    @State private var library = ResumeLibrary.shared
    @Environment(\.resumeReport) private var report
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let resume = library.current ?? .null
        let current = ResumeDesignView.preset(resume["presentation"])
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top),
                                         count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 20) {
                    ForEach(ResumeDesignView.templates, id: \.id) { template in
                        let chosen = template.id == current
                        Button {
                            do { try library.applyTemplate(template.id) } catch { report(error.localizedDescription) }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ResumeRenderedPage(resume: Self.previewed(resume, template.id))
                                    .overlay(alignment: .topTrailing) {
                                        if chosen {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(.onInk, Color.brand)
                                                .padding(6)
                                        }
                                    }
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(chosen ? Color.brand : Color.cardBorder, lineWidth: chosen ? 2 : 1)
                                    }
                                Text(verbatim: template.name)
                                    .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                                    .foregroundStyle(.inkStrong)
                                Text(verbatim: template.detail)
                                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                                    .foregroundStyle(.muted)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(template.name) template")
                        .accessibilityHint(template.detail)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                .padding(16)
            }
            .background(.page)
            .navigationTitle("Templates")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                SheetClose { dismiss() }
            }
        }
        .presentationDetents([.large])
    }

    /// The resume as the template draws it: its preset, no custom formatting, the same accent.
    static func previewed(_ resume: JSONValue, _ preset: String) -> JSONValue {
        var resume = resume
        resume["presentation"]?["preset"] = .string(preset)
        resume["presentation"]?["format"] = nil
        return resume
    }
}

/// The resume's first page as the engine renders it (`/api/pdf`), again shortly after each change;
/// the library's sketch until the first render arrives or when the engine can't be reached.
struct ResumeRenderedPage: View {
    let resume: JSONValue

    @State private var image: Image?

    init(resume: JSONValue) {
        self.resume = resume
    }

    var body: some View {
        SwiftUI.Group {
            if let image {
                image.resizable().aspectRatio(contentMode: .fit)
            } else {
                ResumePageSketch(resume: resume)
            }
        }
        .clipShape(.rect(cornerRadius: 6, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.cardBorder) }
        .accessibilityHidden(true)
        .task(id: resume) {
            if let cached = ResumePageRenders.cached(resume) {
                image = cached
                return
            }
            if image != nil {
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
            }
            if let rendered = await ResumePageRenders.render(resume), !Task.isCancelled { image = rendered }
        }
    }
}

/// The page renders behind `ResumeRenderedPage`: one at a time across the app, since a render is
/// the gateway's heaviest call (the hosted one has 512 MB), and the last few kept, so reopening
/// Templates or undoing a change shows its page without asking again. The web draws these pages
/// in the browser (`resumePreviewMarkup`); the app has only the engine's renderer.
@MainActor enum ResumePageRenders {
    private static var images: [JSONValue: Image] = [:]
    private static var recent: [JSONValue] = []
    /// The header and the four templates.
    static let kept = 6

    static func cached(_ resume: JSONValue) -> Image? { images[resume] }

    /// The page, after any render already running (`ResumeRenderGate`); nil when cancelled or
    /// refused.
    static func render(_ resume: JSONValue) async -> Image? {
        // Nil inside when the page was rendered while this one waited.
        let reply = await ResumeRenderGate.run { () async -> ResumeGateway.Reply? in
            if images[resume] != nil { return nil }
            return await ResumeGateway.live.file("/api/pdf", .object(["resume": resume]))
        }
        if let image = images[resume] { return image }
        guard case .file(let data)?? = reply,
              let page = PDFDocument(data: data)?.page(at: 0)
        else { return nil }
        let bounds = page.bounds(for: .mediaBox).size
        let size = CGSize(width: 480, height: 480 * bounds.height / Swift.max(bounds.width, 1))
        #if os(iOS)
        let image = Image(uiImage: page.thumbnail(of: size, for: .mediaBox))
        #else
        let image = Image(nsImage: page.thumbnail(of: size, for: .mediaBox))
        #endif
        keep(image, for: resume)
        return image
    }

    static func keep(_ image: Image, for resume: JSONValue) {
        recent.removeAll { $0 == resume }
        recent.append(resume)
        images[resume] = image
        while recent.count > kept { images[recent.removeFirst()] = nil }
    }
}
