import SwiftUI

// Achievements (src/components/home/Achievements.tsx; data/badges): milestones from what the app
// already saves, never part of readiness. On Home, the Achievements section says how many are earned,
// shows the latest and the nearest, and opens the whole list at /home/achievements, by kind, as framed tiles: each earned
// one with its date, the rest greyed with where they stand, and an (i) that says how it is earned.
//
// iPhone layout: the page is a screen pushed on the Home tab, large title "Achievements" with the
// count under it, then a section per kind; the tiles are two to a row (the web's `grid-cols-2`) and
// widen to three or four where there is room, with the emblem at 72 pt. The (i) is a 44 pt button
// in the tile's corner that opens "How to earn {name}" in a popover (a tap, since a touch screen has
// no hover). At accessibility sizes the tiles are one to a row.
//
// Native touches: system popovers, the emblems drawn natively (BadgeEmblem), VoiceOver reads a tile
// as its name and status.

/// Every achievement, by kind (Achievements.tsx:84-143).
struct AchievementsView: View {
    @Environment(ProgressStore.self) private var progressStore
    @Environment(RoleStore.self) private var roles
    @Environment(\.content) private var content
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isRegularWidth) private var isRegularWidth

    // Explicit: the environment values are private.
    init() {}

    var body: some View {
        let badges = Badges.badgeStatus(progressStore.state, roles.role, in: content)
        let earned = badges.filter(\.earned).count
        let columns = [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 280 : 150), spacing: 12, alignment: .top)]
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(earned) of \(badges.count) earned")
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(.cardBody)
                ForEach(HomeRules.KINDS, id: \.kind) { entry in
                    let list = badges.filter { $0.kind == entry.kind }
                    if !list.isEmpty {
                        Text(entry.title)
                            .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
                            .foregroundStyle(.inkStrong)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 32)
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(list) { AchievementTile(badge: $0) }
                        }
                        .padding(.top, 12)
                    }
                }
            }
            .frame(maxWidth: 860, alignment: .leading)
            .padding(.horizontal, isRegularWidth ? 28 : 16)
            .padding(.top, 8)
            .padding(.bottom, 64)
            .frame(maxWidth: .infinity)
        }
        .background(.page)
        .navigationTitle("Achievements")
    }
}

/// A badge as a framed tile: the emblem, its name, and when it was earned or where it stands (Not
/// yet for one without a count), with an (i) in the corner that says how it is earned.
private struct AchievementTile: View {
    let badge: Badges.Status

    @State private var info = false

    var body: some View {
        VStack(spacing: 0) {
            BadgeEmblem(id: badge.id, kind: badge.kind, earned: badge.earned)
            Text(verbatim: badge.name)
                .font(.inter(.semibold, size: 13.5, relativeTo: .subheadline))
                .foregroundStyle(badge.earned ? Color.inkStrong : Color.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            // A locked badge's grey emblem already says "not yet"; only dates and counts show.
            if HomeRules.badgeStatus(badge) != "Not yet" {
                Text(HomeRules.badgeStatus(badge))
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
        }
        // The emblem and the words are one thing to VoiceOver; the (i) stays its own button.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.name), \(HomeRules.badgeStatus(badge))")
        .padding(.horizontal, 12)
        .padding(.top, 24)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surface, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.cardBorder))
        .overlay(alignment: .topTrailing) {
            Button {
                info.toggle()
            } label: {
                Image(icon: "lucide.info")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.iconMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("How to earn \(badge.name)")
            .popover(isPresented: $info, arrowEdge: .top) {
                Text(verbatim: badge.detail)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 260, alignment: .leading)
                    .padding(12)
                    .presentationCompactAdaptation(.popover)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
