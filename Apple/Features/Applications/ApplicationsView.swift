import SwiftUI

// src/components/applications/Applications.tsx: the application tracker, laid out like Trackr's
// and with nothing Trackr lacks. One tab per recruiting program; every listed bank, grouped Bulge
// Bracket, Elite Boutique, Middle Market and Regionals, each row a firm with the student's status
// (set right there, with the star before it) and the program: its name and posting, when it opens
// and closes, the latest stage, locations, last year's opening, materials and notes. Those come
// from the firm's own careers site (JobFeeds) and from what the student saved before; entries at
// firms not listed stay saved, not shown. The program, search and filters live in the window's
// router, as the web keeps them in its address (/applications?program=sa-2028&status=applied).
//
// What changed and why:
// - iPad and Mac show the web's table (ApplicationsTable); iPhone shows each firm as a row between
//   hairlines (ApplicationRow), as DESIGN.md turns dense web tables into rows.
// - The program tabs are the web's pills on iPad and Mac; on iPhone the web's select panel with the
//   full names (as Questions' view tabs), since five pills don't fit a phone's width.
// - The web's filter bar (a bold name above each control) is the bar's Filters menu, the web's
//   panel (no Liquid Glass): each filter a group under its bold name, My status and Location as
//   toggles and Open status and Cover letter as choices, the ones on in bold Prep Cyan, the panel
//   staying open while choices are made; the search is the system search field. The icon fills
//   while a filter is on.
// - The web's centered heading "Applications Tracker" is the bar's title.
// Native touches: the system search field; the posting opens in the browser.

struct ApplicationsView: View {
    @Environment(ApplicationsStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.scenePhase) private var scenePhase
    @State private var feeds = JobFeedStore.shared
    /// Groups the student folded; all open at first, like Trackr's.
    @State private var folds: [Firms.GroupID: Bool] = [:]

    var body: some View {
        @Bindable var router = router
        let view = router.applicationsView
        let groups = ApplicationsLogic.groups(
            store.applications, program: view.program, postings: feeds.feeds.postings,
            read: feeds.status == .ready ? feeds.feeds.firms : []
        )
        let shown = ApplicationsLogic.visible(groups, view: view)
        VStack(spacing: 0) {
            programs($router.applicationsView.program)
            if shown.isEmpty {
                EmptyState(ApplicationsLogic.empty(view)) {
                    Image(icon: "lucide.search").font(.system(size: 40, weight: .regular)).foregroundStyle(.muted)
                }
            } else if regular {
                ApplicationsTable(groups: shown, program: view.program, folds: $folds)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            } else {
                list(shown, program: view.program)
            }
        }
        .background(.page)
        .navigationTitle("Applications Tracker")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .searchable(text: $router.applicationsView.query, prompt: "Firm or program")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ApplicationFilters(view: $router.applicationsView, places: ApplicationsLogic.places(groups, picked: view.places))
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .task { feeds.start() }
        .onChange(of: scenePhase) { _, phase in feeds.setActive(phase == .active) }
    }

    // MARK: Programs

    @ViewBuilder private func programs(_ program: Binding<ApplicationProgram>) -> some View {
        if regular {
            Flow(spacing: 8) {
                ForEach(ApplicationProgram.allCases) { p in
                    ProgramPill(program: p, on: program.wrappedValue == p) { program.wrappedValue = p }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Program")
        } else {
            SelectButton(title: "Program", selection: program, options: ApplicationProgram.allCases.map { ($0, $0.label) })
            .textStyle(.title)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
        }
    }

    // MARK: iPhone

    private func list(_ groups: [ApplicationsLogic.Group], program: ApplicationProgram) -> some View {
        List {
            ForEach(groups) { group in
                let open = !(folds[group.id] ?? false)
                Section {
                    if open {
                        ForEach(group.rows) { ApplicationRow(row: $0, program: program) }
                    }
                } header: {
                    ApplicationBand(label: group.label, count: group.rows.count, open: open) { folds[group.id] = open }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .listSectionSpacing(Space.snug)
        #else
        .listStyle(.plain)
        #endif
        .scrollContentBackground(.hidden)
    }
}

/// A tier's heading on iPhone (Figma "Redesign · Explore" 83): its name at Title 1 with the firm count
/// in Callout and a fold chevron, no band; a press folds or opens it.
struct ApplicationBand: View {
    let label: String
    let count: Int
    let open: Bool
    let toggle: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion), toggle)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Space.tight) {
                Text(label)
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
                    .multilineTextAlignment(.leading)
                Text("\(count)")
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                Spacer(minLength: 0)
                Image(icon: "lucide.chevron-down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .rotationEffect(.degrees(open ? 0 : -90))
                    .accessibilityHidden(true)
            }
            .textCase(nil)
            .frame(maxWidth: .infinity, minHeight: ApplicationMetrics.target, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .listRowInsets(EdgeInsets(top: Space.tight, leading: Space.hair, bottom: 0, trailing: Space.hair))
        .accessibilityLabel("\(label), \(count)")
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        .accessibilityAddTraits(.isHeader)
    }
}

/// A program tab on iPad and Mac: the web's pill, teal, the open one navy (light); quiet teal, the
/// open one bright (dark).
private struct ProgramPill: View {
    let program: ApplicationProgram
    let on: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            Text(program.label)
                .font(.inter(.medium, size: 13, relativeTo: .footnote))
                .foregroundStyle(on ? Color.onPillOn : .onPill)
                .padding(.horizontal, 20)
                .frame(minHeight: 32)
                .background(on ? Color.pillOn : .pill, in: .capsule)
                .frame(minHeight: ApplicationMetrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// The web's filter bar as the bar's Filters menu: My status (any number), Open status, Location
/// (any number, from the places shown) and Cover letter, each "No filter" until chosen.
private struct ApplicationFilters: View {
    @Binding var view: ApplicationsLogic.Query
    let places: [String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let count = view.status.count + view.places.count + (view.open == nil ? 0 : 1) + (view.cover == nil ? 0 : 1)
        // The web's panel (no Liquid Glass, owner 2026-10-31): each filter a group under its name,
        // the ones on in bold Prep Cyan, staying open so several can be set in a row.
        ActionMenu(title: "Filters", items: items(count: count)) {
            // The Questions filter button's glyph and count (FilterMenu), no circle or box.
            HStack(spacing: Space.hair) {
                MetaSymbol("lucide.sliders-horizontal", size: 20, weight: .regular)
                if count > 0 {
                    Text(verbatim: count.formatted())
                        .font(.inter(.medium, size: 15, relativeTo: .callout))
                        .monospacedDigit()
                        .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(count)))
                        .transition(.opacity)
                }
            }
            .foregroundStyle(count > 0 ? Color.brand : .ink)
            .motion(Motion.control, value: count)
            .padding(.horizontal, count > 0 ? Space.tight : 0)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Filters")
        .accessibilityValue(count > 0 ? "\(count) on" : "")
    }
}

extension ApplicationFilters {
    /// My status and Location as toggles, Open status and Cover letter as choices with "No
    /// filter", then Clear filters, which closes the panel.
    private func items(count: Int) -> [ActionMenuItem] {
        var items: [ActionMenuItem] = []
        for (index, stage) in ApplicationStage.allCases.enumerated() {
            let on = view.status.contains(stage)
            items.append(ActionMenuItem(label: stage.label, selected: on, heading: index == 0 ? "My status" : nil, keepsOpen: true) {
                if on { view.status.remove(stage) } else { view.status.insert(stage) }
            })
        }
        let opens: [ApplicationsLogic.OpenFilter?] = [nil] + ApplicationsLogic.OpenFilter.allCases.map(Optional.some)
        for (index, choice) in opens.enumerated() {
            items.append(ActionMenuItem(label: choice?.label ?? "No filter", selected: view.open == choice, startsGroup: index == 0,
                                        heading: index == 0 ? "Open status" : nil, keepsOpen: true) { view.open = choice })
        }
        if places.isEmpty {
            items.append(ActionMenuItem(label: "No locations yet", disabled: true, startsGroup: true, heading: "Location") {})
        }
        for (index, place) in places.enumerated() {
            let on = view.places.contains { $0.lowercased() == place.lowercased() }
            items.append(ActionMenuItem(label: place, selected: on, startsGroup: index == 0, heading: index == 0 ? "Location" : nil,
                                        keepsOpen: true) {
                view.places.removeAll { $0.lowercased() == place.lowercased() }
                if !on { view.places.append(place) }
            })
        }
        let covers: [CoverLetter?] = [nil] + CoverLetter.allCases.map(Optional.some)
        for (index, choice) in covers.enumerated() {
            items.append(ActionMenuItem(label: choice?.label ?? "No filter", selected: view.cover == choice, startsGroup: index == 0,
                                        heading: index == 0 ? "Cover letter" : nil, keepsOpen: true) { view.cover = choice })
        }
        if count > 0 {
            items.append(ActionMenuItem(label: "Clear filters", startsGroup: true) {
                view.status = []
                view.open = nil
                view.places = []
                view.cover = nil
            })
        }
        return items
    }
}
