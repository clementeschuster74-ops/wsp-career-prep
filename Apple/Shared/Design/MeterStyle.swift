import SwiftUI

/// The web's 6 px meter on the system progress view: the track and the Meter fill, both capsules
/// (Dashboard.tsx:48-56 `bg-ink/10`; the study rows' `.study-row-meter` and SessionRail.tsx:120
/// pass `track: .tab`). Where a meter isn't hidden, VoiceOver reads it as the system's progress
/// view, with the same value as a percent.
///
///     ProgressView(value: share).progressViewStyle(MeterStyle(track: .tab))
struct MeterStyle: ProgressViewStyle {
    var track: Color = Color.ink.opacity(0.1)

    func makeBody(configuration: Configuration) -> some View {
        Capsule()
            .fill(track)
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(.meter)
                        .frame(width: geo.size.width * min(max(configuration.fractionCompleted ?? 0, 0), 1))
                }
            }
            .clipShape(Capsule())
            .accessibilityRepresentation {
                ProgressView(value: configuration.fractionCompleted)
                    .progressViewStyle(.linear)
            }
    }
}
