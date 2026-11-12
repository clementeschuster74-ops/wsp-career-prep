import Foundation

/// What Explore's tiles say, from the stores' own values at the moment the tab shows: nothing is
/// counted here that the destination itself doesn't keep, and a store with nothing says so in
/// plain words.
@MainActor
enum ExploreRules {
    // MARK: Resume Builder

    static let noResume = "Upload your resume to check it and tailor it to a job."
    /// A library the app couldn't read is not "no resume": the first words of the library's own
    /// recovery message, which Resume Builder shows in full.
    static let resumeRecovery = "Saved data needs recovery."

    /// The resume the tile draws: the default when it is the student's own, else their latest
    /// edit. Examples are never the student's.
    static func shownResume(_ resumes: [JSONValue], defaultID: String?) -> JSONValue? {
        let own = resumes.filter { !ResumeLibrary.isExample($0) }
        return own.first { $0.nodeID == defaultID }
            ?? own.max { $0.text("updatedAt") < $1.text("updatedAt") }
    }

    /// The lines under the resume's title: when it was edited, as the library writes it, and how
    /// many of the student's resumes are tailored copies ("2 tailored for jobs"), when any are.
    static func resumeLines(_ shown: JSONValue, in resumes: [JSONValue]) -> [String] {
        let tailored = resumes.filter { ResumeLibrary.isTailored($0) && !ResumeLibrary.isExample($0) }.count
        let edited = ResumeLibraryView.edited(shown.text("updatedAt"))
        guard tailored > 0 else { return [edited] }
        return [edited, "\(tailored) tailored for \(tailored == 1 ? "a job" : "jobs")"]
    }

    // MARK: Applications and Networking

    /// A tile's big number and the words under it; no number when there is nothing to count.
    struct Count: Equatable {
        let number: Int?
        let words: String
    }

    static func applications(_ n: Int) -> Count {
        n > 0 ? Count(number: n, words: "tracked") : Count(number: nil, words: "No applications yet")
    }

    /// The contacts Networking lists (archived ones are kept aside there, so not counted).
    static func contacts(_ n: Int) -> Count {
        n > 0 ? Count(number: n, words: n == 1 ? "contact" : "contacts") : Count(number: nil, words: "No contacts yet")
    }

    /// Records Networking can't open are not "no contacts" (it shows why, and refuses changes).
    static let crmUnreadable = "Saved records can’t be opened."

    /// The soonest date ahead in the tracker, as Home's Upcoming writes it: "Goldman Sachs ·
    /// Closes in 9 days". Banks at an interview stage show their stage there, not a date, so they
    /// don't count here.
    static func nextDate(_ applications: [JobApplication], now: Double = Progress.now()) -> String? {
        let dated = UpcomingRules.banks(applications, now: now).filter { $0.interviewing == nil && $0.next != nil }
        guard let soonest = dated.min(by: { $0.next!.date < $1.next!.date }),
              let line = UpcomingRules.line(soonest, now: now)
        else { return nil }
        return "\(soonest.firm) · \(line)"
    }

    // MARK: Your path

    /// "12 of 40 steps done" over every stage's checklist, and how far along for the bar.
    static func pathSteps(_ items: [ReadyPath.Item]) -> (line: String, fill: Double) {
        let done = items.filter(\.done).count
        return ("\(done) of \(items.count) steps done", items.isEmpty ? 0 : Double(done) / Double(items.count))
    }

    /// The step Path marks Start, as Path picks it (the AI's cached pick among the stage's steps,
    /// else the first): "Next: Your Story". None once every step is done.
    static func nextStep(_ steps: [NextStep.Step], pick: String?) -> String? {
        (steps.first { $0.id == pick } ?? steps.first).map { "Next: \($0.title)" }
    }

    // MARK: Books

    /// The Books page's own words: this release carries no books (CoachAPI's `BookGrounding`).
    static let noBooks = "No books loaded"
}
