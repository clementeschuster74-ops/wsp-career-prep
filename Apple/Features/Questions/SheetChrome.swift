import SwiftUI

// The question sheets' header: the shared `SheetHeader` (Figma "Sheet header v2") above the sheet's
// content. Sheets that save something keep their Cancel and Save and don't use this.
extension View {
    func sheetHeader(_ title: String, closeLabel: String = "Close", onClose: @escaping () -> Void) -> some View {
        #if os(iOS)
        // A row of its own in the content, so a long title wraps instead of being cut to fit the
        // navigation bar; the bar itself is hidden. The grabber stays the sheet's.
        VStack(spacing: 0) {
            SheetHeader(title, closeLabel: closeLabel, close: onClose)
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
