import Foundation
import Testing
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
@testable import WSPPrep

/// MetaIcons matches src/components/questions/MetaIcons.tsx: the meta line's items for every bank
/// question (and an own one) at real roles, and the icons' colors, bars, dots and tag
/// styles. The web code rendered the goldens (Apple/scripts/goldens/meta-icons.goldens.tsx).
struct MetaIconsTests {
    struct Golden: Decodable {
        struct Row: Decodable {
            let id: String
            let role: String
            /// What the page passed: nil for nothing, else the web's `tierOf`.
            let tier: Relevance.Tier?
            let hideWays: Bool
            let items: [String]
        }
        struct Level: Decodable {
            let color: String
            let opacities: [Double]
        }
        struct TierStyle: Decodable {
            let color: String
            /// The lucide icon's name.
            let icon: String
        }
        struct Dot: Decodable {
            let fill: String?
            let border: String?
        }
        struct Tag: Decodable {
            let color: String
            let mark: String
            let tint: String
            let filled: Bool
            let hint: String
            /// Whether the TagIcon fills, off then on.
            let fills: [Bool]
        }
        let own: Question
        let meta: [Row]
        let levels: [String: Level]
        let tiers: [String: TierStyle]
        let dots: [String: Dot]
        let tags: [String: Tag]
    }

    static func golden() throws -> Golden {
        try MetaOrderGoldens.load(Golden.self, "meta-icons")
    }

    @Test func metaLineMatchesTheWebForEveryQuestion() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        let all = catalog.all + [golden.own]
        try #require(all.map(\.id) == golden.meta.map(\.id))
        for (x, row) in zip(all, golden.meta) {
            if let tier = row.tier {
                #expect(Relevance.tierOf(row.role, x, in: catalog) == tier, "\(x.id)")
            }
            let items = MetaIcons.items(x, tier: row.tier, hideWays: row.hideWays).map(MetaIcons.text)
            #expect(items == row.items, "\(x.id), \(row.role)")
        }
    }

    @Test func explainSaysWhatEachTagMeansForTheRole() {
        #expect(MetaIcons.explain(.tier(.always), role: "Investment Banking") == "Always asked: expect it in Investment Banking interviews.")
        #expect(MetaIcons.explain(.tier(.sometimes), role: "Private Equity") == "Rarely asked: extra practice, not on your Private Equity list.")
        #expect(MetaIcons.explain(.difficulty(.hard), role: "Investment Banking") == "Hard: among the hardest questions in the bank.")
        #expect(MetaIcons.explain(.notAsked("Not asked for Private Equity"), role: "Private Equity") == "Not asked for Private Equity: outside your list.")
    }

    @Test func wordingsLabelCountsTheQuestionAndItsVariants() throws {
        let own = try Self.golden().own
        #expect(MetaIcons.wordingsLabel(own) == "2 wordings")
        var one = own
        one.variants = []
        #expect(MetaIcons.wordingsLabel(one) == nil)
        one.variants = nil
        #expect(MetaIcons.wordingsLabel(one) == nil)
    }

    @Test func iconsMatchTheWeb() throws {
        let golden = try Self.golden()
        for level in Difficulty.allCases {
            let web = try #require(golden.levels[level.rawValue])
            #expect(MetaIcons.level(level).color.rawValue == web.color)
            #expect((0..<3).map { MetaIcons.barOpacity(level, $0) } == web.opacities)
        }
        for tier in QuestionMeta.ListTier.allCases {
            let web = try #require(golden.tiers[tier.rawValue])
            let style = MetaIcons.tierStyle(tier)
            #expect(style.color.rawValue == web.color)
            // The web's own lucide flame, repeat and circle-dashed, as custom symbols.
            #expect(style.symbol == "lucide.\(web.icon)")
        }
        for band in QuestionMeta.ScoreBand.allCases {
            let web = try #require(golden.dots[band.rawValue])
            let dot = MetaIcons.dot(band)
            #expect((dot.hollow ? web.border : web.fill) == dot.color.rawValue, "\(band)")
            #expect((dot.hollow ? web.fill : web.border) == nil, "\(band)")
        }
        #expect(golden.tags.count == QuestionMeta.Tag.allCases.count)
        for tag in QuestionMeta.Tag.allCases {
            let web = try #require(golden.tags[tag.rawValue])
            let ui = TagUI.of(tag)
            #expect("text-\(ui.color.rawValue)" == web.color)
            #expect("text-\(ui.mark.rawValue)" == web.mark)
            #expect("bg-\(ui.tint.rawValue)" + (ui.tintOpacity < 1 ? "/\(Int((ui.tintOpacity * 100).rounded()))" : "") == web.tint)
            #expect(ui.filled == web.filled)
            #expect(ui.hint == web.hint)
            #expect([false, true].map { $0 && ui.filled && ui.icon.fills } == web.fills)
        }
    }

    /// The marks' names and tooltips in QuestionRow.tsx and QuestionDetail.tsx.
    @Test func markCopy() {
        #expect(StudyMark.crown.accessibilityLabel(on: false) == "Mark as mastered")
        #expect(StudyMark.crown.accessibilityLabel(on: true) == "Mark as mastered")
        #expect(StudyMark.weak.accessibilityLabel(on: true) == "Mark as weak")
        #expect(StudyMark.star.accessibilityLabel(on: false) == "Star question")
        #expect(StudyMark.star.accessibilityLabel(on: true) == "Unstar question")
        #expect(StudyMark.crown.tooltip(on: false) == "Mark as mastered")
        #expect(StudyMark.crown.tooltip(on: true) == "Unmark mastered")
        #expect(StudyMark.weak.tooltip(on: false) == "Mark as weak")
        #expect(StudyMark.weak.tooltip(on: true) == "Unmark weak")
        #expect(StudyMark.star.tooltip(on: false) == "Star")
        #expect(StudyMark.star.tooltip(on: true) == "Unstar")
        #expect(StudyMark.allCases.filter(\.fills) == [.crown, .star])
    }

    /// Each mark's symbol, and the `.fill` twin of those that fill, is in the app's assets: a wrong
    /// name draws nothing.
    @Test func everyMarkSymbolExists() {
        for mark in StudyMark.allCases {
            for name in mark.fills ? [mark.symbol, mark.symbol + ".fill"] : [mark.symbol] {
                #if canImport(UIKit)
                #expect(UIImage(named: name) != nil, "\(name)")
                #else
                #expect(NSImage(named: name) != nil, "\(name)")
                #endif
            }
        }
    }

    /// index.css `.mark-icon`: pressed 1.18, pointed-at or open 1.12 (winning over pressed), none
    /// under Reduce Motion.
    @Test func markGrowScale() {
        #expect(MetaIcons.markScale(pressed: false, lit: false, reduceMotion: false) == 1)
        #expect(MetaIcons.markScale(pressed: true, lit: false, reduceMotion: false) == 1.18)
        #expect(MetaIcons.markScale(pressed: false, lit: true, reduceMotion: false) == 1.12)
        #expect(MetaIcons.markScale(pressed: true, lit: true, reduceMotion: false) == 1.12)
        #expect(MetaIcons.markScale(pressed: true, lit: true, reduceMotion: true) == 1)
    }

    /// The study card's marks: Mastered is Progress Green (done), the others keep their own colors;
    /// an unset mark is silver (three tokens), which the row's icons never use.
    @Test func masteredIsProgressGreenAndUnsetMarksAreSilver() {
        let mastered = TagUI.of(.mastered)
        #expect(mastered.color == .progress && mastered.tint == .progressSoft && mastered.filled)
        #expect(TagUI.of(.weak).color == .weak)
        #expect([Token.markSilverHi, .markSilverMid, .markSilverLo].map(\.rawValue) == ["mark-silver-hi", "mark-silver-mid", "mark-silver-lo"])
    }

    /// QuestionMeta.tsx's "Not asked for {role}" sits after the tier and before "Yours".
    @Test func notAskedLineGoesAfterTheTier() throws {
        let own = try Self.golden().own
        let items = MetaIcons.items(own, tier: .always, hideWays: false, notAsked: "Not asked for Private Equity")
        #expect(items.map(MetaIcons.text) == ["Always asked", "Not asked for Private Equity", "Yours", "Medium", "2 wordings"])
    }
}
