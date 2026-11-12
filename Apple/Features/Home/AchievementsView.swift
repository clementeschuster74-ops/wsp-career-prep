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
        let columns = [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 280 : 150), spacing: Space.snug, alignment: .top)]
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(earned) of \(badges.count) earned")
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                ForEach(HomeRules.KINDS, id: \.kind) { entry in
                    let list = badges.filter { $0.kind == entry.kind }
                    if !list.isEmpty {
                        // Title 1 sections: 40 above, 12 below.
                        Text(entry.title)
                            .textStyle(.title1)
                            .foregroundStyle(.inkStrong)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, Space.section)
                        LazyVGrid(columns: columns, spacing: Space.snug) {
                            ForEach(list) { AchievementTile(badge: $0) }
                        }
                        .padding(.top, Space.snug)
                    }
                }
            }
            .frame(maxWidth: 860, alignment: .leading)
            .padding(.horizontal, isRegularWidth ? 28 : Space.gutter)
            .padding(.top, 8)
            .padding(.bottom, 64)
            .frame(maxWidth: .infinity)
        }
        .background(.page)
        .navigationTitle("Achievements")
        .solidBar()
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
                .textStyle(.title)
                .foregroundStyle(badge.earned ? Color.inkStrong : Color.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            // A locked badge's grey emblem already says "not yet"; only dates and counts show.
            if HomeRules.badgeStatus(badge) != "Not yet" {
                Text(HomeRules.badgeStatus(badge))
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, Space.hair)
            }
        }
        // The emblem and the words are one thing to VoiceOver; the (i) stays its own button.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.name), \(HomeRules.badgeStatus(badge))")
        .padding(.horizontal, Space.snug)
        .padding(.top, Space.loose)
        .padding(.bottom, Space.base)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surface, in: .rect(cornerRadius: Corner.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(Color.cardBorder))
        .overlay(alignment: .topTrailing) {
            Button {
                info.toggle()
            } label: {
                Image(icon: "lucide.info")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("How to earn \(badge.name)")
            .popover(isPresented: $info, arrowEdge: .top) {
                Text(verbatim: badge.detail)
                    .textStyle(.callout)
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 280, alignment: .leading)
                    .padding(Space.base)
                    .presentationCompactAdaptation(.popover)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
