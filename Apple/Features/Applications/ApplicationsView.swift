import SwiftUI

// src/components/applications/Applications.tsx: the application tracker, native. The banks a student
// applies to, grouped Bulge Bracket, Elite Boutique, Middle Market, then More banks (folded until
// opened) and the firms they added themselves (Your firms). Each row is a firm (or one application at
// it) with its status set right there; the row opens the rest (role, dates, posting, notes) in a
// sheet, which is also where an application is added or removed. Above the list: Show, the web's
// strip of how many are at each stage, which also picks what's shown. Search and Sort are the system
// search field and a bar menu.
//
// What changed and why, on every width:
// - The web's Show strip (tabs with a count each; a select on phones) is a Show select with the
//   counts in its options ("Interview (2)"), as Questions' Topic select replaced the web's chips
//   (ChapterTabs): the system's menu, the same on iPhone, iPad and Mac.
// - The web's Add application button and Sort select are bar items (a plus, and a menu of the four
//   orders); search is the system's search field. What's shown, searched and sorted stays with this
//   screen while it is open; the web keeps it in its address.
// - The web's heading and its line under it: the heading is the bar's title; the line, saved on
//   this device instead of in this browser, is the list's first row.
// - The firm field's suggestions (the web's datalist) list under the field as you type.
// - The web's details dialog is a form sheet with Cancel and Add or Save in its bar. It asks before
//   discarding what was typed, which the web's dialog doesn't: a swipe down must not lose a note.
// Native touches: the system list, menus, pickers, date pickers, search field and sheet; the posting
// opens in the system browser.

struct ApplicationsView: View {
    @Environment(ApplicationsStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var show = ApplicationsLogic.Show.all
    @State private var sort = ApplicationsLogic.Sort.firm
    @State private var query = ""
    /// Groups the student opened or folded; until then More banks is folded in All firms.
    @State private var folds: [Firms.GroupID: Bool] = [:]
    @State private var editing: Editing?

    /// What the sheet is open on: an application, a listed firm not tracked yet, or a new one.
    private struct Editing: Identifiable {
        var app: JobApplication?
        var firm = ""

        var id: String { app?.id ?? "firm:\(firm)" }
    }

    var body: some View {
        let groups = ApplicationsLogic.groups(store.applications)
        let shown = ApplicationsLogic.visible(groups, show: show, query: query, sort: sort)
        VStack(spacing: 0) {
            showSelect(groups)
            if shown.isEmpty {
                emptyState
            } else {
                list(shown)
            }
        }
        // One column up to the web's 1120 pt on iPad and Mac.
        .frame(maxWidth: 1120)
        .frame(maxWidth: .infinity)
        .background(.page)
        .navigationTitle("Applications")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .searchable(text: $query, prompt: "Search firms and roles")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                sortMenu
                Button { editing = Editing() } label: { Label("Add application", icon: "lucide.plus") }
            }
        }
        .sheet(item: $editing) { ApplicationForm(app: $0.app, firm: $0.firm) }
    }

    // MARK: Show and Sort

    /// The web's `<select>` for phones: "Show", options read "Interview (2)".
    private func showSelect(_ groups: [ApplicationsLogic.Group]) -> some View {
        let option = { (show: ApplicationsLogic.Show) in
            "\(show.label) (\(ApplicationsLogic.count(show, groups, store.applications)))"
        }
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Text("Show")
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
            Picker("Show", selection: $show) {
                ForEach(ApplicationsLogic.Show.options) { Text(verbatim: option($0)).tag($0) }
            }
            .systemSelect("Show", value: option(show))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $sort) {
                ForEach(ApplicationsLogic.Sort.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Sort", icon: "lucide.arrow-down-up")
        }
        .accessibilityValue(sort.label)
    }

    // MARK: The list

    private func list(_ shown: [ApplicationsLogic.Group]) -> some View {
        List {
            Text("Set each firm’s status as you apply, and add any firm that isn’t listed. Open a row for its role, dates, posting and notes. Saved on this device.")
                .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.cardBody)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            ForEach(shown) { group in
                let folded = isFolded(group.id)
                header(group, folded: folded)
                if !folded {
                    ForEach(group.rows) { row in
                        ApplicationRow(
                            row: row,
                            open: { editing = Editing(app: row.app, firm: row.firm) },
                            setStage: { store.setStage($0, of: row) }
                        )
                        .listRowBackground(Color.surface)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func isFolded(_ id: Firms.GroupID) -> Bool {
        folds[id] ?? ApplicationsLogic.startsFolded(id, show: show, query: query)
    }

    /// A group's name and how many rows it shows; opens and folds it.
    private func header(_ group: ApplicationsLogic.Group, folded: Bool) -> some View {
        Button {
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { folds[group.id] = !folded }
        } label: {
            HStack(spacing: 6) {
                Image(icon: "lucide.chevron-down")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.iconMuted)
                    .rotationEffect(.degrees(folded ? -90 : 0))
                    .accessibilityHidden(true)
                Text(group.label)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                Text("\(group.rows.count)")
                    .textStyle(.label)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(folded ? "Collapsed" : "Expanded")
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 0, trailing: 16))
    }

    // MARK: Nothing to show

    private var emptyState: some View {
        let copy = ApplicationsLogic.empty(show: show, query: query)
        return EmptyState(copy.title, message: copy.message) {
            Image(icon: Utils.trim(query).isEmpty ? "lucide.briefcase-business" : "lucide.search")
                .font(.system(size: 32))
                .foregroundStyle(.muted)
        } actions: {
            Button("Show all firms") {
                show = .all
                query = ""
            }
            .pillButton(.secondary)
        }
    }
}

#Preview {
    NavigationStack {
        ApplicationsView()
    }
    .environment(ApplicationsStore(defaults: nil))
}
