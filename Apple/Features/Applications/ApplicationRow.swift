import SwiftUI

// src/components/applications/Applications.tsx `ApplicationRow`, on iPhone: one firm (or one
// application at it) as a row between hairlines, as DESIGN.md turns dense web tables into rows. The
// first line is the table's first three columns: the star, the firm and its status, set right there.
// Under it, what the other columns hold, each said in a word since there's no heading above: the
// program's short name (linked to its posting), the opening and closing days in the table's fills,
// the latest stage, the places, last year's opening, a cover letter, and the notes' first line. A
// firm with several postings lists the rest under a disclosure. At accessibility sizes the status
// moves under the firm, so every word stays whole.

struct ApplicationRow: View {
    let row: ApplicationsLogic.Row
    let program: ApplicationProgram

    @Environment(ApplicationsStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false

    var body: some View {
        let shown = ApplicationsLogic.shown(row)
        VStack(alignment: .leading, spacing: 4) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
            layout {
                HStack(spacing: 0) {
                    ApplicationStar(firm: row.firm, starred: row.app?.starred == true) {
                        store.toggleStar(row.firm, in: program, app: row.app)
                    }
                    .padding(.leading, -12)
                    .padding(.trailing, -Space.hair)
                    Text(verbatim: row.firm)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                ApplicationStatusMenu(stage: row.stage, name: row.name) {
                    store.setStage($0, firm: row.firm, in: program, app: row.app)
                }
                .padding(.leading, typeSize.isAccessibilitySize ? 32 : 0)
            }
            details(shown)
                .padding(.leading, 32 + Space.hair)
            if expanded {
                ForEach(row.postings.dropFirst(), id: \.id) { posting(row: row, $0) }
                    .padding(.leading, 32 + Space.hair)
                    .transition(Motion.transition(reduceMotion: reduceMotion))
            }
        }
        .padding(.vertical, Space.tight)
        .listRowBackground(expanded ? Color.brandSoft : Color.card)
    }

    // MARK: The rest of the row

    @ViewBuilder private func details(_ shown: ApplicationsLogic.Shown) -> some View {
        let app = row.app
        let notOpen = shown.role.isEmpty && shown.link.isEmpty && row.live
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if row.postings.count > 1 {
                Button {
                    withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { expanded.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Image(icon: "lucide.play.fill")
                            .font(.system(size: 9))
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                        Text("\(row.postings.count)").monospacedDigit()
                    }
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.inkStrong)
                    .frame(minWidth: 44, minHeight: ApplicationMetrics.target, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("All \(row.postings.count) postings at \(row.firm)")
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            }
            if !shown.role.isEmpty || !shown.link.isEmpty || notOpen {
                ApplicationProgramName(
                    name: shown.role.isEmpty ? "Posting" : shown.role, link: shown.link, notOpen: notOpen,
                    font: ApplicationMetrics.phone
                )
            }
        }
        let bits = facts(shown, app: app)
        if !bits.isEmpty {
            Flow(spacing: 8, rowSpacing: 4) { ForEach(bits.indices, id: \.self) { bits[$0] } }
        }
        if let note = app?.notes.split(separator: "\n", omittingEmptySubsequences: false).first, !note.isEmpty {
            Text(verbatim: String(note))
                .font(ApplicationMetrics.phone)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The dates in their fills, then the latest stage, the places, last year and a cover letter.
    private func facts(_ shown: ApplicationsLogic.Shown, app: JobApplication?) -> [AnyView] {
        var out: [AnyView] = []
        if let opens = shown.opens { out.append(AnyView(date("Opens", opens, .opens(opens, closes: shown.closes)))) }
        if let closes = shown.closes { out.append(AnyView(date("Closes", closes, .closes(closes, opens: shown.opens)))) }
        let places = ApplicationsStore.placesOf(shown.locations)
        for text in [app?.latest ?? "", places.count > 1 ? "\(places.count) locations" : places.first ?? "",
                     app?.lastYear.map { "Last year \(ApplicationsStore.dayLabel($0))" } ?? "",
                     app?.coverLetter == .required ? "Cover letter" : ""] where !text.isEmpty {
            out.append(AnyView(
                Text(verbatim: text).font(ApplicationMetrics.phone).foregroundStyle(.muted)
                    .accessibilityLabel(text.hasSuffix("locations") ? places.joined(separator: ", ") : text == "Cover letter" ? "Cover letter required" : text)
            ))
        }
        return out
    }

    private func date(_ label: String, _ day: String, _ style: ApplicationDateStyle) -> some View {
        Text(verbatim: "\(label) \(ApplicationsStore.dayLabel(day))")
            .font(style.bold ? TextStyle.callout.font.weight(.semibold) : ApplicationMetrics.phone)
            .monospacedDigit()
            .foregroundStyle(style.fill == nil ? (style.ink == .muted ? Color.muted : .cardBody) : style.ink)
            .padding(.horizontal, style.fill == nil ? 0 : 6)
            .padding(.vertical, style.fill == nil ? 0 : 1)
            .background(style.fill ?? .clear, in: .rect(cornerRadius: 6))
            .accessibilityValue(style.note)
    }

    /// One of the firm's other postings: its name, its dates and places.
    private func posting(row: ApplicationsLogic.Row, _ p: FeedPosting) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ApplicationProgramName(name: p.role, link: p.closed ? "" : ApplicationsStore.cleanLink(p.url) ?? "", font: ApplicationMetrics.phone)
            Flow(spacing: 8, rowSpacing: 4) {
                if let opens = p.opened { date("Opens", opens, .opens(opens, closes: p.closes)) }
                if let closes = p.closes {
                    date("Closes", closes, p.closed ? ApplicationDateStyle(fill: nil, ink: .muted, bold: false, note: "") : .closes(closes, opens: p.opened))
                }
                if !p.location.isEmpty {
                    let places = ApplicationsStore.placesOf(p.location)
                    Text(verbatim: places.count > 1 ? "\(places.count) locations" : p.location)
                        .font(ApplicationMetrics.phone).foregroundStyle(.muted)
                        .accessibilityLabel(places.joined(separator: ", "))
                }
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
    }
}
