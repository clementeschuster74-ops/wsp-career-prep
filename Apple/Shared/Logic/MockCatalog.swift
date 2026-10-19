import Foundation

/// src/data/mockCatalog.ts (FEATURES M-07). The mock interviews suggested for each role: real
/// recruiting experiences (a first round, a technical screen, a deal walkthrough), not knowledge
/// domains. The role is the career being prepared for and is shown once at the top of the page, so
/// titles don't repeat it. Each draws its questions from the Question Bank's topics underneath. The
/// first few are the headline set; the rest (`more`) sit under "More interviews".
///
/// Layout: none. This is bundled data; the cards that show it (MockHomeView, via MockSuggestions)
/// own the iPhone and iPad/Mac presentation, so nothing moves here.
enum MockCatalog {
    /// mockCatalog.ts `Partial<MockSetup>`: only the choices an interview presets; the caller lays
    /// them over `Mock.DEFAULT_SETUP` (the web's `{ ...DEFAULT_SETUP, ...c.setup }`).
    struct Preset: Hashable, Sendable {
        var mix: Mock.Mix?
        /// Topic names (`Chapter.name`).
        var topics: [String]?
        var source: Mock.Source?
        var difficulty: Mock.Difficulty?
        var length: Mock.Length?
        var count: Int?
        var whole: Bool?
        var format: Mock.Format?
    }

    /// mockCatalog.ts `CatalogInterview`.
    struct CatalogInterview: Hashable, Sendable, Identifiable {
        let id: String
        let title: String
        /// How long it runs, as the card shows it ("25–30 min").
        let time: String
        let detail: String
        let setup: Preset
        /// Under "More interviews".
        let more: Bool
    }

    /// The role's suggested interviews in the web's order; none for a role the web doesn't know.
    static func catalogFor(_ role: String) -> [CatalogInterview] {
        CATALOG[role] ?? []
    }

    private static let ACC = "Accounting"
    private static let EV = "EV / Equity Value / Capital Structure"
    private static let VAL = "Valuation"
    private static let MA = "M&A"
    private static let LBO = "LBO / Sponsors"
    private static let MOD = "Financial Modeling / Excel Logic"
    private static let CF = "Corporate Finance / Markets"
    private static let BT = "Brainteasers"
    private static let IND = "Industry / Deal Judgment"
    private static let BEH = "Behavioral / Practical Judgment"

    // Questions run about 2.5 minutes each, so a card's time sets how many it asks (`count`).

    // Every role starts with the two light formats: a networking call, and the resume walkthrough.
    private static let coffeeChat = CatalogInterview(
        id: "coffee-chat", title: "Coffee chat", time: "10 min",
        detail: "A casual networking call with an analyst: your story, why the firm, and the questions you ask them.",
        setup: Preset(mix: .behavioral, difficulty: .standard, count: 4, format: .coffeeChat), more: false
    )
    private static let resumeStory = CatalogInterview(
        id: "resume-story", title: "Resume story", time: "5 min",
        detail: "The “walk me through your resume” answer on its own, timed, with a follow-up.",
        setup: Preset(mix: .behavioral, difficulty: .standard, count: 1, format: .resumeStory), more: false
    )

    private static func firstRound(_ detail: String, _ topics: [String] = []) -> CatalogInterview {
        CatalogInterview(
            id: "first-round", title: "First round", time: "25–30 min", detail: detail,
            setup: Preset(mix: .full, topics: topics, difficulty: .adaptive, count: 11), more: false
        )
    }

    private static func behavioral(_ detail: String) -> CatalogInterview {
        CatalogInterview(
            id: "behavioral", title: "Behavioral & fit", time: "20 min", detail: detail,
            setup: Preset(mix: .behavioral, difficulty: .adaptive, count: 8), more: false
        )
    }

    private static func topic(
        _ id: String, _ title: String, _ time: String, _ detail: String, _ topics: [String],
        _ count: Int, mix: Mock.Mix = .technical, difficulty: Mock.Difficulty = .adaptive,
        more: Bool = false
    ) -> CatalogInterview {
        CatalogInterview(
            id: id, title: title, time: time, detail: detail,
            setup: Preset(mix: mix, topics: topics, difficulty: difficulty, count: count), more: more
        )
    }

    private static let CATALOG: [String: [CatalogInterview]] = [
        "Investment Banking": [
            coffeeChat, resumeStory,
            firstRound(
                "A realistic first-round mix of fit, accounting, valuation and core technical questions."
            ),
            topic(
                "technical-screen", "Technical screen", "20 min",
                "A concentrated technical interview across accounting, equity value and capital structure, valuation, M&A and LBO fundamentals.",
                [ACC, EV, VAL, MA, LBO], 8, difficulty: .standard
            ),
            CatalogInterview(
                id: "superday", title: "Superday", time: "~60 min",
                detail: "Four back-to-back rounds, each with a more senior interviewer: deeper follow-ups, judgment questions and less predictable topics.",
                setup: Preset(mix: .full, topics: [], difficulty: .advanced, length: .superday),
                more: false
            ),
            behavioral(
                "Your story, why banking, why this firm, leadership, failure, teamwork and other fit questions."
            ),
            topic(
                "deep-dive", "Technical deep dive", "30 min",
                "Harder technical questions with multi-step follow-ups, to show whether you really understand the concepts.",
                [], 12, difficulty: .advanced
            ),
            topic(
                "accounting", "Accounting & statements", "15–20 min",
                "Financial statements, how they link, working capital and common accounting changes.",
                [ACC], 7, more: true
            ),
            topic(
                "valuation", "Valuation", "20 min",
                "Valuation methods, enterprise and equity value, comps, precedents and DCF.",
                [VAL, EV], 8, more: true
            ),
            topic(
                "m-and-a", "M&A", "20 min",
                "Accretion/dilution, synergies, purchase accounting, financing and deal logic.",
                [MA], 8, more: true
            ),
            topic(
                "lbo", "LBO fundamentals", "20 min",
                "How an LBO works, returns, leverage and paper LBOs.",
                [LBO], 8, more: true
            ),
            topic(
                "brainteasers", "Brainteasers & mental math", "15 min",
                "Quick math and logic problems, worked out loud.",
                [BT], 6, more: true
            ),
            topic(
                "judgment", "Practical judgment", "20 min",
                "Deal and on-the-job judgment calls, and how you’d handle them.",
                [IND, BEH], 8, mix: .full, more: true
            ),
        ],
        "Private Equity": [
            coffeeChat, resumeStory,
            firstRound("LBO fundamentals, deal experience, investment judgment and fit.", [LBO, IND, BEH]),
            topic(
                "lbo-technical", "LBO technical", "20 min",
                "Returns, leverage, debt paydown, entry and exit assumptions, and sensitivities.",
                [LBO], 8
            ),
            topic(
                "investment-judgment", "Investment judgment", "20 min",
                "Business quality, forming a thesis, risks, diligence and downside cases.",
                [IND], 8
            ),
            topic(
                "deal-walkthrough", "Deal walkthrough", "20 min",
                "Walk through a transaction and defend the thesis, valuation, risks and your contribution.",
                [IND, LBO, BEH], 8, mix: .full, difficulty: .advanced
            ),
            behavioral("Why PE, why this fund, deal experience, career goals and investing mindset."),
            CatalogInterview(
                id: "advanced", title: "Advanced interview", time: "30–45 min",
                detail: "A tougher adaptive interview combining LBO mechanics, investment judgment and deal discussion.",
                setup: Preset(mix: .full, topics: [LBO, IND, VAL, BEH], difficulty: .adaptive, length: .interview),
                more: false
            ),
        ],
        "Restructuring": [
            coffeeChat, resumeStory,
            firstRound("A realistic first-round mix of fit, accounting, capital structure and valuation."),
            topic(
                "rx-technical", "Restructuring technical", "20 min",
                "Accounting, capital structure, valuation and how distress changes the numbers.",
                [ACC, EV, VAL, CF], 8
            ),
            topic(
                "distressed", "Distressed credit", "20 min",
                "Debt, credit and what happens when a company can’t pay, with follow-ups.",
                [CF, EV], 8, difficulty: .advanced
            ),
            topic(
                "waterfall", "Capital structure & waterfall", "20 min",
                "Who gets paid in what order, recoveries and how the capital structure fits together.",
                [EV, CF], 8
            ),
            topic(
                "case", "Case interview", "30 min",
                "Work through a situation like a live restructuring and defend your judgment.",
                [IND, EV, BEH], 12, mix: .full, difficulty: .advanced
            ),
            behavioral("Why restructuring, your story, teamwork and judgment under pressure."),
        ],
        "Hedge Fund / Equity Research": [
            coffeeChat, resumeStory,
            topic(
                "stock-pitch", "Stock pitch", "20 min",
                "Pitch an idea and defend it: the thesis, valuation, catalysts and what could go wrong.",
                [IND, VAL, BEH], 8, mix: .full, difficulty: .advanced
            ),
            topic(
                "thesis", "Investment thesis", "20 min",
                "Business quality, drivers, risks and how you’d form a view on a company.",
                [IND, VAL], 8
            ),
            topic(
                "earnings", "Earnings & valuation", "20 min",
                "Reading financial statements, earnings drivers, multiples and valuation.",
                [ACC, VAL, EV], 8
            ),
            topic(
                "markets", "Markets", "15 min",
                "Rates, the economy, current markets and how they move stocks.",
                [CF], 6
            ),
            firstRound("A realistic first-round mix of fit, accounting, valuation and market questions."),
            behavioral("Why investing, how you think about stocks, your story and fit."),
        ],
        "Corporate FP&A": [
            coffeeChat, resumeStory,
            firstRound("A realistic first-round mix of fit, accounting, modeling and corporate finance."),
            topic(
                "accounting", "Accounting & statements", "15–20 min",
                "Financial statements, how they link, working capital and common accounting changes.",
                [ACC], 7
            ),
            topic(
                "modeling", "Modeling & Excel logic", "20 min",
                "Building and checking a model, forecasting and the logic behind the formulas.",
                [MOD, ACC], 8
            ),
            topic(
                "corp-fin", "Corporate finance", "20 min",
                "Budgeting, capital allocation, cost of capital and valuation basics.",
                [CF, VAL], 8
            ),
            behavioral("Why FP&A, working with the business, your story and fit."),
        ],
        "Sales & Trading": [
            coffeeChat, resumeStory,
            firstRound("A realistic first-round mix of fit, markets and quick math.", [CF, BT, BEH]),
            topic(
                "markets", "Markets", "20 min",
                "Rates, the economy, current markets and how products are priced.",
                [CF], 8
            ),
            topic(
                "brainteasers", "Brainteasers & mental math", "15 min",
                "Quick math and logic problems, worked out loud.",
                [BT], 6
            ),
            topic(
                "markets-pressure", "Markets under pressure", "20 min",
                "Markets and math questions at a faster pace, with follow-ups.",
                [CF, BT], 8, difficulty: .advanced
            ),
            behavioral("Why trading, how you handle pressure, your story and fit."),
        ],
    ]
}
