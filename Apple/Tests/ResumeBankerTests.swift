import Foundation
import Testing
@testable import WSPPrep

/// The Resume score from `/api/analyze`'s `banker` block (runtime/resume/banker_score.py): read when
/// the engine sends it, the ATS score as before when it doesn't, and always as bands.
@MainActor
struct ResumeBankerTests {
    /// The engine's own answer for the canonical resume with its email taken out (a critical error,
    /// so the score is held at 79), trimmed to what the app reads.
    private static let fixture = """
    {"score":79,"notScored":null,"ceiling":79,"components":[
    {"id":"experience","label":"Experience","earned":35,"max":35,"summary":"Finance roles with action verbs and results"},
    {"id":"polish","label":"Polish","earned":14,"max":20,"summary":"Add your email address"}],
    "findings":[{"id":"no-email:personal-1:email","rule":"no-email","component":"polish","severity":"critical",
    "problem":"Add your email address. Without it a banker can't reach you.","nodeId":"personal-1","field":"email","points":6}],
    "explanation":"A deterministic estimate of a banker's first read."}
    """

    private static func analysis(banker: String?, ats: Int = 90) -> JSONValue {
        let block = banker.map { ",\"banker\":\($0)" } ?? ""
        return JSONValue.decoded(Data("{\"ats\":{\"score\":\(ats)}\(block)}".utf8)) ?? .null
    }

    private static let resume: JSONValue = .object([
        "id": .string("r1"),
        "sections": .array([.object(["id": .string("s2"), "type": .string("experience"), "title": .string("Experience"),
                                     "entries": .array([.object(["id": .string("e1"), "organization": .string("Acme Capital")])])])]),
    ])

    @Test func theBankersScoreLeadsWhenTheEngineSendsOne() {
        let review = ResumeReview(analysis: Self.analysis(banker: Self.fixture), analyzed: 3)
        #expect(review.banker != nil)
        #expect(review.headline == 79 && review.score == 90)
        #expect(review.scoreName == "Resume score")
        #expect(ResumeReviewView.shown(review, Self.resume, kind: .resume) == 79)
        #expect(ResumeReview.band(review.headline ?? 0) == "Almost There")
        #expect(ResumeReviewView.spoken(review, Self.resume, generation: 3) == "Resume score: Almost There")
    }

    @Test func saysWhyItIsHeldDown() {
        let review = ResumeReview(analysis: Self.analysis(banker: Self.fixture), analyzed: 3)
        #expect(review.ceilingReason == "Held at Almost There until this is fixed: Add your email address.")
        let caption = ResumeReviewView.caption(review, Self.resume, kind: .resume, aiOn: false, generation: 3)
        #expect(caption.hasPrefix(ResumeReviewView.bankerCaption + ". Held at Almost There"))
    }

    @Test func noFinanceHoldsItAtShaky() {
        let block = """
        {"score":59,"notScored":null,"ceiling":59,"components":[],"explanation":"",
        "findings":[{"id":"no-finance","rule":"no-finance","component":"experience","severity":"critical","problem":"None of your roles is finance work.","points":12}]}
        """
        let review = ResumeReview(analysis: Self.analysis(banker: block), analyzed: 0)
        #expect(review.ceilingReason == "Held at Shaky: none of your roles is finance work.")
    }

    @Test func fallsBackToTheAtsScoreWithoutTheBlock() {
        let review = ResumeReview(analysis: Self.analysis(banker: nil), analyzed: 3)
        #expect(review.banker == nil && review.ceilingReason == nil)
        #expect(review.headline == 90 && review.scoreName == "Resume score")
        #expect(ResumeReviewView.spoken(review, Self.resume, generation: 3) == "Resume score: Nailed It")
        #expect(ResumeReviewView.caption(review, Self.resume, kind: .resume, aiOn: false, generation: 3)
            == "\(ResumeReviewView.atsCaption). AI review is off.")
    }

    @Test func aNotScoredBlockShowsItsReasonAndNoBand() {
        let block = "{\"score\":null,\"notScored\":\"Add experience to see a score.\",\"ceiling\":null,\"components\":[],\"findings\":[],\"explanation\":\"\"}"
        let review = ResumeReview(analysis: Self.analysis(banker: block), analyzed: 1)
        #expect(review.headline == nil)
        #expect(ResumeReviewView.caption(review, Self.resume, kind: .resume, aiOn: false, generation: 1) == "Add experience to see a score.")
    }
}
