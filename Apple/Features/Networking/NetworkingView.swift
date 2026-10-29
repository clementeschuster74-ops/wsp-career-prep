import SwiftUI

// resume-builder/app/crm.mjs `mountCrm` (render, renderList, the filters and the empty states) and
// crm.css: Networking, native. The web's three views (Contacts, Firms, Follow-ups, with the number
// due on Follow-ups) are a segmented control under the system navigation bar; the web's search,
// filter and sort are the system search field and two menus; its records are a list. A record opens
// in `CrmDetailViews`: pushed on iPhone ("Back to list" is the system back button), and on iPad and
// Mac beside the list, as the web's two columns (`.crm-columns.has-detail`). Add is the bar's plus
// (hidden while the view has nothing, as the web hides it, because the empty state has the button),
// and the web's Manage data is the bar's download button (`CrmDataSheet`). Archive and Restore (the
// web's only way to remove a record) and Complete are swipe actions and context menu items.
//
// What changed and why: the web pages 40 records at a time with Previous and Next, which a lazy
// list makes unnecessary. The web's "Import Gmail" is left out: the gateway refuses it when hosted
// ("the desktop OAuth connection is one shared server session", runtime/resume/server.py) and it
// needs the student's own Google OAuth client file and a Google sign-in, which is an owner decision.

struct NetworkingView: View {
    @State private var store = CrmStore.shared
    @State private var screen = CrmScreen()
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize

    init() {}


    /// The view has no records at all and nothing narrows it (`emptyCollection`).
    private var emptyCollection: Bool {
        let count = switch screen.section {
        case .contacts: store.data.contacts.count
        case .firms: store.data.firms.count
        case .tasks: store.data.tasks.count
        }
        return count == 0 && screen.query.trimmed.isEmpty && screen.filter == screen.section.defaultFilter
    }

    var body: some View {
        @Bindable var screen = screen
        Group {
            if regular {
                HStack(spacing: 0) {
                    listPane.frame(minWidth: 340, idealWidth: 400, maxWidth: 440)
                    Divider()
                    detailPane.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                listPane
                    .navigationDestination(item: $screen.selection) { id in
                        CrmDetailView(section: screen.section, id: id, screen: screen, showsHeading: false)
                    }
            }
        }
        .background(.page)
        .navigationTitle("Networking")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .searchable(text: $screen.query, prompt: screen.section.searchPrompt)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if !emptyCollection {
                    Button { screen.add(in: store) } label: { Label(screen.section.addTitle, icon: "lucide.plus") }
                        .disabled(!store.error.isEmpty)
                }
                Button { screen.managingData = true } label: { Label("Manage data", icon: "lucide.download") }
            }
        }
        .sheet(item: $screen.form) { form in CrmFormSheet(form: form, screen: screen) }
        .sheet(isPresented: $screen.managingData) { CrmDataSheet(screen: screen) }
        .resumeToast($screen.toast)
        .task { await screen.directory.load() }
    }

    // MARK: The list

    private var listPane: some View {
        let items = CrmLogic.items(screen.section, store.data, query: screen.query, filter: screen.filter, newestFirst: screen.newestFirst)
        // At accessibility sizes the controls take half the screen, so they scroll with the list.
        let scrolls = typeSize.isAccessibilitySize && !items.isEmpty && store.error.isEmpty && !emptyCollection
        return VStack(spacing: 0) {
            if !scrolls { controls }
            if !store.error.isEmpty { problem }
            if emptyCollection, store.error.isEmpty {
                emptyView
            } else if items.isEmpty {
                noMatches
            } else {
                list(items, controls: scrolls)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            sectionPicker
            // The web hides search, filter and sort while the view has no records at all.
            if !emptyCollection {
                ViewThatFits(in: .horizontal) {
                    HStack { filterMenu; Spacer(minLength: 12); sortMenu }
                    VStack(alignment: .leading, spacing: 4) { filterMenu; sortMenu }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder private var sectionPicker: some View {
        let due = CrmLogic.dueCount(store.data)
        let picker = Picker("Networking views", selection: Binding(get: { screen.section }, set: { screen.show($0) })) {
            ForEach(CrmSection.allCases) { section in
                if section == .tasks, due > 0 {
                    Text("Follow-ups · \(due)").tag(section).accessibilityLabel("Follow-ups, \(due) due")
                } else {
                    Text(section.title).tag(section)
                }
            }
        }
        if typeSize.isAccessibilitySize {
            picker.pickerStyle(.menu).labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private var filterMenu: some View {
        let current = screen.section.filters.first { $0.id == screen.filter }?.label ?? ""
        return Menu {
            Picker("Filter records", selection: $screen.filter) {
                ForEach(screen.section.filters, id: \.id) { Text($0.label).tag($0.id) }
            }
        } label: {
            menuLabel(current)
        }
        .accessibilityLabel("Filter records")
        .accessibilityValue(current)
    }

    private var sortMenu: some View {
        let current = screen.newestFirst ? "Recently added" : screen.section.defaultSortTitle
        return Menu {
            Picker("Sort records", selection: $screen.newestFirst) {
                Text(screen.section.defaultSortTitle).tag(false)
                Text("Recently added").tag(true)
            }
        } label: {
            menuLabel(current)
        }
        .accessibilityLabel("Sort records")
        .accessibilityValue(current)
    }

    private func menuLabel(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text).font(.inter(.medium, size: 14, relativeTo: .subheadline))
            Image(icon: "lucide.chevron-down").font(.system(size: 12))
        }
        .foregroundStyle(.brand)
        .frame(minHeight: 44)
        .contentShape(.rect)
        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
    }

    private func list(_ items: [CrmLogic.Item], controls scrolling: Bool) -> some View {
        List {
            if scrolling {
                controls.listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            Section {
                ForEach(items) { item in
                    Button { screen.selection = item.id } label: {
                        CrmRow(item: item, section: screen.section)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(regular && screen.selection == item.id ? Color.brandSoft : Color.surface)
                    .accessibilityAddTraits(regular && screen.selection == item.id ? .isSelected : [])
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) { archiveButton(item) }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        if screen.section == .tasks, !item.archived, let task = store.followUp(item.id) {
                            Button { toggle(task) } label: { Label(task.completedAt.isEmpty ? "Complete" : "Reopen", icon: "lucide.check") }
                                .tint(.brand)
                        }
                    }
                    .contextMenu {
                        Button { screen.selection = item.id } label: { Label("Open", icon: "lucide.file-text") }
                        archiveButton(item)
                    }
                }
            } header: {
                // The web's `#crm-result-count` (role="status").
                Text(CrmLogic.countLine(items.count, screen.section))
                    .font(.inter(.medium, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
                    .textCase(nil)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func archiveButton(_ item: CrmLogic.Item) -> some View {
        Button {
            archive(item)
        } label: {
            Label(item.archived ? "Restore" : "Archive", systemImage: item.archived ? "arrow.uturn.backward" : "archivebox")
        }
        .tint(item.archived ? .brand : .muted)
        .disabled(!store.error.isEmpty)
    }

    private func archive(_ item: CrmLogic.Item) {
        switch screen.section {
        case .contacts: screen.archive(item.id, !item.archived, in: \.contacts, store: store)
        case .firms: screen.archive(item.id, !item.archived, in: \.firms, store: store)
        case .tasks: screen.archive(item.id, !item.archived, in: \.tasks, store: store)
        }
    }

    private func toggle(_ task: CrmFollowUp) {
        screen.toggle(task, store: store)
    }

    // MARK: States

    /// The web's `.crm-notice.is-error` with Reload records.
    private var problem: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.error)
                .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.weak)
            Button("Reload records") {
                let ok = store.reload()
                screen.say(ok ? "Records reloaded." : store.error)
            }
            .pillButton(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
    }

    private var emptyView: some View {
        let copy: (title: String, message: String) = switch screen.section {
        case .contacts: ("Start with one connection", "Add a contact to keep their firm, conversations, and follow-ups in one place.")
        case .firms: ("Keep your target firms together", "Add a firm, then connect the people you meet there.")
        case .tasks: ("Give a conversation its next step", "Schedule a follow-up with a contact. You’ll see what’s due here when you return.")
        }
        let needsContact = screen.section == .tasks && !store.data.contacts.contains { !$0.archived }
        // As Questions' empty lists (the web's crm-empty, 2026-10-28): a plain 40 pt icon, the title
        // and the one way to fill it, Import contacts first beside Add contact; the line under the
        // title is for VoiceOver only.
        return EmptyState(copy.title) {
            Image(icon: screen.section == .tasks ? "lucide.calendar-days" : "lucide.users-round")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.muted)
        } detail: {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel(copy.message)
        } actions: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { emptyActions(needsContact) }
                VStack(spacing: 8) { emptyActions(needsContact) }
            }
        }
    }

    @ViewBuilder private func emptyActions(_ needsContact: Bool) -> some View {
        if screen.section == .contacts {
            Button("Import contacts") { screen.managingData = true }
                .pillButton(.secondary)
        }
        Button(needsContact ? "Add a contact first" : screen.section.addTitle) {
            if needsContact { screen.show(.contacts) }
            screen.add(in: store)
        }
        .pillButton(.primary)
    }

    /// `empty('No matches here', …)` and the web's empty filtered states.
    @ViewBuilder private var noMatches: some View {
        let filtered = !screen.query.trimmed.isEmpty || screen.filter != screen.section.defaultFilter
        EmptyState(filtered ? "No matches here" : screen.section == .tasks ? "No open follow-ups" : "No active \(screen.section.title.lowercased())",
                   message: filtered ? "Try another filter or clear your search."
                       : screen.section == .tasks ? "Use the filters to see completed or archived follow-ups." : "Use the Archived filter to find and restore your records.") {
            Image(icon: "lucide.search").font(.system(size: 32)).foregroundStyle(.muted)
        } actions: {
            if filtered {
                Button("Clear filters") { screen.show(screen.section) }.pillButton(.secondary)
            }
        }
    }

    // MARK: The detail side (iPad and Mac)

    @ViewBuilder private var detailPane: some View {
        if let id = screen.selection {
            CrmDetailView(section: screen.section, id: id, screen: screen, showsHeading: true)
                .id(id)
        } else {
            EmptyState("Select a record", message: "Open a \(screen.section == .tasks ? "follow-up" : screen.section == .firms ? "firm" : "contact") to see its details.") {
                Image(icon: "lucide.users-round").font(.system(size: 32)).foregroundStyle(.muted)
            }
        }
    }
}

/// One record in a list: who or what, where, and the next step, wrapped rather than cut at large
/// text sizes.
private struct CrmRow: View {
    let item: CrmLogic.Item
    let section: CrmSection
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Text(initials)
                    .font(.inter(.semibold, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.brand)
                    .frame(width: 36, height: 36)
                    .background(.brandSoft, in: .circle)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.inter(.semibold, size: 16, relativeTo: .body)).foregroundStyle(.ink)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle).font(.inter(.regular, size: 14, relativeTo: .subheadline)).foregroundStyle(.muted)
                }
                if !item.email.isEmpty {
                    Text(item.email).font(.inter(.regular, size: 13, relativeTo: .footnote)).foregroundStyle(.muted)
                }
                // The web's second and third columns (Relationship / Focus / Contact, Next step / Connections / Due).
                let middle = Text(item.middle).foregroundStyle(section == .contacts ? Color.brand : Color.muted)
                let trailing = HStack(spacing: 6) {
                    if item.overdue { Circle().fill(Color.weak).frame(width: 8, height: 8).accessibilityHidden(true) }
                    Text(item.trailing).foregroundStyle(item.overdue ? Color.weak : Color.muted).fontWeight(item.overdue ? .semibold : .regular)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { middle; Text("·").foregroundStyle(.muted).accessibilityHidden(true); trailing }
                    VStack(alignment: .leading, spacing: 2) { middle; trailing }
                }
                .font(.inter(.medium, size: 13, relativeTo: .footnote))
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens details")
    }

    /// The web's avatar: the first letters of the first two words.
    private var initials: String {
        item.title.trimmed.split(whereSeparator: \.isWhitespace).prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}
