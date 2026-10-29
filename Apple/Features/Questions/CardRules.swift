import Foundation

// The question card's rules as plain values (src/components/questions/QuestionDetail.tsx), so the
// view only draws them and the tests pin them to the web's words: which parts of the answer are
// open, the last-result chip, the past attempts, the note's autosave, and the card's fixed frame.

// MARK: - Which parts of the answer are open

/// The three parts of a revealed answer that open on their own (QuestionDetail.tsx `OpenParts`).
/// Which are open is kept on this device and carries from question to question; a part not chosen
/// yet falls back to its default: Full answer starts open when the question has no key points, so a
/// reveal never shows nothing.
struct AnswerOpen: Equatable, Sendable {
    enum Part: String, CaseIterable, Sendable { case full, framework, past }

    /// The web's `answerOpen` key; the value is a JSON object `{full, framework, past}` of booleans.
    nonisolated static let KEY = "answerOpen"

    private(set) var chosen: [Part: Bool] = [:]

    init(chosen: [Part: Bool] = [:]) { self.chosen = chosen }

    func isOpen(_ part: Part, hasKeyPoints: Bool) -> Bool {
        chosen[part] ?? (part == .full && !hasKeyPoints)
    }

    mutating func toggle(_ part: Part, hasKeyPoints: Bool) {
        chosen[part] = !isOpen(part, hasKeyPoints: hasKeyPoints)
    }

    /// What was saved; anything unreadable is ignored, as the web's `savedOpen`.
    nonisolated static func load(_ defaults: UserDefaults = StoreFiles.defaults) -> AnswerOpen {
        guard let text = defaults.string(forKey: KEY),
              let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
        else { return AnswerOpen() }
        var chosen: [Part: Bool] = [:]
        for part in Part.allCases {
            if let open = object[part.rawValue] as? Bool { chosen[part] = open }
        }
        return AnswerOpen(chosen: chosen)
    }

    nonisolated func save(_ defaults: UserDefaults = StoreFiles.defaults) {
        let object = Dictionary(uniqueKeysWithValues: chosen.map { ($0.key.rawValue, $0.value) })
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        defaults.set(String(decoding: data, as: UTF8.self), forKey: Self.KEY)
    }
}

// MARK: - The last result

/// The card's last-result chip (QuestionDetail.tsx `LastDrill`): how the latest drill went, as its
/// band ("Almost There last time"), and the one thing to say about it. Only a drilled question has one.
struct LastResult: Equatable, Sendable {
    let band: QuestionMeta.ScoreBand
    let label: String
    let tip: String
    /// The latest drill took a hint (and wasn't Shaky): a bulb beside the band.
    var hinted = false

    static func of(_ record: Progress.DrillRecord?, timeZone: TimeZone = .current) -> LastResult? {
        let band = Progress.scoreBandOf(record)
        guard band != .none, let label = QuestionMeta.SCORE_BANDS.first(where: { $0.id == band })?.label else { return nil }
        let last = record?.attempts?.last
        let takeaway = last?.takeaway?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let hinted = last?.hinted == true && band != .shaky
        let tip = switch band {
        case .shaky: takeaway ?? "Drill it again to firm it up."
        case .almost: takeaway ?? (hinted ? "Drill it without a hint to nail it." : "One more clean run nails it.")
        default: "You nailed this on \(day(last?.at ?? record?.at ?? 0, timeZone)). Drill it again anytime to keep it fresh."
        }
        return LastResult(band: band, label: label, tip: tip, hinted: hinted)
    }

    /// "Oct 18": the web's `toLocaleDateString('en-US', { month: 'short', day: 'numeric' })`.
    static func day(_ ms: Double, _ timeZone: TimeZone = .current) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US")
        format.timeZone = timeZone
        format.dateFormat = "MMM d"
        return format.string(from: Date(timeIntervalSince1970: ms / 1000))
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Past attempts

/// One row of "Your past attempts": when, how it went, and what it missed.
struct PastAttempt: Equatable, Identifiable, Sendable {
    let at: Double
    let date: String
    let band: QuestionMeta.ScoreBand
    let label: String
    let helped: Bool
    /// They took a hint ("· with a hint", when not helped).
    var hinted = false
    let takeaway: String?
    let askedAs: String?
    var id: Double { at }

    /// The saved attempts that have scored points, newest first, the last six. The band counts the
    /// delivery verdict (`Drill.outOf10(points, helped, delivery)`) so each row agrees with the
    /// last-result chip; the web's list leaves delivery out, so there a delivery-capped 9 can read
    /// Nailed It beside an Almost There chip.
    static func list(_ record: Progress.DrillRecord?, question: String, timeZone: TimeZone = .current) -> [PastAttempt] {
        let scored = (record?.attempts ?? []).filter { !$0.points.isEmpty }
        return scored.suffix(6).reversed().map { a in
            let ten = Double(Drill.outOf10(a.points, a.helped ?? false, a.delivery, a.hinted ?? false))
            let takeaway = a.takeaway?.isEmpty == false ? a.takeaway : nil
            let wording = a.wording.flatMap { $0.isEmpty || $0 == question ? nil : $0 }
            return PastAttempt(
                at: a.at, date: LastResult.day(a.at, timeZone), band: QuestionMeta.bandOf(ten),
                label: QuestionMeta.bandLabel(ten), helped: a.helped == true, hinted: a.hinted == true,
                takeaway: takeaway, askedAs: wording)
        }
    }
}

// MARK: - The note

/// The Note chip's preview: the note's first line, cut at 90 characters (the web's tooltip).
enum NotePreview {
    static func text(_ note: String) -> String {
        let first = note.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return first.count > 90 ? "\(first.prefix(90))…" : first
    }
}

/// The note panel's draft, saved as it is typed: after a short pause (`PAUSE`), and when the panel
/// closes (`flush`), so there is no Save button; `saved` says so. Typing past the limit keeps the
/// first 2,000 characters; Delete note clears it.
@MainActor @Observable final class NoteDraft {
    /// `NOTE_PAUSE`.
    static let PAUSE: Duration = .milliseconds(400)
    static let LIMIT = Progress.LIMITS.note
    /// The counter shows from 200 characters short of the limit.
    static let COUNTER_FROM = LIMIT - 200

    private(set) var text: String
    private(set) var saved = false

    @ObservationIgnored private var unsaved: String?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private let save: (String) -> Void
    @ObservationIgnored private let pause: Duration

    init(note: String, pause: Duration = NoteDraft.PAUSE, save: @escaping (String) -> Void) {
        text = note
        self.pause = pause
        self.save = save
    }

    func edit(_ new: String) {
        let kept = Progress.slice(new, Self.LIMIT)
        text = kept
        saved = false
        unsaved = kept
        pending?.cancel()
        pending = Task { [weak self, pause] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled, let self else { return }
            self.flush()
            self.saved = true
        }
    }

    /// Saves whatever was typed since the last pause (the panel is closing).
    func flush() {
        pending?.cancel()
        pending = nil
        guard let text = unsaved else { return }
        unsaved = nil
        save(text)
    }

    func delete() {
        text = ""
        unsaved = ""
        flush()
        saved = true
    }

    /// "1850 / 2000" once the note is within 200 of the limit.
    var counter: String? {
        let n = text.utf16.count
        return n >= Self.COUNTER_FROM ? "\(n) / \(Self.LIMIT)" : nil
    }
}

// MARK: - The fixed frame

/// The card keeps one frame in every state (QuestionDetail.tsx `.question-card`, index.css): on the
/// web `clamp(520px, 100dvh − 190px, 700px)`, on phones `max(420px, 100dvh − 232px)`. Natively the
/// room under the bars is what is available, so the same rule reads it directly.
enum CardFrame {
    static func height(available: CGFloat, regular: Bool) -> CGFloat {
        regular ? min(700, max(520, available)) : max(420, available)
    }
}

/// A revealed answer's parts summed up under their headers.
enum AnswerSummary {
    /// "320 words": the words a part holds, Markdown marks left out.
    static func words(_ text: String) -> String {
        let n = text.split(whereSeparator: \.isWhitespace).filter { $0.contains(where: \.isLetter) || $0.contains(where: \.isNumber) }.count
        return n == 1 ? "1 word" : "\(n) words"
    }
}
