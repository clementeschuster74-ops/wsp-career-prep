import Foundation
import Observation
import os
import Synchronization

/// The student's progress (src/data/progress.ts's module store): one copy for the whole app, so
/// every window shows the same data, saved after every change to `question-progress.json` in the
/// app's folder of Application Support, in the web's `question-progress` JSON (with `v: 2` and
/// `_sync`). Each change is checked by the web's reader where it touches (limits, broken records
/// dropped) and applied at once; the file is written on a background queue that keeps only the
/// latest save, and `flush()` (called by the shell when the scene goes inactive) finishes it. If the
/// file can't be read or written, changes stay in memory for this run and a warning is logged
/// without any of the student's text; nothing is shown to them (SD-37).
@MainActor @Observable final class ProgressStore {
    static let shared = ProgressStore(fileURL: ProgressStore.defaultURL)

    nonisolated static let defaultURL: URL = StoreFiles.folder.appending(path: "\(Progress.KEY).json")

    private(set) var state = Progress.State()
    @ObservationIgnored private var sync = Progress.Sync()
    /// nil keeps everything in memory: previews, or a file this run can't safely write.
    private let writer: StoreWriter<Progress.Stored>?

    private nonisolated static let logger = Logger(subsystem: "WSPPrep", category: "progress")
    private nonisolated static let warning = "Progress storage unavailable; changes remain in memory."

    init(fileURL: URL?) {
        guard let fileURL else {
            writer = nil
            return
        }
        let loaded = Self.load(fileURL)
        state = loaded.state
        sync = loaded.sync
        writer = loaded.writable
            ? StoreWriter<Progress.Stored>(url: fileURL, logger: Self.logger, warning: Self.warning) { stored in
                Progress.fileData(stored.progress, stored.sync)
            }
            : nil
        // Once a file's left-out records are copied aside, the cleaned state is written at once, so
        // the next launch reads it whole instead of copying it aside again.
        if loaded.copied { writer?.save(Progress.Stored(progress: state, sync: sync)) }
    }

    /// Writes any save still on its way. The shell calls it when the scene goes inactive or to the
    /// background, so nothing is lost when the app is suspended or quit.
    func flush() {
        writer?.flush()
    }

    /// Drops own questions' topics that aren't the catalog's (the web checks them on every read).
    /// The shell calls it once the catalog has loaded; the saved file follows on the next change.
    func validateTopics(in catalog: Catalog) {
        let topics = Set(catalog.chapters.map(\.name))
        let stale = state.mine.filter { m in m.value.topic.map { !topics.contains($0) } ?? false }.keys
        guard !stale.isEmpty else { return }
        var next = state
        for id in stale { next.mine[id]?.topic = nil }
        state = next
    }

    /// Moves saved work on questions merged into another to the question kept (the web does it on
    /// every read). The shell calls it once the catalog has loaded, before anything shows progress;
    /// a state with nothing to move is left as it is, so it is safe to call on every launch.
    func moveMerged(in catalog: Catalog) {
        let next = Progress.moveMerged(state, catalog.merged)
        if next != state { update(next) }
    }

    // MARK: Reading

    func drillHistory(_ id: String) -> Progress.DrillRecord? { state.drills[id] }
    func noteOf(_ id: String) -> String? { state.notes[id] }
    func ownQuestion(_ id: String) -> Question? { state.mine[id].map(Progress.asQuestion) }
    func conversationById(_ id: String) -> Progress.Conversation? { state.conversations[id] }
    func mockById(_ id: String) -> Progress.MockInterview? { state.mocks[id] }
    func conversationToResume(_ lessonId: String) -> Progress.Conversation? {
        Progress.conversationToResume(state, lessonId)
    }

    /// Capture before asynchronous work (an AI reply), then check before saving its result: a reset,
    /// or deleting the thing `id` names (own question, conversation, mock or set), since the capture
    /// makes the result stale. Work started after a reset or deletion stays valid.
    func progressWriteGuard(_ id: String? = nil) -> @MainActor () -> Bool {
        let base = sync.revision
        return { [weak self] in
            guard let self else { return false }
            guard sync.reset <= base else { return false }
            guard let id else { return true }
            return Progress.entityFields.allSatisfy { (sync.deleted["\($0):\(id)"] ?? 0) <= base }
        }
    }

    // MARK: Marks, notes and the log

    func toggleStar(_ id: String) {
        var next = state
        let was = next.starred.removeValue(forKey: id) != nil
        if !was { next.starred[id] = true }
        next.log = logged(was ? .unstar : .star, id)
        update(next, removed: was ? ["starred:\(id)"] : [])
    }

    /// Tags a question Mastered or Weak (replacing the other), or clears the tag it already has.
    func toggleTag(_ id: String, _ tag: QuestionMeta.Tag) {
        var next = state
        let cleared = next.tags[id] == tag
        next.tags[id] = cleared ? nil : tag
        next.log = logged(cleared ? .untag : tag == .mastered ? .mastered : .weak, id)
        update(next, removed: cleared ? ["tags:\(id)"] : [])
    }

    /// An answer revealed; showing the same one again within a minute isn't another read.
    func recordReveal(_ id: String) {
        if let last = state.log.last, last.type == .reveal, last.id == id, Progress.now() - last.at < 60_000 { return }
        var next = state
        next.log = logged(.reveal, id)
        update(next)
    }

    /// A private note on a question, cut to 2,000 characters; an empty one is removed.
    func setNote(_ id: String, _ note: String) {
        var next = state
        let kept = Progress.slice(note, Progress.LIMITS.note)
        let had = next.notes[id] != nil
        next.notes[id] = Utils.trim(kept).isEmpty ? nil : kept
        next.log = logged(.note, id)
        update(next, removed: had && next.notes[id] == nil ? ["notes:\(id)"] : [])
    }

    func toggleFocus(_ id: String) {
        var next = state
        let had = next.focus[id] != nil
        next.focus[id] = had ? nil : Progress.now()
        update(next, removed: had ? ["focus:\(id)"] : [])
    }

    func recordSessionConcept(_ lessonId: String, _ concept: String, _ status: Syllabus.SessionStatus) {
        var next = state
        next.sessions[lessonId, default: [:]][concept] = Progress.SessionMark(status: status, at: Progress.now())
        next.days[Activity.dayKey(Progress.now())] = true
        update(next)
    }

    // MARK: Drills, the test and the plan

    /// Saves a drill: its attempt (the last 6 are kept) and the wording asked, moved to the end of
    /// the wordings drilled so the next drill picks another.
    func recordDrill(_ id: String, _ result: Progress.DrillResult, wording: String? = nil) {
        let was = state.drills[id]
        let said = wording?.isEmpty == false ? wording : nil
        var asked = was?.asked ?? []
        if let said { asked = asked.filter { $0 != said } + [said] }
        let at = Progress.now()
        let attempt = Progress.Attempt(
            at: at,
            verdict: result.verdict,
            points: result.points ?? [],
            helped: result.helped == true ? true : nil,
            hinted: result.hinted == true ? true : nil,
            wording: said,
            takeaway: result.takeaway?.isEmpty == false ? result.takeaway : nil,
            delivery: result.delivery
        )
        var next = state
        next.drills[id] = Progress.DrillRecord(
            verdict: result.verdict, at: at, asked: asked,
            attempts: Array(((was?.attempts ?? []) + [attempt]).suffix(Progress.KEEP_ATTEMPTS))
        )
        next.days[Activity.dayKey(at)] = true
        update(next)
    }

    /// From the latest saved test, so answers scored late (AI replies arrive after the next
    /// question) don't overwrite each other. A test the reader wouldn't keep is dropped, as there.
    func savePlacement(_ change: (Progress.Placement?) -> Progress.Placement) {
        var next = state
        next.placement = Progress.checked(change(state.placement))
        update(next)
    }

    /// A plan the reader wouldn't keep (no weeks, a date that isn't one) is dropped, as there.
    func savePlan(_ plan: Progress.StudyPlan) {
        var next = state
        next.plan = Progress.checked(plan)
        update(next)
    }

    /// Adds newly earned badges, each stamped `at`; an earned one keeps its first time and a
    /// badge is never revoked. Ids that aren't slugs are dropped, as the reader would.
    func awardBadges(_ ids: [String], at: Double = Progress.now()) {
        let fresh = Set(ids.filter { Progress.isBadgeID($0) && state.badges[$0] == nil })
        guard !fresh.isEmpty else { return }
        var next = state
        for id in fresh { next.badges[id] = Progress.Badge(at: at) }
        update(next)
    }

    /// A daily game finished, keyed "<game>:<YYYY-MM-DD>". The day's first result stays; a key the
    /// reader would drop (or a negative mistake count) saves nothing.
    func recordGame(game: String, day: String, solved: Bool, mistakes: Int, at: Double = Progress.now()) {
        let key = "\(game):\(day)"
        guard Progress.isGameKey(key), mistakes >= 0, at.isFinite, state.games[key] == nil else { return }
        var next = state
        next.games[key] = Progress.GameResult(at: at, solved: solved, mistakes: mistakes)
        next.days[Activity.dayKey(Progress.now())] = true  // Today, as the web's recordGame.
        update(next)
    }

    // MARK: Reset and backups

    /// Clears everything (Reset on Progress, and tests). Results of work started before it are stale.
    func resetProgress() {
        update(Progress.State(), reset: true)
        DraftStore.shared.clearAll()
    }

    /// Everything here as a backup file's text.
    func backupText() -> String {
        Progress.backupText(state)
    }

    /// Replaces everything with a backup's contents; a file that isn't one throws and changes nothing.
    func restoreBackup(_ json: String, in catalog: Catalog) throws {
        update(try Progress.readBackup(json, in: catalog).progress, reset: true)
        DraftStore.shared.clearAll()
    }

    // MARK: Own questions

    /// Adds or edits one of the student's own questions; a new one takes the next number. Throws when
    /// it has no wording.
    @discardableResult
    func saveMine(_ draft: Progress.MineDraft, in catalog: Catalog) throws -> Progress.MyQuestion {
        let at = Progress.now()
        let checkId = draft.id ?? "my-1"
        let candidate = Progress.MyQuestion(
            id: checkId, number: "", q: draft.q, a: draft.a, keyPoints: draft.keyPoints,
            difficulty: draft.difficulty, topic: draft.topic, at: at
        )
        let topics = Set(catalog.chapters.map(\.name))
        guard var saved = Progress.readMine(.object([checkId: Progress.raw(candidate)]), topics: topics)[checkId] else {
            throw Progress.Invalid(message: "A question needs its wording and a difficulty.")
        }
        let highest = state.mine.keys.compactMap { Int($0.dropFirst(3)) }.filter { $0 < Int.max }.max() ?? 0
        let id = draft.id ?? "my-\(highest + 1)"
        saved.id = id
        saved.number = "MY-\(id.dropFirst(3))"
        saved.at = state.mine[id]?.at ?? at
        var next = state
        next.mine[id] = saved
        update(next)
        return saved
    }

    /// Deletes one of the student's own questions, and everything kept about it: its note, star, tag,
    /// drills, Focus Areas entry, place in every set and logged actions. Logs the deletion.
    func deleteMine(_ id: String) {
        var next = state
        // Dated as the web dates them: the question itself always, the rest when there was one.
        var removed = ["mine:\(id)"]
        if next.notes.removeValue(forKey: id) != nil { removed.append("notes:\(id)") }
        if next.starred.removeValue(forKey: id) != nil { removed.append("starred:\(id)") }
        if next.tags.removeValue(forKey: id) != nil { removed.append("tags:\(id)") }
        if next.drills.removeValue(forKey: id) != nil { removed.append("drills:\(id)") }
        next.mine[id] = nil
        next.focus[id] = nil
        for (setId, set) in next.sets where set.items.contains(id) {
            next.sets[setId]?.items.removeAll { $0 == id }
        }
        next.log = logged(.mineDelete, id).filter { $0.id != id || $0.type == .mineDelete }
        update(next, removed: removed)
    }

    // MARK: Study sets

    /// Makes a set (optionally with its questions, as the AI's are) or renames one, keeping its
    /// questions and creation time. Throws when the name is blank.
    @discardableResult
    func saveSet(
        id: String? = nil, name: String, items: [String]? = nil, by: Progress.StudySet.By? = nil
    ) throws -> Progress.StudySet {
        let setId = id ?? Progress.newConversation().id
        let was = state.sets[setId]
        let candidate = Progress.StudySet(
            id: setId, name: name, items: items ?? was?.items ?? [], at: was?.at ?? Progress.now(), by: by ?? was?.by
        )
        guard let saved = Progress.readSets(.object([setId: Progress.raw(candidate)]))[setId] else {
            throw Progress.Invalid(message: "A set needs a name.")
        }
        var next = state
        next.sets[setId] = saved
        update(next)
        return saved
    }

    func deleteSet(_ id: String) {
        var next = state
        let had = next.sets.removeValue(forKey: id) != nil
        next.log = logged(.setDelete, id)
        update(next, removed: had ? ["sets:\(id)"] : [])
    }

    /// Adds a question to the end of a set, or takes it out.
    func toggleInSet(_ setId: String, _ questionId: String) {
        guard var set = state.sets[setId] else { return }
        let had = set.items.contains(questionId)
        if had { set.items.removeAll { $0 == questionId } } else { set.items.append(questionId) }
        var next = state
        next.sets[setId] = set
        next.log = logged(had ? .setRemove : .setAdd, questionId, set: setId)
        update(next)
    }

    // MARK: Study conversations and mock interviews

    /// Saves a study conversation (new or continued), stamped with now as `updatedAt`. Reopening one
    /// without changing it isn't activity, so it keeps its time. One the reader wouldn't keep is
    /// dropped, as there.
    func saveConversation(_ c: Progress.Conversation) {
        if let was = state.conversations[c.id], was.messages == c.messages, was.current == c.current,
           was.covered == c.covered { return }
        var saved = c
        saved.updatedAt = Progress.now()
        var next = state
        next.conversations[c.id] = Progress.checked(saved)
        update(next)
    }

    /// Saves a mock interview as it goes, stamped with now as `updatedAt`. One the reader wouldn't
    /// keep (a score out of range) is dropped, as there.
    func saveMock(_ m: Progress.MockInterview) {
        var saved = m
        saved.updatedAt = Progress.now()
        var next = state
        next.mocks[m.id] = Progress.checked(saved)
        if m.done { next.days[Activity.dayKey(saved.updatedAt)] = true }
        update(next)
    }

    // MARK: Saving

    /// The log with one more action (unless the reader would drop it), the last 500 kept.
    private func logged(_ type: Progress.ActivityType, _ id: String, set: String? = nil) -> [Progress.Activity] {
        guard let entry = Progress.activity(at: Progress.now(), type, id, set: set) else { return state.log }
        return Array((state.log + [entry]).suffix(Progress.KEEP_LOG))
    }

    /// Commits `next`, already checked where it changed: dates what it removed (`field:id` paths) or
    /// the reset, and hands the snapshot to the background writer.
    private func update(_ next: Progress.State, removed: [String] = [], reset: Bool = false) {
        sync.revision += 1
        if reset {
            sync.reset = sync.revision
            sync.deleted = [:]
        }
        for path in removed { sync.deleted[path] = sync.revision }
        state = next
        writer?.save(Progress.Stored(progress: next, sync: sync))
    }

    private struct Loaded {
        var state = Progress.State()
        var sync = Progress.Sync()
        var writable = true
        /// Copied aside for records the reader left out; the store then writes what it kept.
        var copied = false
    }

    /// Reads the saved file. A missing or empty one is a fresh start. One that can't be read stays
    /// untouched and this run stays in memory. One that isn't JSON is moved aside first, and one
    /// with records the reader leaves out is copied aside, each under its own name, so the next
    /// save never loses the only copy.
    private static func load(_ url: URL) -> Loaded {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return Loaded() }
        guard let data = try? Data(contentsOf: url) else {
            Self.logger.warning("\(Self.warning, privacy: .public)")
            return Loaded(writable: false)
        }
        if data.isEmpty { return Loaded() }
        guard let saved = Progress.parse(data) else {
            let moved = StoreFiles.setAside(url, keepingOriginal: false)
            Self.logger.warning("\(Self.warning, privacy: .public)")
            return Loaded(writable: moved)
        }
        let (state, sync) = Progress.load(saved)
        if Progress.keepsEverything(saved, state) { return Loaded(state: state, sync: sync) }
        let copied = StoreFiles.setAside(url, keepingOriginal: true)
        if !copied { Self.logger.warning("\(Self.warning, privacy: .public)") }
        return Loaded(state: state, sync: sync, writable: copied, copied: copied)
    }
}

/// Where the stores keep their data (the settings and the folder for files), and what happens to a
/// file that can't be kept as it is.
enum StoreFiles {
    /// The app's own folder in Application Support (on an unsandboxed Mac, that folder is shared);
    /// a new temporary folder on each fresh-store launch.
    static let folder: URL = launchSuite == nil
        ? URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "WSPPrep", directoryHint: .isDirectory)
        : FileManager.default.temporaryDirectory
            .appending(path: "UITestFreshStore-\(UUID().uuidString)", directoryHint: .isDirectory)

    /// The settings every store and `@AppStorage` read: `.standard`, or on a fresh-store launch a
    /// suite of its own, emptied as the launch starts.
    static var defaults: UserDefaults {
        // The suite's name is fixed and valid, so it always makes a store.
        launchSuite.map { UserDefaults(suiteName: $0)! } ?? .standard
    }

    /// A DEBUG build launched with `-UITestFreshStore` (the break-it UI tests) starts as a fresh
    /// install every time and never reads or changes the student's real progress or settings.
    static let freshStoreArgument = "-UITestFreshStore"

    /// The fresh-store launch's settings suite, nil for a normal launch. A name, not a
    /// `UserDefaults`, so it can be a shared constant.
    private static let launchSuite: String? = freshSuite(ProcessInfo.processInfo.arguments)

    /// The suite for a launch with these arguments, emptied once here; nil unless it's a DEBUG
    /// build with `-UITestFreshStore`.
    static func freshSuite(_ arguments: [String]) -> String? {
        #if DEBUG
        guard arguments.contains(freshStoreArgument) else { return nil }
        let suite = "WSPPrep.UITestFreshStore"
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        return suite
        #else
        return nil
        #endif
    }

    /// Moves (or copies) `url` aside next to it as `<name>.unreadable-<ms>.json`, a name no earlier
    /// one has, never replacing or deleting anything. False when that fails.
    static func setAside(_ url: URL, keepingOriginal: Bool) -> Bool {
        let name = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        var ms = Int(Progress.now())
        var aside = folder.appending(path: "\(name).unreadable-\(ms).json")
        while FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)) {
            ms += 1
            aside = folder.appending(path: "\(name).unreadable-\(ms).json")
        }
        do {
            if keepingOriginal {
                try FileManager.default.copyItem(at: url, to: aside)
            } else {
                try FileManager.default.moveItem(at: url, to: aside)
            }
            return true
        } catch {
            return false
        }
    }
}

/// Every store writer made so far, so the shell's scene flush reaches each store that exists
/// without creating (and loading) the ones that don't.
enum StoreWriters {
    fileprivate static let all = Mutex<[@Sendable () -> Void]>([])

    /// Waits until every store's saves so far are on disk (or have failed).
    static func flush() {
        for flush in all.withLock({ $0 }) { flush() }
    }
}

/// Writes a store's latest snapshot to its file on a serial background queue. Saves that arrive
/// while one is waiting or being written collapse to the newest, and the main actor never encodes
/// or writes. After a failed write it stops for this run, so a file that comes back later isn't
/// overwritten with this run's changes, and logs one warning.
final class StoreWriter<Snapshot: Sendable>: Sendable {
    private struct Pending {
        var next: Snapshot?
        var scheduled = false
        var stopped = false
    }

    private let url: URL
    private let logger: Logger
    private let warning: String
    private let encode: @Sendable (Snapshot) -> Data?
    private let queue = DispatchQueue(label: "WSPPrep.StoreWriter", qos: .utility)
    private let pending = Mutex(Pending())

    init(url: URL, logger: Logger, warning: String, encode: @escaping @Sendable (Snapshot) -> Data?) {
        self.url = url
        self.logger = logger
        self.warning = warning
        self.encode = encode
        StoreWriters.all.withLock { $0.append { [weak self] in self?.flush() } }
    }

    func save(_ snapshot: Snapshot) {
        let start = pending.withLock { p -> Bool in
            guard !p.stopped else { return false }
            p.next = snapshot
            guard !p.scheduled else { return false }
            p.scheduled = true
            return true
        }
        if start { queue.async { self.drain() } }
    }

    /// Waits until everything saved so far is on disk (or has failed).
    func flush() {
        queue.sync { drain() }
    }

    private func drain() {
        let next = pending.withLock { p -> Snapshot? in
            let taken = p.next
            p.next = nil
            p.scheduled = false
            return taken
        }
        guard let next else { return }
        do {
            guard let data = encode(next) else { throw CocoaError(.fileWriteUnknown) }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            pending.withLock { p in
                p.stopped = true
                p.next = nil
            }
            let message = self.warning
            logger.warning("\(message, privacy: .public)")
        }
    }
}

extension StoreWriter {
    /// True once a write has failed and the writer stopped for this run, so a caller can say
    /// "Couldn't save" instead of "Saved". A save still on its way can fail later: `flush()` first
    /// to know about everything saved so far.
    var stopped: Bool { pending.withLock { $0.stopped } }
}
