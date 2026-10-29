import Foundation

/// src/data/firms.ts. The banks the application tracker lists, in four tiers, names only, each tier
/// ranked by standing for investment banking recruiting, the strongest first: the order the tracker
/// shows them in. Bulge Bracket, Elite Boutique and Middle Market follow Trackr's US finance tracker;
/// Regionals (the investment banks of regional commercial banks and smaller regional firms) is a tier
/// Trackr lacks, and the owner's calls win (firms.ts says which). A listed name is never renamed:
/// saved applications refer to it.
enum Firms {
    /// firms.ts `FirmGroupId`.
    enum GroupID: String, Sendable {
        case bulgeBracket = "bulge-bracket"
        case eliteBoutique = "elite-boutique"
        case middleMarket = "middle-market"
        case regional
    }

    struct Group: Sendable {
        let id: GroupID
        let label: String
        let firms: [String]
    }

    /// firms.ts `FIRM_GROUPS`.
    static let groups = [
        Group(id: .bulgeBracket, label: "Bulge Bracket", firms: [
            "Goldman Sachs", "Morgan Stanley", "J.P. Morgan", "Bank of America", "Citi", "Barclays",
            "Deutsche Bank", "UBS",
        ]),
        Group(id: .eliteBoutique, label: "Elite Boutique", firms: [
            "Centerview Partners", "Evercore", "PJT Partners", "Qatalyst Partners", "Lazard",
            "Moelis & Company", "Perella Weinberg Partners", "LionTree", "Raine Group",
            "M. Klein and Company",
        ]),
        Group(id: .middleMarket, label: "Middle Market", firms: [
            "Jefferies", "Rothschild & Co", "Houlihan Lokey", "Wells Fargo", "RBC Capital Markets",
            "Guggenheim Securities", "Allen & Company", "William Blair", "Harris Williams", "Ardea Partners",
            "Solomon Partners", "Lincoln International", "Baird", "Piper Sandler", "FT Partners",
            "Ducera Partners", "Leerink Partners", "Union Square Advisors", "Mizuho", "BMO Capital Markets",
            "Nomura", "SMBC", "MUFG", "KeyBanc Capital Markets", "Stifel", "Raymond James",
            "Cantor Fitzgerald", "Macquarie", "TD Securities", "Eastdil Secured", "Stephens",
            "Needham & Company", "Oppenheimer & Co.", "Canaccord Genuity", "CIBC Capital Markets",
            "Scotiabank", "HSBC", "BNP Paribas", "Société Générale", "Crédit Agricole CIB", "Natixis",
            "Santander", "ING", "Stout",
        ]),
        Group(id: .regional, label: "Regionals", firms: [
            "Truist Securities", "PNC Capital Markets", "Citizens", "Fifth Third Securities",
            "Huntington Capital Markets", "Regions Securities", "Capital One", "D.A. Davidson",
            "Brown Gibbons Lang & Company", "B. Riley Securities", "Mesirow", "Texas Capital", "Ziegler",
            "Wedbush Securities",
        ]),
    ]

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
        uniquingKeysWith: { first, _ in first }
    )

    /// firms.ts `listedFirm`: the listed firm a name is, or nil for one of the student's own.
    static func listed(_ name: String) -> (group: GroupID, name: String)? {
        listedByKey[key(name)]
    }
}
