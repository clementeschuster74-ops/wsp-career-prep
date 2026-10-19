import SwiftUI

// Achievements (src/components/home/Achievements.tsx; data/badges): milestones from what the app
// already saves, never part of readiness. On Home, a card with how many are earned, the latest
// three as emblems and the one the student is nearest, with View all; the whole list at
// /home/achievements, by kind, as framed tiles: each earned one with its date, the rest greyed
// with where they stand, and an (i) that says how it is earned.
//
// iPhone layout: the page is a screen pushed on the Home tab, large title "Achievements" with the
// count under it, then a section per kind; the tiles are two to a row (the web's `grid-cols-2`) and
// widen to three or four where there is room, with the emblem at 72 pt. The (i) is a 44 pt button
// in the tile's corner that opens "How to earn {name}" in a popover (a tap, since a touch screen has
// no hover). At accessibility sizes the tiles are one to a row.
//
// Native touches: system popovers, the emblems drawn natively (BadgeEmblem), VoiceOver reads a tile
// as its name and status.

/// Home's Achievements card (Achievements.tsx:26-70).
struct AchievementsCard: View {
    let badges: [Badges.Status]

    @Environment(Router.self) private var router
    @Environment(\.panelsInList) private var inList

    var body: some View {
        let earned = badges.filter(\.earned).count
        let latest = HomeRules.latest(badges)
        let next = HomeRules.next(badges)
        Panel(title: "Achievements", action: {
            Button {
                router.open(.achievements)
            } label: {
                Text("View all")
                    .font(.inter(.medium, size: 12.5, relativeTo: .caption))
                    .foregroundStyle(.brand)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }, content: {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(Text(String(earned)).font(.inter(.semibold, size: 20, relativeTo: .title3)).foregroundStyle(.inkStrong)) of \(badges.count) earned")
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .monospacedDigit()
                if !latest.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(latest) { badge in
                            VStack(spacing: 6) {
                                BadgeEmblem(id: badge.id, kind: badge.kind, earned: true, size: 44)
                                Text(verbatim: badge.name)
                                    .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                                    .foregroundStyle(.ink)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(badge.name), earned")
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Latest earned")
                    .padding(.top, 12)
                }
                if let next, let have = next.badge.have, let need = next.badge.need {
                    VStack(alignment: .leading, spacing: 6) {
                        Divider().overlay(Color.cardBorder)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(Text("Next: ").foregroundStyle(.muted))\(Text(verbatim: next.badge.name))")
                                .foregroundStyle(.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(have) of \(need)")
                                .monospacedDigit()
                                .foregroundStyle(.muted)
                        }
                        .font(.inter(.regular, size: 12.5, relativeTo: .caption))
                        Bar(value: next.part)
                    }
                    .padding(.top, 12)
                    // The badge's detail is the web's tooltip; VoiceOver gets it as a hint.
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(next.badge.detail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(inList ? .homeCard : nil)
        })
    }
}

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
            Text(HomeRules.badgeStatus(badge))
                .font(.inter(.regular, size: 12, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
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
                    .font(.inter(.regular, size: 12.5, relativeTo: .caption))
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
