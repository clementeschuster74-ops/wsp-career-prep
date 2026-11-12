import SwiftUI

// The progress moments, the streak's twin (StreakMoments.swift): when an answer closes the weekly
// goal or lifts the level while the app is open, a sheet says so once, in the streak milestone's
// shape (one image, the words, Continue) with a success haptic:
//   - the weekly goal: the week's ring closing in Progress Green, "20 of 20 this week.", and an
//     offer to raise the goal one step;
//   - a new level: the ladder with the new level's rung filling, its name, what the next one takes.
// Nothing is said at launch or for progress already there, the goal once a week, a level only above
// the highest ever said. A sheet waits until nothing else is presented, and after a streak sheet due
// from the same answer; the weekly goal before the level.

extension View {
    /// Mounts the watcher and its sheet over the shell, after `streakMoments`. `active` is false
    /// while the welcome covers the app.
    func progressMoments(active: Bool) -> some View {
        modifier(ProgressWatcher(active: active))
    }
}

/// Whether the streak has a sheet up or waiting (StreakWatcher sets it), so these follow it.
struct StreakSheetDue: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// What to say when practice moves the week or the level.
enum ProgressMoment: Equatable, Identifiable {
    /// The goal reached: this week's practice before the answer (where the ring starts), after it,
    /// and the goal.
    case weeklyGoal(was: Int, done: Int, goal: Int)
    case level(Readiness.Level)

    var id: String {
        switch self {
        case .weeklyGoal: "weekly-goal"
        case .level(let level): "level-\(level.rawValue)"
        }
    }

    /// What the rules compare between two looks.
    struct Look: Equatable {
        /// This week's practice (`Activity.practiceThisWeek`).
        var done: Int
        /// The technical level's index.
        var level: Int
        var role: String
    }

    /// The moments for a progress update, weekly goal first. `seen` is the last look, nil at the
    /// first (nothing is said for progress already there). The goal fires when practice rose across
    /// it, at most once a week (`celebratedWeek`, the last week it did): changing the goal never
    /// fires it. A level fires when it rose since the last look, for the same role, and above the
    /// highest ever said (`celebratedLevel`; nil, never stored, says nothing).
    static func moments(
        now: Look, seen: Look?, goal: Int, week: String, celebratedWeek: String?, celebratedLevel: Int?
    ) -> [ProgressMoment] {
        guard let seen else { return [] }
        var out: [ProgressMoment] = []
        if now.done > seen.done, seen.done < goal, goal <= now.done, celebratedWeek != week {
            out.append(.weeklyGoal(was: seen.done, done: now.done, goal: goal))
        }
        if now.role == seen.role, now.level > seen.level, let celebratedLevel, now.level > celebratedLevel,
           Readiness.LEVELS.indices.contains(now.level) {
            out.append(.level(Readiness.LEVELS[now.level]))
        }
        return out
    }

    /// The moment to show now: none while a streak sheet is up or due, else the first waiting.
    static func next(_ queue: [ProgressMoment], streakDue: Bool) -> ProgressMoment? {
        streakDue ? nil : queue.first
    }

    /// The week a goal moment belongs to: its Sunday's day key, as the weekly goal counts weeks.
    static func weekKey(_ now: Double) -> String {
        let calendar = Calendar.current
        let date = Date(timeIntervalSince1970: now / 1000)
        let sunday = calendar.date(byAdding: .day, value: 1 - calendar.component(.weekday, from: date), to: calendar.startOfDay(for: date)) ?? date
        return Activity.dayKey(sunday.timeIntervalSince1970 * 1000)
    }

    /// The level sheet's line: what the next level takes as a sentence ("18 questions to Managing
    /// Director.", "Raise your average to reach Associate."), or "The top level.".
    static func levelSentence(_ r: Readiness.Report) -> String {
        if r.technical.done { return "The top level." }
        let line = HomeRules.levelLine(r)
        // The VoiceOver name without the level: "Analyst, 18 questions to Associate".
        let spoken = line.label.dropFirst(line.level.count + 2)
        return spoken.prefix(1).uppercased() + spoken.dropFirst() + "."
    }
}

private struct ProgressWatcher: ViewModifier {
    let active: Bool

    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(\.content) private var catalog
    @State private var seen: ProgressMoment.Look?
    /// Moments waiting for whatever is presented over the app (a streak sheet first) to close.
    @State private var queue: [ProgressMoment] = []
    @State private var sheet: ProgressMoment?
    @State private var streakDue = false

    private static let weekKey = "goal:celebrated-week"
    private static let levelKey = "level:celebrated-index"

    private struct Key: Equatable {
        let state: Progress.State
        let role: String
        let active: Bool
    }

    private struct Wait: Equatable {
        let first: ProgressMoment?
        let free: Bool
    }

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(StreakSheetDue.self) { due in
                MainActor.assumeIsolated { streakDue = due }
            }
            .sheet(item: $sheet) { moment in
                ProgressMomentSheet(moment: moment) { sheet = nil }
            }
            // As a moment shows, not again as it closes.
            .sensoryFeedback(.success, trigger: sheet?.id) { _, now in now != nil }
            .task(id: Key(state: progress.state, role: roles.role, active: active)) {
                guard active else { return }
                let now = ProgressMoment.Look(
                    done: Activity.practiceThisWeek(progress.state),
                    level: Readiness.reportCard(roles.role, progress.state.drills, in: catalog).overall.levelIndex,
                    role: roles.role)
                defer { seen = now }
                let defaults = StoreFiles.defaults
                // A device that never stored the highest level said starts from where the student is.
                if defaults.object(forKey: Self.levelKey) == nil { defaults.set(now.level, forKey: Self.levelKey) }
                let week = ProgressMoment.weekKey(Progress.now())
                let moments = ProgressMoment.moments(
                    now: now, seen: seen, goal: goals.goals.weeklyGoal, week: week,
                    celebratedWeek: defaults.string(forKey: Self.weekKey),
                    celebratedLevel: defaults.object(forKey: Self.levelKey) as? Int)
                for moment in moments {
                    switch moment {
                    case .weeklyGoal: defaults.set(week, forKey: Self.weekKey)
                    case .level: defaults.set(now.level, forKey: Self.levelKey)
                    }
                }
                queue += moments
            }
            #if DEBUG
            .task(id: active) { showDebugMoment() }
            #endif
            // As the streak's: a sheet from the shell while a cover or sheet is up would close it.
            // The first look waits half a second, so a streak sheet due from the same answer is up
            // (or waiting) first.
            .task(id: Wait(first: queue.first, free: sheet == nil)) {
                guard sheet == nil, let first = queue.first else { return }
                repeat {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled else { return }
                } while StreakWatcher.presenting || ProgressMoment.next(queue, streakDue: streakDue) == nil
                queue.removeFirst()
                sheet = shown(first)
            }
    }

    /// A goal moment with the week's count as it is now (more answers may have come while it waited).
    private func shown(_ moment: ProgressMoment) -> ProgressMoment {
        guard case .weeklyGoal(let was, let done, let goal) = moment else { return moment }
        return .weeklyGoal(was: was, done: max(done, Activity.practiceThisWeek(progress.state)), goal: goal)
    }

    #if DEBUG
    /// `-ShowMoment weekly-goal` or `-ShowMoment level`: that sheet once after launch, with the
    /// student's real numbers, recording nothing (for looking at the sheets without faking progress).
    private func showDebugMoment() {
        let args = ProcessInfo.processInfo.arguments
        guard active, let at = args.firstIndex(of: "-ShowMoment"), args.indices.contains(at + 1) else { return }
        guard !Self.debugShown else { return }
        Self.debugShown = true
        switch args[at + 1] {
        case "weekly-goal":
            let done = Activity.practiceThisWeek(progress.state)
            queue.append(.weeklyGoal(was: max(0, done - 1), done: done, goal: goals.goals.weeklyGoal))
        case "level":
            let level = Readiness.reportCard(roles.role, progress.state.drills, in: catalog).overall.level
            queue.append(.level(level))
        default: break
        }
    }

    @MainActor private static var debugShown = false
    #endif
}

/// The weekly goal's or the new level's sheet, in the streak milestone's shape.
private struct ProgressMomentSheet: View {
    let moment: ProgressMoment
    let dismiss: () -> Void

    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goalsStore
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(\.content) private var catalog
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the image has moved to where the student is now (the ring closed, the rung filled).
    @State private var arrived = false

    var body: some View {
        MomentSheet {
            switch moment {
            case .weeklyGoal(let was, let done, let goal): weekly(was: was, done: done, goal: goal)
            case .level(let level): newLevel(level)
            }
            if let raiseTo {
                Button {
                    raise(to: raiseTo)
                } label: {
                    Text("Raise goal to \(raiseTo)")
                        .textStyle(.title)
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .outlineButton(foreground: .inkStrong)
                .padding(.top, Space.loose)
            }
            Button(action: dismiss) { Text("Continue").frame(maxWidth: .infinity) }
                .buttonStyle(ChunkyButtonStyle(height: 52))
                .padding(.top, raiseTo == nil ? Space.loose : Space.tight)
        }
        .onAppear {
            if reduceMotion { arrived = true } else { withAnimation(Motion.grow) { arrived = true } }
        }
    }

    /// The next goal up, offered under a reached one; none at the top goal.
    private var raiseTo: Int? {
        guard case .weeklyGoal = moment else { return nil }
        return GoalsStore.WEEKLY_GOALS.first { $0 > goalsStore.goals.weeklyGoal }
    }

    private func weekly(was: Int, done: Int, goal: Int) -> some View {
        VStack(spacing: 0) {
            // The ring keeps its size at the largest text sizes; the words around it scroll instead.
            WeeklyRing(part: arrived ? 1 : min(1, Double(was) / Double(max(1, goal))), reached: true, size: 96, lineWidth: 10)
                .accessibilityHidden(true)
            Text("Weekly goal reached")
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.loose)
                .accessibilityAddTraits(.isHeader)
            Text("\(done) of \(goal) this week.")
                .textStyle(.body)
                .monospacedDigit()
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.tight)
        }
    }

    private func newLevel(_ level: Readiness.Level) -> some View {
        let report = Readiness.readiness(roles.role, progress.state, in: catalog)
        let index = Readiness.LEVELS.firstIndex(of: level) ?? 0
        return VStack(spacing: 0) {
            // From the rung below, full, to the new one filling to where the student stands.
            Ladder(index: arrived ? index : max(0, index - 1), progress: arrived ? report.technical.progress : index > 0 ? 1 : 0)
                .accessibilityHidden(true)
            VStack(spacing: Space.hair) {
                Text("New level")
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                Text(verbatim: level.rawValue)
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Space.loose)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(verbatim: ProgressMoment.levelSentence(report))
                .textStyle(.body)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.tight)
        }
    }

    /// One step up, saved as the goal sheet's + saves it; the bar's ring shows the new goal.
    private func raise(to goal: Int) {
        let was = goalsStore.goals
        var next = was
        next.weeklyGoal = goal
        (injectedPlanner ?? Plan.Builder.shared).saveGoals(was, next, roles.role, in: catalog)
        dismiss()
    }
}
