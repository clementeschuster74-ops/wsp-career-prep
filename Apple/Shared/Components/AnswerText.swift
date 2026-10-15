import SwiftUI

/// An ideal answer (src/components/questions/AnswerText.tsx): one paragraph per line in the data,
/// with 12 pt between paragraphs (the web's `space-y-3`). Like the web, it sets no type or color of
/// its own; callers apply them, e.g. `.textStyle(.body).foregroundStyle(.ink)`, and `.lineSpacing`
/// for the web's `leading-*`.
///
/// iPhone (the web at 375 px): nothing moved; paragraphs run full width in one column everywhere.
struct AnswerText: View {
    let text: String

    init(text: String) { self.text = text }

    /// 12 pt at the default size, growing with Dynamic Type as the web's rem spacing grows with zoom.
    @ScaledMetric(relativeTo: .body) private var gap: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            ForEach(Array(Self.paragraphs(text).enumerated()), id: \.offset) { _, paragraph in
                Text(paragraph)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .textSelection(.enabled)
    }

    /// The web's `text.split(/\n+/).filter((p) => p.trim())`. Splits on the scalar `\n`, so a
    /// `\r\n` line end (one Character in Swift) still splits as it does in JavaScript. Paragraphs are
    /// trimmed because HTML drops a paragraph's leading and trailing whitespace when it renders.
    /// Nonisolated: a View is main-actor isolated, and this pure rule is called from tests and
    /// any context.
    nonisolated static func paragraphs(_ text: String) -> [String] {
        text.unicodeScalars
            .split(separator: "\n")
            .map { String(Substring($0)).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    ScrollView {
        AnswerText(text: catalog.all.first?.a ?? "")
            .textStyle(.body)
            .foregroundStyle(.ink)
            .padding(16)
    }
    .background(.page)
}
