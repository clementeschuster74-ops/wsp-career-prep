import SwiftUI

/// A Networking view with no records yet, as a start rather than an empty state (owner,
/// 2026-11-11: a mostly empty screen is a defect; no decorative icon; say a thing once): the
/// heading, the one way to add as the 3D button, Import contacts under it on Contacts, then on
/// Contacts and Firms the firms the student tracks in Applications, each opening the Add form
/// already holding that firm. Nothing is saved until the student saves the form.
struct NetworkingStart: View {
    let screen: CrmScreen
    let store: CrmStore
    @State private var applications = ApplicationsStore.shared

    var body: some View {
        let section = screen.section
        let needsContact = section == .tasks && !store.data.contacts.contains { !$0.archived }
        let firms = section == .tasks ? [] : Self.firmNames(
            applications.applications.map(\.firm),
            without: section == .firms ? store.data.firms.map(\.name) : [])
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: Space.snug) {
                    heading(title)
                    Button {
                        if needsContact { screen.show(.contacts) }
                        screen.add(in: store)
                    } label: {
                        Label { Text(needsContact ? "Add a contact first" : section.addTitle) } icon: { Image(icon: "lucide.plus") }
                            .labelStyle(.chip)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ChunkyButtonStyle())
                    if section == .contacts {
                        Button { screen.managingData = true } label: { Text("Import contacts").frame(maxWidth: .infinity) }
                            .pillButton(.secondary, size: .large)
                    }
                }
                if !firms.isEmpty {
                    VStack(alignment: .leading, spacing: Space.snug) {
                        heading("From your tracker")
                        HomeRowGroup {
                            ForEach(firms, id: \.self) { firm in
                                FirmRow(name: firm, label: section == .contacts ? "Add a contact at \(firm)" : "Add \(firm)") {
                                    screen.present(section == .contacts ? .contact(id: "", firmId: "", firmName: firm) : .firm(id: "", name: firm), in: store)
                                }
                            }
                        }
                        .homeGroupCard(.plain)
                    }
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.loose)
        }
    }

    private var title: String {
        switch screen.section {
        case .contacts: "Start with one connection"
        case .firms: "Keep your target firms together"
        case .tasks: "Give a conversation its next step"
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .textStyle(.title1)
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// The tracker's firm names as start rows: trimmed, blank ones left out, one per name ignoring
    /// case (the first spelling wins), in the tracker's order, and none the CRM already has
    /// (`existing`, passed on Firms only).
    nonisolated static func firmNames(_ tracked: [String], without existing: [String] = []) -> [String] {
        var seen = Set(existing.map { $0.trimmed.lowercased() })
        return tracked.compactMap { name in
            let name = name.trimmed
            return !name.isEmpty && seen.insert(name.lowercased()).inserted ? name : nil
        }
    }
}

/// A tracked firm: its name, wrapping, and a plain plus; the whole row is the button (as Study
/// Sets' StartRow).
private struct FirmRow: View {
    let name: String
    let label: String
    let action: () -> Void

    @ScaledMetric(relativeTo: .title3) private var glyph: CGFloat = 20

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.snug) {
                Text(name)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(icon: "lucide.plus")
                    .font(.system(size: glyph))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
    }
}
