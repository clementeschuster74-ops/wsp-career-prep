import SwiftUI

/// The bullet format bar's changes (resume-builder/app/bullet-editor.mjs: Bold, Italic, Underline,
/// Strikethrough, Add or edit link, Alignment, Clear formatting, as `execCommand` applies them and
/// `readBulletEditor` reads them back): each works on the selected characters and returns the
/// bullet's new formatting in the web's shape (`{text, runs, align}`), or nil when nothing is left
/// to keep. Offsets count Unicode scalars, as the web's (`Array.from(text)`).
enum ResumeBulletFormat {
    /// One character's marks and link.
    struct Style: Equatable {
        var marks: Set<String> = []
        var href: String?
    }

    /// The web's alignment choices, "default" being the document's.
    static let alignments: [(id: String, label: String, symbol: String)] = [
        ("default", "Follow document", "lucide.file-text"), ("left", "Left", "lucide.text-align-start"),
        ("center", "Center", "lucide.text-align-center"), ("right", "Right", "lucide.text-align-end"),
        ("justify", "Justify", "lucide.text-align-justify"),
    ]

    /// Each character's style.
    static func styles(_ text: String, _ formatting: JSONValue?) -> [Style] {
        var styles = Array(repeating: Style(), count: text.unicodeScalars.count)
        guard let formatting = ResumeRules.normalizedFormatting(text, formatting) else { return styles }
        for run in formatting["runs"]?.items ?? [] {
            guard let start = run["start"]?.integerValue, let end = run["end"]?.integerValue, start < end, end <= styles.count else { continue }
            let marks = Set(ResumeRules.marks.filter { run[$0]?.flagValue == true })
            for index in start..<end {
                styles[index].marks = marks
                styles[index].href = run["href"]?.textValue
            }
        }
        return styles
    }

    /// The stored alignment: "default" when the bullet has none of its own.
    static func align(_ text: String, _ formatting: JSONValue?) -> String {
        ResumeRules.normalizedFormatting(text, formatting)?.text("align") ?? "default"
    }

    /// `readBulletEditor`'s runs from the styles: nil when there are no runs and no alignment.
    static func formatting(_ text: String, _ styles: [Style], align: String) -> JSONValue? {
        var runs: [JSONValue] = []
        var start = 0
        while start < styles.count {
            var end = start + 1
            while end < styles.count, styles[end] == styles[start] { end += 1 }
            let style = styles[start]
            if !style.marks.isEmpty || style.href != nil {
                var run: [String: JSONValue] = ["start": .number(Double(start)), "end": .number(Double(end))]
                for mark in style.marks { run[mark] = .bool(true) }
                if let href = style.href { run["href"] = .string(href) }
                runs.append(.object(run))
            }
            start = end
        }
        guard !runs.isEmpty || align != "default" else { return nil }
        return .object(["text": .string(text), "runs": .array(runs), "align": .string(align == "default" ? "left" : align)])
    }

    /// Whether every selected character has `mark`.
    static func has(_ mark: String, _ range: Range<Int>, _ text: String, _ formatting: JSONValue?) -> Bool {
        let styles = styles(text, formatting)
        guard !range.isEmpty, range.upperBound <= styles.count else { return false }
        return styles[range].allSatisfy { $0.marks.contains(mark) }
    }

    /// The selection's link, when it is all one link.
    static func link(_ range: Range<Int>, _ text: String, _ formatting: JSONValue?) -> String? {
        let styles = styles(text, formatting)
        guard !range.isEmpty, range.upperBound <= styles.count else { return nil }
        let links = Set(styles[range].map(\.href))
        return links.count == 1 ? links.first ?? nil : nil
    }

    /// Bold, Italic, Underline or Strikethrough: on for the selection, or off when all of it has it.
    static func toggled(_ mark: String, _ range: Range<Int>, _ text: String, _ formatting: JSONValue?) -> JSONValue? {
        let on = !has(mark, range, text, formatting)
        return changed(range, text, formatting) { style in
            if on { style.marks.insert(mark) } else { style.marks.remove(mark) }
        }
    }

    /// Apply link (an address `ResumeRules.safeHref` accepts) or Remove link (nil).
    static func linked(_ href: String?, _ range: Range<Int>, _ text: String, _ formatting: JSONValue?) -> JSONValue? {
        changed(range, text, formatting) { $0.href = href }
    }

    /// Clear formatting: the selection's marks and links (`removeFormat`, `unlink`).
    static func cleared(_ range: Range<Int>, _ text: String, _ formatting: JSONValue?) -> JSONValue? {
        changed(range, text, formatting) { $0 = Style() }
    }

    static func aligned(_ align: String, _ text: String, _ formatting: JSONValue?) -> JSONValue? {
        self.formatting(text, styles(text, formatting), align: align)
    }

    private static func changed(_ range: Range<Int>, _ text: String, _ formatting: JSONValue?, _ change: (inout Style) -> Void) -> JSONValue? {
        var styles = styles(text, formatting)
        let clamped = range.clamped(to: 0..<styles.count)
        for index in clamped { change(&styles[index]) }
        return self.formatting(text, styles, align: align(text, formatting))
    }

    /// The selection as scalar offsets into `text`.
    static func offsets(_ range: Range<String.Index>, in text: String) -> Range<Int> {
        let scalars = text.unicodeScalars
        let lower = scalars.distance(from: scalars.startIndex, to: range.lowerBound)
        let upper = scalars.distance(from: scalars.startIndex, to: range.upperBound)
        return lower..<max(lower, upper)
    }

    /// The bullet as the page shows it: bold, italic, underline, strikethrough and links.
    static func attributed(_ text: String, _ formatting: JSONValue?) -> AttributedString {
        let styles = styles(text, formatting)
        var result = AttributedString()
        var start = 0
        let scalars = Array(text.unicodeScalars)
        while start < scalars.count {
            var end = start + 1
            while end < scalars.count, styles[end] == styles[start] { end += 1 }
            var part = AttributedString(String(String.UnicodeScalarView(scalars[start..<end])))
            let style = styles[start]
            var intent: InlinePresentationIntent = []
            if style.marks.contains("bold") { intent.insert(.stronglyEmphasized) }
            if style.marks.contains("italic") { intent.insert(.emphasized) }
            if style.marks.contains("strike") { intent.insert(.strikethrough) }
            if !intent.isEmpty { part.inlinePresentationIntent = intent }
            if style.marks.contains("underline") { part.underlineStyle = .single }
            if let href = style.href, let url = URL(string: href) { part.link = url }
            result += part
            start = end
        }
        return result
    }
}

extension ResumeLibrary {
    /// A transaction bullet's Level (Main or Sub-bullet), saved as "Changed bullet level".
    func setBulletLevel(_ id: String, _ level: Int) throws {
        guard level == 0 || level == 1 else { throw ResumeError("invalid-level", "Choose Main or Sub-bullet.") }
        guard let node = current.flatMap({ ResumeTree.node($0, id) }), node.nodeType == "bullet" else {
            throw ResumeError("not-found", "Bullet not found.")
        }
        guard node["level"]?.integerValue != level else { return }
        try mutate(versionLabel: "Changed bullet level") { resume in
            _ = ResumeTree.update(&resume, id) { $0["level"] = .number(Double(level)) }
        }
    }
}
