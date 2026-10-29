import Foundation

/// src/data/programName.ts: a short, standard name for a program, for the tracker's rows: "Summer
/// Analyst · FIG · London". The raw title stays the accessible name. Display only, nothing stored.
/// Every word comes from the title: the role, one group and the cities are found in it, never
/// guessed. The year, the country, the firm and "Investment Banking" are dropped. A title with no
/// recognizable role is shown as written, minus the year.
enum ProgramName {
    private static func re(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    /// The role, most specific first; nil keeps the title's own words, capitalized.
    private static let ROLES: [(NSRegularExpression, String?)] = [
        (re(#"off[- ]?cycle (?:\w+ )?intern"#), "Off-cycle Intern"),
        (re(#"off[- ]?cycle (?:\w+ )?analyst"#), "Off-cycle Analyst"),
        (re(#"off[- ]?cycle"#), "Off-cycle"),
        (re(#"spring (?:insight )?(?:week|program(?:me)?)|insight (?:day|week|program(?:me)?)s?"#), nil),
        (re(#"summer associate"#), "Summer Associate"),
        (re(#"summer (?:financial )?analyst"#), "Summer Analyst"),
        (re(#"full[- ]?time analyst"#), "Full-Time Analyst"),
        (re(#"new analyst"#), "New Analyst"),
        (re(#"financial analyst"#), "Financial Analyst"),
        (re(#"summer intern(?:ship)?"#), "Summer Internship"),
        (re(#"\bintern(?:ship)?\b"#), "Internship"),
    ]

    /// The group, one per title, the first listed that the title mentions.
    private static let GROUPS: [(NSRegularExpression, String)] = [
        (re(#"financial institutions? group|\bfig\b"#), "FIG"),
        (re(#"healthcare"#), "Healthcare"),
        (re(#"real estate, lodging & leisure"#), "Real Estate, Lodging & Leisure"),
        (re(#"real estate"#), "Real Estate"),
        (re(#"power, utilities & renewables"#), "Power, Utilities & Renewables"),
        (re(#"consumer retail"#), "Consumer Retail"),
        (re(#"\benergy\b"#), "Energy"),
        (re(#"\bm&a\b"#), "M&A"),
        (re(#"equity capital markets|\becm\b"#), "ECM"),
        (re(#"debt capital markets|\bdcm\b"#), "DCM"),
        (re(#"\btmt\b|technology, media (?:&|and) telecom"#), "TMT"),
        (re(#"restructuring"#), "Restructuring"),
        (re(#"capital solutions"#), "Capital Solutions"),
        (re(#"capital markets(?! strats)"#), "Capital Markets"),
        (re(#"latin america group"#), "Latin America"),
        (re(#"equity research"#), "Equity Research"),
        (re(#"quantitative strats"#), "Quantitative Strats"),
        (re(#"sales (?:&|and) trading"#), "Sales & Trading"),
        (re(#"global markets"#), "Global Markets"),
    ]

    private static let CITIES = [
        "London, New York, Hong Kong, Singapore, Tokyo, Frankfurt, Munich, Paris, Milan, Madrid, Amsterdam, Zurich, Geneva, Stockholm, Copenhagen, Oslo, Helsinki, Dublin, Edinburgh, Manchester, Birmingham, Luxembourg, Brussels, Vienna, Warsaw, Lisbon, Istanbul",
        "Dubai, Abu Dhabi, Doha, Riyadh, Tel Aviv, Johannesburg, Cape Town, Lagos, Nairobi, Mumbai, Bengaluru, Seoul, Taipei, Shanghai, Beijing, Sydney, Melbourne, Jakarta, Kuala Lumpur, Bangkok",
        "Boston, Chicago, San Francisco, Los Angeles, Houston, Dallas, Atlanta, Charlotte, Minneapolis, Washington, Miami, Denver, Philadelphia, Seattle, Austin, Menlo Park, Palo Alto, Salt Lake City, Toronto, Sao Paulo, Mexico City, Santiago",
    ].joined(separator: ", ").components(separatedBy: ", ")

    /// What each city is called, by its lowercase spelling in a title.
    private static let NAMED: [String: String] = Dictionary(
        CITIES.map { ($0.lowercased(), $0) } + [("ny", "New York"), ("sf", "San Francisco")],
        uniquingKeysWith: { first, _ in first }
    )

    /// Longest first, so "New York City" is New York and never New alone.
    private static let CITY = re(#"\b("# + (CITIES + ["NY", "SF"]).sorted { $0.count > $1.count }
        .map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|") + #")\b"#)
    private static let CLASS_OF = re(#"\(?\bclass of\s*20\d\d\)?"#)
    private static let YEAR = re(#"\b20\d\d\b"#)
    private static let SPACES = re(#"\s+"#)
    private static let EDGES = re(#"^[\s|,;:–—-]+|[\s|,;:–—-]+$"#)
    private static let WORD_START = re(#"\b[a-z]"#)

    private static func replace(_ re: NSRegularExpression, in text: String, with template: String) -> String {
        re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }

    private static func firstMatch(_ re: NSRegularExpression, _ text: String) -> String? {
        re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).map { (text as NSString).substring(with: $0.range) }
    }

    /// `titled`: each word's first lowercase letter raised.
    private static func titled(_ text: String) -> String {
        var out = text as NSString
        for m in WORD_START.matches(in: text, options: [], range: NSRange(text.startIndex..., in: text)) {
            out = out.replacingCharacters(in: m.range, with: out.substring(with: m.range).uppercased()) as NSString
        }
        return out as String
    }

    static func short(_ title: String) -> String {
        var plain = replace(CLASS_OF, in: title, with: " ")
        plain = replace(YEAR, in: plain, with: " ")
        plain = Utils.trim(replace(SPACES, in: plain, with: " "))
        var role = ""
        for (re, label) in ROLES {
            if let m = firstMatch(re, plain) {
                role = label ?? titled(m)
                break
            }
        }
        if role.isEmpty {
            let bare = replace(EDGES, in: plain, with: "")
            return bare.isEmpty ? Utils.trim(title) : bare
        }
        let group = GROUPS.first { firstMatch($0.0, plain) != nil }?.1
        var cities: [String] = []
        for m in CITY.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
            let name = NAMED[(plain as NSString).substring(with: m.range(at: 1)).lowercased()] ?? ""
            if !name.isEmpty, !cities.contains(name) { cities.append(name) }
        }
        return [role, group ?? "", cities.joined(separator: " / ")].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
