import SwiftUI

// The question sheets' header (Figma "Sheet header v2"): the title at the leading edge in Title 1,
// the quiet close circle at the trailing edge, both in the sheet's own navigation bar so the
// grabber, the safe areas and the keyboard stay the system's. Sheets that save something keep their
// Cancel and Save and don't use this.
extension View {
    func sheetHeader(_ title: String, closeLabel: String = "Close", onClose: @escaping () -> Void) -> some View {
        #if os(iOS)
        // A row of its own in the content, so a long title wraps instead of being cut to fit the
        // navigation bar; the bar itself is hidden. The grabber stays the sheet's.
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: Space.tight) {
                Text(verbatim: title)
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                CloseCircle(label: closeLabel, action: onClose)
            }
            .padding(.leading, Space.gutter)
            .padding(.trailing, 6)
            .padding(.top, Space.tight)
            .padding(.bottom, Space.tight)
            self
        }
        .background(Color.page)
        .navigationTitle(Text(verbatim: title))
        .toolbar(.hidden, for: .navigationBar)
        #else
        navigationTitle(Text(verbatim: title))
            .toolbar { SheetClose(label: closeLabel, action: onClose) }
        #endif
    }
}

/// A grouped list's heading and card (Figma "Row v2" groups): Title 1 over a `card` surface of 20 pt
/// radius whose rows share inset hairlines.
struct SheetGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            Text(verbatim: title)
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            // The rows with a hairline between each, starting at the text's leading edge.
            Group(subviews: content) { rows in
                VStack(spacing: 0) {
                    ForEach(rows.indices, id: \.self) { i in
                        if i > 0 { Rectangle().fill(.cardBorder).frame(height: 1).padding(.leading, Space.base + 36) }
                        rows[i]
                    }
                }
            }
                .background(.card, in: RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.cardBorder))
                .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
        }
    }
}
