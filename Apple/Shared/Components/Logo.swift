import SwiftUI

/// The Wall Street Prep logo (src/assets/wsp-logo.svg, dark: wsp-logo-dark.svg), on the welcome.
/// The asset catalog picks the light or dark artwork, so it follows the color scheme by itself. Its
/// height is fixed, as on the web (24, 28 on wide screens): a wide wordmark scaled with Dynamic Type
/// would overflow narrow screens, and VoiceOver reads the label.
struct Logo: View {
    let height: CGFloat

    var body: some View {
        Image("Logo", label: Text("Wall Street Prep"))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: height)
    }
}

#Preview {
    VStack(spacing: 24) {
        Logo(height: 24)
        Logo(height: 28)
    }
    .padding()
    .background(.page)
}
