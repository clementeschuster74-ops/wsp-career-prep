import Foundation

/// src/data/firms.ts. The banks the application tracker lists before the student adds anything: the
/// bulge brackets, the elite boutiques and the main middle-market banks, then better-known regional,
/// international and specialist banks under More banks (folded at first). Names only, A to Z in each
/// group; the groups follow Wall Street Prep's own lists. A firm the student adds that isn't here
/// goes under Your firms.
enum Firms {
    /// firms.ts `FirmGroupId`; the four listed groups, then the student's own.
    enum GroupID: String, Sendable {
        case bulgeBracket = "bulge-bracket"
        case eliteBoutique = "elite-boutique"
        case middleMarket = "middle-market"
        case more
        case yours
    }

    struct Group: Sendable {
        let id: GroupID
        let label: String
        let firms: [String]
    }

    /// firms.ts `FIRM_GROUPS`.
    static let groups = [
        Group(id: .bulgeBracket, label: "Bulge Bracket", firms: [
            "Bank of America", "Barclays", "Citi", "Deutsche Bank", "Goldman Sachs", "J.P. Morgan",
            "Morgan Stanley", "UBS",
        ]),
        Group(id: .eliteBoutique, label: "Elite Boutique", firms: [
            "Centerview Partners", "Evercore", "Lazard", "Moelis & Company", "Perella Weinberg Partners",
            "PJT Partners", "Qatalyst Partners", "Rothschild & Co",
        ]),
        Group(id: .middleMarket, label: "Middle Market", firms: [
            "Baird", "Harris Williams", "Houlihan Lokey", "Jefferies", "KeyBanc Capital Markets",
            "Lincoln International", "Piper Sandler", "Raymond James", "Stifel", "William Blair",
        ]),
        Group(id: .more, label: "More banks", firms: [
            "Allen & Company", "BMO Capital Markets", "BNP Paribas", "Cantor Fitzgerald",
            "CIBC Capital Markets", "Citizens", "Guggenheim Securities", "HSBC", "LionTree",
            "M. Klein and Company", "Macquarie", "Mizuho", "MUFG", "Nomura", "Oppenheimer & Co.",
            "RBC Capital Markets", "Scotiabank", "SMBC", "Société Générale", "TD Securities",
            "Truist Securities", "Wells Fargo",
        ]),
    ]

    /// firms.ts `ALL_FIRMS`: the firm field's suggestions.
    static let all = groups.flatMap(\.firms)

    /// firms.ts `firmKey`: a firm's name as typed and as listed match when only case, spacing and
    /// punctuation differ ("JP Morgan" is J.P. Morgan, "Moelis and Company" is Moelis & Company).
    static func key(_ name: String) -> String {
        var out = ""
        for scalar in name.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars {
            if scalar == "&" {
                out += "and"
            } else if (0x61...0x7A).contains(scalar.value) || (0x30...0x39).contains(scalar.value) {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    private static let listedByKey = Dictionary(
        groups.flatMap { g in g.firms.map { (key($0), (group: g.id, name: $0)) } },
        uniquingKeysWith: { _, last in last }
    )

    /// firms.ts `listedFirm`: the listed firm a name is, or nil for one of the student's own.
    static func listed(_ name: String) -> (group: GroupID, name: String)? {
        listedByKey[key(name)]
    }
}
