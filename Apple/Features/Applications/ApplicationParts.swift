import SwiftUI

// src/components/applications: the pieces the tracker's table (iPad and Mac) and its rows (iPhone)
// share: the star, the status menu (StatusMenu.tsx), the program's short name with its link, the
// tier band's fold mark, and how a date cell is colored.

/// The star leading a firm's row: a bank the student follows, whose dates show on Home.
struct ApplicationStar: View {
    let firm: String
    let starred: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            MarkIcon(.star, size: 18, filled: starred, fillColor: .markStarFill)
                .foregroundStyle(starred ? Color.markStar : .iconMuted)
                .frame(width: ApplicationMetrics.target, height: ApplicationMetrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Star \(firm)")
        .accessibilityAddTraits(starred ? [.isSelected, .isToggle] : .isToggle)
        .sensoryFeedback(.selection, trigger: starred)
        .help("Star \(firm)")
    }
}

/// StatusMenu.tsx: the student's status, set in place. The system menu with its checkmark (form
/// controls go native, DESIGN.md); its label is the web's: the status in its color, upright except
/// Not Applied (Weak red italic, as Trackr), with the chevron.
struct ApplicationStatusMenu: View {
    let stage: ApplicationStage
    let name: String
    /// The chevron at the cell's far end (the table), or right after the words (iPhone rows).
    var fills = false
    let set: (ApplicationStage) -> Void

    var body: some View {
        Menu {
            Picker("My status", selection: Binding(get: { stage }, set: set)) {
                ForEach(ApplicationStage.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 6) {
                Text(stage.label)
                    .font(.inter(stage == .offer ? .bold : .regular, size: 14, relativeTo: .subheadline))
                    .italic(stage == .notApplied)
                    .foregroundStyle(Self.tone(stage))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if fills { Spacer(minLength: 0) }
                Image(icon: "lucide.chevron-down")
                    .imageScale(.small)
                    .foregroundStyle(.inkStrong)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: ApplicationMetrics.target)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .accessibilityLabel("My status, \(name)")
        .accessibilityValue(stage.label)
        .sensoryFeedback(.selection, trigger: stage)
    }

    /// StatusMenu.tsx `TONE`: Prep Cyan while the process runs, plain once merely interested,
    /// green for an offer, Weak red when rejected or not applied, muted when not interested.
    static func tone(_ stage: ApplicationStage) -> Color {
        switch stage {
        case .interested: .inkStrong
        case .offer: .progress
        case .rejected, .notApplied: .weak
        case .notInterested: .muted
        case .applied, .onlineTest, .caseStudy, .hirevue, .phone, .video, .interview, .superday: .brand
        }
    }
}

/// Applications.tsx `ProgramName`: the program's short name, linked to its posting (the system
/// browser) when there is one; the full title is the accessible name. With nothing to show and the
/// firm's boards read, "Not open".
struct ApplicationProgramName: View {
    let name: String
    let link: String
    var notOpen = false

    var body: some View {
        if notOpen {
            Text("Not open").font(Self.font).foregroundStyle(.muted)
        } else {
            let short = Text(verbatim: ProgramName.short(name)).font(Self.font)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if let url = URL(string: link), !link.isEmpty {
                Link(destination: url) { short.foregroundStyle(.brand) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("\(name) (opens in the browser)")
                    .help(name)
            } else {
                short.foregroundStyle(.inkStrong)
                    .accessibilityLabel(name)
                    .help(name)
            }
        }
    }

    private static let font = Font.inter(.regular, size: 14, relativeTo: .subheadline)
}

/// A tier band's plus: while the group is open it turns a half turn and its upright stroke folds
/// away, leaving a minus (Applications.tsx `FoldIcon`).
struct ApplicationFoldIcon: View {
    let open: Bool
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 14

    var body: some View {
        ZStack {
            Capsule().frame(width: size * 0.62, height: size / 7)
            Capsule().frame(width: size / 7, height: size * 0.62).scaleEffect(y: open ? 0 : 1)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(open ? 180 : 0))
        .accessibilityHidden(true)
    }
}

/// How a date reads (Applications.tsx `OpensCell` and the closes cell): the opening day green while
/// open and blue, semibold, in its first week; the closing day green while open, muted once closed.
struct ApplicationDateStyle {
    let fill: Color?
    let ink: Color
    let bold: Bool
    /// What VoiceOver hears after the date.
    let note: String

    static func opens(_ opens: String?, closes: String?) -> ApplicationDateStyle {
        let open = ApplicationsStore.openStatus(opens: opens, closes: closes) == .open
        let recent = ApplicationsStore.recentlyOpened(opens: opens, closes: closes)
        return open
            ? ApplicationDateStyle(fill: recent ? .dateSoon : .dateOpen, ink: recent ? .onDateSoon : .onDateOpen,
                                   bold: recent, note: recent ? "recently opened" : "open now")
            : ApplicationDateStyle(fill: nil, ink: .inkStrong, bold: false, note: "")
    }

    static func closes(_ closes: String?, opens: String?) -> ApplicationDateStyle {
        switch ApplicationsStore.openStatus(opens: opens, closes: closes) {
        case .open where closes != nil: ApplicationDateStyle(fill: .dateOpen, ink: .onDateOpen, bold: false, note: "open now")
        case .closed: ApplicationDateStyle(fill: nil, ink: .muted, bold: false, note: "")
        default: ApplicationDateStyle(fill: nil, ink: .inkStrong, bold: false, note: "")
        }
    }
}

enum ApplicationMetrics {
    /// The web's 44 pt touch rule; the Mac's 36 pt.
    static var target: CGFloat {
        #if os(macOS)
        36
        #else
        44
        #endif
    }

    static let text = Font.inter(.regular, size: 14, relativeTo: .subheadline)
}
