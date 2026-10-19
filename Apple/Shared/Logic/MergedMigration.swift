import Foundation

extension Progress {
    /// src/data/progress.ts:443-532 `moveMerged`. Questions merged into another (src/data/merged.json):
    /// their saved work moves to the question kept. It runs on every load and on a backup restore, so
    /// a store, a backup or a copy still on the old ids all catch up, and once moved nothing is left
    /// to move (the state comes back unchanged). Nothing is dropped: records are merged.
    ///
    /// Drills: both records' attempts, the moved ones tagged `from` the old id, oldest first, one per
    /// time, the newest 6; the newer record sets `verdict` and `at`; the older wordings come first in
    /// `asked`, minus the newer ones. Stars: either. Tags: the kept question's own wins. Focus: the
    /// later time. Notes: joined with a blank line, cut to the limit with an ellipsis. Sets, the
    /// placement test and the log: ids mapped. The plan: numbers mapped, a question once in the whole
    /// plan, in the first week that had it. The web walks a store's drills in the order they were
    /// saved; a dictionary has none, so they go in merged.json's order (only a tie in time or the
    /// order of two old wordings can differ).
    static func moveMerged(_ p: State, _ merged: MergedQuestions) -> State {
        func moves(_ ids: some Sequence<String>) -> Bool { ids.contains { merged.kept(id: $0) != nil } }
        guard moves(p.drills.keys) || moves(p.starred.keys) || moves(p.tags.keys) || moves(p.focus.keys)
            || moves(p.notes.keys) || p.log.contains(where: { merged.kept(id: $0.id) != nil })
            || p.sets.values.contains(where: { moves($0.items) })
            || p.placement.map({ moves($0.items) }) == true
            || p.plan?.weeks.contains(where: { $0.questions.contains { merged.kept(number: $0) != nil } }) == true
        else { return p }

        func unique(_ ids: [String], _ kept: (String) -> String?) -> [String] {
            var seen = Set<String>()
            return ids.map { kept($0) ?? $0 }.filter { seen.insert($0).inserted }
        }

        var next = p
        for (id, to) in merged.ids {
            guard let d = p.drills[id] else { continue }
            next.drills[id] = nil
            let kept = next.drills[to]
            let sorted = ((kept?.attempts ?? []) + (d.attempts ?? []).map { a in
                var a = a
                a.from = a.from ?? id
                return a
            }).stableSorted { $0.at < $1.at }
            let attempts = sorted.enumerated().filter { i, a in i == 0 || sorted[i - 1].at != a.at }.map(\.element)
                .suffix(KEEP_ATTEMPTS)
            let keptIsLatest = kept.map { $0.at >= d.at } ?? false
            let latest = keptIsLatest ? kept! : d
            // The newer record's wordings go last: the next drill avoids the last one asked.
            let older = keptIsLatest ? d : kept
            let newer = latest.asked ?? []
            let asked = (older?.asked ?? []).filter { !newer.contains($0) } + newer
            next.drills[to] = DrillRecord(verdict: latest.verdict, at: latest.at, asked: asked, attempts: Array(attempts))
        }
        for (id, to) in merged.ids {
            if p.starred[id] == true { next.starred[to] = true }
            if next.tags[to] == nil, let tag = p.tags[id] { next.tags[to] = tag }
            if let at = p.focus[id], at != 0 { next.focus[to] = max(next.focus[to] ?? 0, at) }
            if let note = p.notes[id], !note.isEmpty {
                let joined = next.notes[to].flatMap { $0.isEmpty ? nil : "\($0)\n\n\(note)" } ?? note
                next.notes[to] = joined.utf16.count > LIMITS.note ? "\(slice(joined, LIMITS.note - 1))…" : joined
            }
            next.starred[id] = nil
            next.tags[id] = nil
            next.focus[id] = nil
            next.notes[id] = nil
        }
        next.sets = p.sets.mapValues { set in
            var set = set
            set.items = unique(set.items, merged.kept(id:))
            return set
        }
        next.log = p.log.map { e in
            var e = e
            e.id = merged.kept(id: e.id) ?? e.id
            return e
        }
        next.placement?.items = unique(p.placement?.items ?? [], merged.kept(id:))
        if var plan = p.plan {
            // A question once, in the first week that had it or a question merged into it.
            var planned = Set<String>()
            plan.weeks = plan.weeks.map { w in
                var w = w
                w.questions = unique(w.questions, merged.kept(number:)).filter { planned.insert($0).inserted }
                return w
            }
            next.plan = plan
        }
        return next
    }
}
