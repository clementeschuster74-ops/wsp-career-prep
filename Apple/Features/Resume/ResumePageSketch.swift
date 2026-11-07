import SwiftUI

// resume-builder/app/app.js `libraryPreview` (styles.css .resume-library-thumbnail): the library's
// small drawing of a resume's first page, from its own content, so every tile shows the real
// resume without a render from the engine. Custom view: SwiftUI has no page-sketch control. It is
// laid out on a Letter page at 72 pt per inch (612 by 792, the engine's page) and scaled to the
// space it's given, white paper and dark ink in both themes as paper is (the web's `background:
// white; color: #222`), and hidden from VoiceOver like the web's (`aria-hidden`): the tile names
// the resume.
//
// Native difference: the web sets the sketch in the resume's Garamond; the app doesn't bundle
// Garamond, so it uses the system serif. A resume kept as a complete document (`documentRef`)
// shows the web's "Document preview" label, as the web does until its thumbnail loads.

struct ResumePageSketch: View {
    let resume: JSONValue

    /// Letter at 72 pt per inch.
    static let page = CGSize(width: 612, height: 792)

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / Self.page.width
            sheet
                .frame(width: Self.page.width, height: Self.page.height, alignment: .top)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .aspectRatio(Self.page.width / Self.page.height, contentMode: .fit)
        .background(Color.white)
        .clipped()
        .accessibilityHidden(true)
    }

    @ViewBuilder private var sheet: some View {
        if resume["documentRef"] != nil {
            Text("Document preview")
                .font(.system(size: 28, design: .serif))
                .foregroundStyle(Self.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name)
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 4)
                if !contact.isEmpty {
                    Text(verbatim: contact)
                        .font(.system(size: 11, design: .serif))
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 6)
                }
                ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                    sectionView(section)
                }
            }
            .multilineTextAlignment(.leading)
            .font(.system(size: 11, design: .serif))
            .foregroundStyle(Self.ink)
            .lineSpacing(2)
            // The engine's 0.5 in top and bottom, 0.5625 in side margins.
            .padding(.vertical, 36)
            .padding(.horizontal, 40.5)
        }
    }

    /// The web's `#222`.
    private static let ink = Color(red: 0x22 / 255, green: 0x22 / 255, blue: 0x22 / 255)

    private var visibleSections: [JSONValue] { (resume["sections"]?.items ?? []).filter { !$0.isHidden } }

    private var sections: [JSONValue] { visibleSections.filter { $0.nodeType != "personal" } }

    private var personal: JSONValue? {
        visibleSections.first { $0.nodeType == "personal" }?["entries"]?.items?.first { !$0.isHidden }
    }

    private var name: String {
        let name = Self.clean(personal?.text("name") ?? "")
        if !name.isEmpty { return name }
        let title = Self.clean(resume.text("title"))
        return title.isEmpty ? "Untitled resume" : title
    }

    private var contact: String {
        ["address", "phone", "email", "website"]
            .map { Self.clean(personal?.text($0) ?? "") }
            .filter { !$0.isEmpty }
            .joined(separator: " | ")
    }

    private func sectionView(_ section: JSONValue) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let title = Self.clean(section.text("title"))
            Text(verbatim: title.isEmpty ? "Untitled section" : title)
                .font(.system(size: 11, weight: .bold, design: .serif).smallCaps())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 1)
                .overlay(alignment: .bottom) { Rectangle().frame(height: 0.5) }
                .padding(.bottom, 2)
            ForEach(Array((section["entries"]?.items ?? []).filter { !$0.isHidden }.enumerated()), id: \.offset) { _, entry in
                entryView(entry)
            }
        }
        .padding(.top, 6)
    }

    @ViewBuilder private func entryView(_ entry: JSONValue) -> some View {
        switch entry.nodeType {
        case "experience", "education":
            VStack(alignment: .leading, spacing: 0) {
                row(
                    Self.labelled(Self.clean(entry.text("organization")),
                                  entry.text("location").isEmpty ? "" : " | \(Self.clean(entry.text("location")))"),
                    Text(verbatim: Self.clean(entry.text("date")))
                )
                row(
                    Text(verbatim: Self.clean(entry.nodeType == "experience" ? entry.text("role") : entry.text("degree"))).italic(),
                    Text(verbatim: entry.text("gpa").isEmpty ? "" : "GPA: \(Self.clean(entry.text("gpa")))")
                )
                ForEach(Array((entry["details"]?.items ?? []).filter { !$0.isHidden }.enumerated()), id: \.offset) { _, detail in
                    Self.labelled("\(Self.clean(detail.text("label"))):", " \(Self.clean(detail.text("value")))")
                }
                bullets(entry["bullets"]?.items ?? [])
            }
            .padding(.top, 4)
        case "transaction":
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: Self.clean(entry.text("title"))).bold()
                bullets(entry["bullets"]?.items ?? [])
            }
            .padding(.top, 4)
        default:
            Self.labelled(entry.text("label").isEmpty ? "" : "\(Self.clean(entry.text("label"))): ", Self.clean(entry.text("value")))
                .padding(.top, 4)
        }
    }

    private func bullets(_ items: [JSONValue]) -> some View {
        ForEach(Array(items.filter { !$0.isHidden }.enumerated()), id: \.offset) { _, item in
            if item.nodeType == "transaction" {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: Self.clean(item.text("title"))).bold()
                    ForEach(Array((item["bullets"]?.items ?? []).filter { !$0.isHidden }.enumerated()), id: \.offset) { _, bullet in
                        bulletLine(bullet)
                    }
                }
            } else {
                bulletLine(item)
            }
        }
    }

    private func bulletLine(_ bullet: JSONValue) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: "•")
            Text(verbatim: Self.clean(bullet.text("text")))
        }
        .padding(.leading, 5)
    }

    private func row(_ leading: Text, _ trailing: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            leading
            Spacer(minLength: 4)
            trailing.multilineTextAlignment(.trailing)
        }
    }

    /// A bold lead-in and plain text in one run: `<b>Label:</b> value`.
    private static func labelled(_ bold: String, _ rest: String) -> Text {
        Text("\(Text(verbatim: bold).bold())\(Text(verbatim: rest))")
    }

    /// app.js `cleanInline`: one line, single spaces.
    static func clean(_ value: String) -> String {
        value.replacingOccurrences(of: "\u{00a0}", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

#Preview {
    ResumePageSketch(resume: .object(["title": .string("Avery Lin"), "sections": .array([])]))
        .frame(width: 170)
        .padding()
}
