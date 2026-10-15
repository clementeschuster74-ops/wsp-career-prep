import Foundation
import Observation
import os

/// The student's progress (src/data/progress.ts's module store): one copy for the whole app, so
/// every window shows the same data, saved after every change to
/// `Application Support/question-progress.json` in the web's `question-progress` JSON (with `v: 1`
/// and `_sync`). Each change is applied to the latest state, checked by the web's reader (limits,
/// broken records dropped), and written atomically before the method returns. If the file can't be
/// read or written, changes stay in memory for this run and a warning is logged without any of the
/// student's text; nothing is shown to them (SD-37).
@MainActor @Observable final class ProgressStore {
    static let shared = ProgressStore(fileURL: ProgressStore.defaultURL)

    nonisolated static let defaultURL: URL = .applicationSupportDirectory.appending(path: "\(Progress.KEY).json")

    private(set) var state = Progress.State()
    @ObservationIgnored private var sync = Progress.Sync()
    @ObservationIgnored private var memoryOnly = false
    @ObservationIgnored private var warned = false
    /// nil keeps everything in memory (previews).
    private let url: URL?

    private static let logger = Logger(subsystem: "WSPPrep", category: "progress")

    init(fileURL: URL?) {
        url = fileURL
        load()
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
        update(next)
    }

    /// Tags a question Mastered or Weak (replacing the other), or clears the tag it already has.
    func toggleTag(_ id: String, _ tag: QuestionMeta.Tag) {
        var next = state
        let cleared = next.tags[id] == tag
        next.tags[id] = cleared ? nil : tag
        next.log = logged(cleared ? .untag : tag == .mastered ? .mastered : .weak, id)
        update(next)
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
        next.notes[id] = Utils.trim(kept).isEmpty ? nil : kept
        next.log = logged(.note, id)
        update(next)
    }

    func toggleFocus(_ id: String) {
        var next = state
        next.focus[id] = next.focus[id] == nil ? Progress.now() : nil
        update(next)
    }

    func recordSessionConcept(_ lessonId: String, _ concept: String, _ status: Syllabus.SessionStatus) {
        var next = state
        next.sessions[lessonId, default: [:]][concept] = Progress.SessionMark(status: status, at: Progress.now())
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
            wording: said,
            takeaway: result.takeaway?.isEmpty == false ? result.takeaway : nil
        )
        var next = state
        next.drills[id] = Progress.DrillRecord(
            verdict: result.verdict, at: at, asked: asked,
            attempts: Array(((was?.attempts ?? []) + [attempt]).suffix(Progress.KEEP_ATTEMPTS))
        )
        update(next)
    }

    /// From the latest saved test, so answers scored late (AI replies arrive after the next
    /// question) don't overwrite each other.
    func savePlacement(_ change: (Progress.Placement?) -> Progress.Placement) {
        var next = state
        next.placement = change(state.placement)
        update(next)
    }

    func savePlan(_ plan: Progress.StudyPlan) {
        var next = state
        next.plan = plan
        update(next)
    }

    // MARK: Reset and backups

    /// Clears everything (Reset on Progress, and tests). Results of work started before it are stale.
    func resetProgress() {
        update(Progress.State(), reset: true)
    }

    /// Everything here as a backup file's text.
    func backupText() -> String {
        Progress.backupText(state)
    }

    /// Replaces everything with a backup's contents; a file that isn't one throws and changes nothing.
    func restoreBackup(_ json: String, in catalog: Catalog) throws {
        update(try Progress.readBackup(json, in: catalog).progress, reset: true)
    }

    // MARK: Own questions

    /// Adds or edits one of the student's own questions; a new one takes the next number. Throws when
    /// it has no wording. Saved (and on disk) when it returns.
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
        next.mine[id] = nil
        next.notes[id] = nil
        next.starred[id] = nil
        next.tags[id] = nil
        next.drills[id] = nil
        next.focus[id] = nil
        next.sets = next.sets.mapValues { set in
            var set = set
            set.items.removeAll { $0 == id }
            return set
        }
        next.log = logged(.mineDelete, id).filter { $0.id != id || $0.type == .mineDelete }
        update(next, deletedMine: id)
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
        next.sets[id] = nil
        next.log = logged(.setDelete, id)
        update(next)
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
    /// without changing it isn't activity, so it keeps its time.
    func saveConversation(_ c: Progress.Conversation) {
        if let was = state.conversations[c.id], was.messages == c.messages, was.current == c.current,
           was.covered == c.covered { return }
        var saved = c
        saved.updatedAt = Progress.now()
        var next = state
        next.conversations[c.id] = saved
        update(next)
    }

    /// Saves a mock interview as it goes, stamped with now as `updatedAt`.
    func saveMock(_ m: Progress.MockInterview) {
        var saved = m
        saved.updatedAt = Progress.now()
        var next = state
        next.mocks[m.id] = saved
        update(next)
    }

    // MARK: Saving

    /// The log with one more action, the last 500 kept.
    private func logged(_ type: Progress.ActivityType, _ id: String, set: String? = nil) -> [Progress.Activity] {
        Array((state.log + [Progress.Activity(at: Progress.now(), type: type, id: id, set: set)]).suffix(Progress.KEEP_LOG))
    }

    /// Commits `next`: dates what it removed (or the reset), keeps only what the reader keeps, and
    /// writes the file.
    private func update(_ next: Progress.State, reset: Bool = false, deletedMine: String? = nil) {
        var sync = self.sync
        sync.revision += 1
        if reset {
            sync.reset = sync.revision
            sync.deleted = [:]
        } else {
            for (field, ids) in Progress.recordFields {
                let kept = Set(ids(next))
                for id in ids(state) where !kept.contains(id) { sync.deleted["\(field):\(id)"] = sync.revision }
            }
            if let deletedMine { sync.deleted["mine:\(deletedMine)"] = sync.revision }
        }
        let data = Progress.fileData(next, sync)
        // Unreadable output (never expected) keeps `next` rather than an empty state; the write then fails.
        let checked = data.flatMap(Progress.parse).map { Progress.read($0) } ?? next
        self.sync = sync
        state = checked
        save(checked == next ? data : Progress.fileData(checked, sync))
    }

    private func save(_ data: Data?) {
        guard let url, !memoryOnly else { return }
        do {
            guard let data else { throw CocoaError(.fileWriteUnknown) }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            // After a failed write, keep this run's changes in memory rather than overwrite the file later.
            memoryOnly = true
            unavailable()
        }
    }

    /// Reads the saved file. A missing or empty one is a fresh start. One that can't be read stays
    /// untouched (changes stay in memory); one that isn't JSON is moved aside, next to it, first.
    private func load() {
        guard let url, FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            memoryOnly = true
            unavailable()
            return
        }
        if data.isEmpty { return }
        guard let saved = Progress.parse(data) else {
            let aside = url.deletingPathExtension().appendingPathExtension("unreadable.json")
            do {
                if FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)) {
                    try FileManager.default.removeItem(at: aside)
                }
                try FileManager.default.moveItem(at: url, to: aside)
            } catch {
                memoryOnly = true
            }
            unavailable()
            return
        }
        (state, sync) = Progress.load(saved)
    }

    private func unavailable() {
        if !warned { Self.logger.warning("Progress storage unavailable; changes remain in memory.") }
        warned = true
    }
}
