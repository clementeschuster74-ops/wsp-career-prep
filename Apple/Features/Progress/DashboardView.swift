import SwiftUI

/// src/components/report/Dashboard.tsx: `Bar`, the thin meter Home and PlacementTestView use (the
/// web's Panel is Home's `HomeTile`); the weekly goal is Home's (HomeGlance.swift), and the
/// interview date field the profile's.

// MARK: - Bar

/// A thin meter, the system's progress view in the web's bar: a 6 pt round track in ink at 10%
/// with a Meter green fill (`h-1.5 rounded-full bg-ink/10` and `bg-meter`, Dashboard.tsx:51-53).
/// The system's linear style draws its own grey track at its own height, so the bar carries the
/// web's. Decorative, as on the web: the figure beside it is what VoiceOver reads.
struct Bar: View {
    let value: Double
    /// The web's `h-1.5`; the placement runner's is `h-1`.
    var height: CGFloat = 6
    /// The fill: Meter, or Progress for the level ladder's rungs (`bg-progress`).
    var tint: Color = .meter

    var body: some View {
        ProgressView(value: Double(DashboardRules.fill(value)), total: 100)
            .progressViewStyle(MeterStyle(height: height, fill: tint))
            .motion(Motion.morph, value: value)
            .accessibilityHidden(true)
    }
}

/// The web's `<input type="date">`, which may be empty (no interview yet), on the Welcome's day
/// helpers (`Welcome.day`, `Welcome.dayText`). Set, it is the system's compact date picker with a
/// clear button beside it; empty, the web's field with "mm/dd/yyyy", a button that starts it on today.
struct InterviewDateField: View {
    @Binding var date: String

    var body: some View {
        if let value = Welcome.day(date) {
            HStack(spacing: 4) {
                DatePicker(
                    "Interview date",
                    selection: Binding(get: { value }, set: { date = Welcome.dayText($0) }),
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                // The quiet pill as an icon: 44 pt on iPhone and iPad.
                Button {
                    date = ""
                } label: {
                    Label("Clear interview date", icon: "lucide.x")
                }
                .labelStyle(.iconOnly)
                .pillButton(.quiet)
            }
        } else {
            Button {
                date = Welcome.dayText(Date(timeIntervalSince1970: Progress.now() / 1000))
            } label: {
                // The web's field: 14 pt Ink Strong on Surface in the Control Border box
                // (Dashboard.tsx:216-217).
                Text(verbatim: "mm/dd/yyyy")
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.inkStrong)
            }
            .outlineButton(.box, border: .controlBorder)
            // Named for what it does: the row's own label is already "Interview date", and two
            // elements with one name in a row leave VoiceOver, Voice Control and UI tests guessing
            // which is the button.
            .accessibilityLabel("Set interview date")
        }
    }
}

// MARK: - Rules

/// The panels' pure logic, pinned to the web by Apple/Tests/DashboardTests.swift.
enum DashboardRules {
    /// The meter's fill in whole percent: `Math.round(clamp(value, 0, 1) * 100)`.
    static func fill(_ value: Double) -> Int {
        let v = value.isNaN ? 0 : min(1, max(0, value))
        return Int((v * 100 + 0.5).rounded(.down))
    }
}
