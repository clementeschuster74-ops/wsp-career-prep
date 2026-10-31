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
// - The program tabs are the web's pills on iPad and Mac; on iPhone the system menu picker with the
//   full names (as Questions' view tabs), since five pills don't fit a phone's width.
// - The web's filter bar (a bold name above each control) is the bar's Filters menu: My status and
//   Location as checkmark lists that stay open while choices are made, Open status and Cover
//   letter as pickers; the search is the system search field. The icon fills while a filter is on.
// - The web's centered heading "Applications Tracker" is the bar's title.
// Native touches: the system search field, menus and pickers; the posting opens in the browser.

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
                    Image(icon: "lucide.search").font(.system(size: 40, weight: .light)).foregroundStyle(.muted)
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
            Picker("Program", selection: program) {
                ForEach(ApplicationProgram.allCases) { Text($0.label).tag($0) }
            }
            .systemSelect("Program", value: program.wrappedValue.label)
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

    var body: some View {
        let count = view.status.count + view.places.count + (view.open == nil ? 0 : 1) + (view.cover == nil ? 0 : 1)
        Menu {
            Menu("My status") {
                ForEach(ApplicationStage.allCases) { stage in
                    Toggle(stage.label, isOn: Binding(
                        get: { view.status.contains(stage) },
                        set: { if $0 { view.status.insert(stage) } else { view.status.remove(stage) } }
                    ))
                    .keepsMenuOpen()
                }
            }
            Picker("Open status", selection: $view.open) {
                Text("No filter").tag(ApplicationsLogic.OpenFilter?.none)
                ForEach(ApplicationsLogic.OpenFilter.allCases) { Text($0.label).tag(Optional($0)) }
            }
            .pickerStyle(.menu)
            Menu("Location") {
                if places.isEmpty {
                    Text("No locations yet")
                } else {
                    ForEach(places, id: \.self) { place in
                        let on = view.places.contains { $0.lowercased() == place.lowercased() }
                        Toggle(place, isOn: Binding(
                            get: { on },
                            set: { pick in
                                view.places.removeAll { $0.lowercased() == place.lowercased() }
                                if pick { view.places.append(place) }
                            }
                        ))
                        .keepsMenuOpen()
                    }
                }
            }
            Picker("Cover letter", selection: $view.cover) {
                Text("No filter").tag(CoverLetter?.none)
                ForEach(CoverLetter.allCases) { Text($0.label).tag(Optional($0)) }
            }
            .pickerStyle(.menu)
            if count > 0 {
                Divider()
                Button("Clear filters") {
                    view.status = []
                    view.open = nil
                    view.places = []
                    view.cover = nil
                }
            }
        } label: {
            Label("Filters", systemImage: count > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityValue(count > 0 ? "\(count) on" : "")
    }
}

private extension View {
    /// A menu choice that leaves the menu open, so several can be set in a row. The system's
    /// `.menuActionDismissBehavior(.disabled)` exists on iOS only; on the Mac the menu closes after
    /// each choice, as AppKit's menus do.
    @ViewBuilder func keepsMenuOpen() -> some View {
        #if os(iOS)
        menuActionDismissBehavior(.disabled)
        #else
        self
        #endif
    }
}
