import SwiftUI

// src/components/applications/Applications.tsx `ApplicationRow` and `StageSelect`: one row of the
// tracker. The firm (or one application at it) with its role, dates and notes opens the details;
// beside it the posting's link and the status, set right there. The status select is the system's
// menu with the web's pill label (a dot, its words and the select's chevron). On a phone, or at large
// text sizes, a row that doesn't fit on one line puts the status under the firm, as the web wraps it.

struct ApplicationRow: View {
    let row: ApplicationsLogic.Row
    let open: () -> Void
    let setStage: @MainActor @Sendable (ApplicationStage) -> Void

    /// The firm and role: what the controls are named for.
    private var name: String {
        guard let role = row.app?.role, !role.isEmpty else { return row.firm }
        return "\(row.firm), \(role)"
    }

    var body: some View {
        let details = ApplicationsLogic.details(row.app)
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 8) {
                info(details)
                controls
            }
            VStack(alignment: .leading, spacing: 0) {
                info(details)
                controls
            }
        }
    }

    // MARK: The details

    /// Opens the application (or the listed firm) in the sheet.
    private func info(_ details: [String]) -> some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.firm)
                    .font(.inter(.semibold, size: 16, relativeTo: .body))
                    .foregroundStyle(.inkStrong)
                if !details.isEmpty {
                    Text(details.joined(separator: " · "))
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.muted)
                }
                if let notes = row.app?.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.cardBody)
                        .padding(.top, 2)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: Self.target, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel((["Details for \(row.firm)"] + details + [row.app?.notes ?? ""]).filter { !$0.isEmpty }.joined(separator: ", "))
    }

    // MARK: The posting and the status

    private var controls: some View {
        HStack(spacing: 4) {
            if let link = row.app?.link, let url = URL(string: link) {
                Link(destination: url) {
                    Image(icon: "lucide.external-link")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(.iconMuted)
                        .frame(width: Self.target, height: Self.target)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Open the posting for \(name)")
                .help("Open the posting")
            }
            StatusMenu(stage: row.stage, name: name, set: setStage)
        }
    }

    /// The web's 44 pt touch rule; the Mac's 36 pt pill.
    fileprivate static var target: CGFloat {
        #if os(macOS)
        36
        #else
        44
        #endif
    }
}

/// `StageSelect`: the status, set in place. A ring before applying, Prep Cyan while it's in play,
/// green for an offer, grey once rejected; the words say it too.
private struct StatusMenu: View {
    let stage: ApplicationStage
    let name: String
    let set: @MainActor @Sendable (ApplicationStage) -> Void

    var body: some View {
        Menu {
            Picker("Status", selection: Binding(get: { stage }, set: set)) {
                ForEach(ApplicationStage.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 8) {
                dot
                Text(stage.label)
                    .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(stage == .notApplied ? Color.muted : .inkStrong)
                Image(icon: "lucide.chevron-down")
                    .imageScale(.small)
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(Color.surface, in: .capsule)
            .overlay { Capsule().strokeBorder(Color.controlBorder) }
            .frame(minHeight: ApplicationRow.target)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Status, \(name)")
        .accessibilityValue(stage.label)
    }

    @ViewBuilder private var dot: some View {
        Group {
            switch stage {
            case .notApplied: Circle().strokeBorder(Color.status, lineWidth: 1.5)
            case .offer: Circle().fill(Color.progress)
            case .rejected: Circle().fill(Color.iconFaint)
            case .applied, .onlineTest, .interview, .superday: Circle().fill(Color.brand)
            }
        }
        .frame(width: 8, height: 8)
        .accessibilityHidden(true)
    }
}
