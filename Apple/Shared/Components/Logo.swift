import SwiftUI

/// The Wall Street Prep logo (src/assets/wsp-logo.svg, dark: wsp-logo-dark.svg). The asset catalog
/// picks the light or dark artwork, so it follows the color scheme by itself. Its height is fixed,
/// as on the web (18 in the sidebar, 24 on Welcome): a wide wordmark scaled with Dynamic Type would
/// overflow narrow screens, and VoiceOver reads the label. A button wrapping it (the sidebar's
/// "Wall Street Prep, go to Progress") sets its own label, which replaces this one.
struct Logo: View {
    var height: CGFloat = 18

    var body: some View {
        Image("Logo", label: Text("Wall Street Prep"))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: height)
    }
}

#Preview {
    VStack(spacing: 24) {
        Logo()
        Logo(height: 24)
    }
    .padding()
    .background(.page)
}
