import CoreText
import Foundation
import Testing
@testable import WSPPrep

/// Every color token matches src/index.css, light (`@theme`) and dark (`.dark`), except the light
/// text tokens `darkened` takes one step darker for 4.5:1 (web-fixes.md).
struct TokenTests {
    /// The web's light value of each text token the app darkens, so the CSS is still checked.
    static let darkened: [Token: UInt32] = [.muted: 0x606e65, .mutedFaint: 0x626f66, .placeholder: 0x657269]

    /// WCAG relative luminance contrast of two sRGB colors.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ c: UInt32) -> Double {
            let rgb = [16, 8, 0].map { shift -> Double in
                let v = Double(c >> UInt32(shift) & 0xff) / 255
                return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    static func block(_ css: String, _ opener: String) -> [String: UInt32] {
        guard let start = css.range(of: opener), let end = css[start.upperBound...].range(of: "\n}") else { return [:] }
        var out: [String: UInt32] = [:]
        for match in css[start.upperBound..<end.lowerBound].matches(of: /--color-([a-z0-9-]+):\s*#([0-9a-fA-F]{6});/) {
            out[String(match.1)] = UInt32(match.2, radix: 16)
        }
        return out
    }

    @Test func tokensMatchTheCSS() throws {
        let css = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/index.css"), encoding: .utf8)
        let light = Self.block(css, "@theme {")
        let dark = Self.block(css, "\n.dark {")
        #expect(light.count > 30 && dark.count > 30)
        for token in Token.allCases {
            let expectedLight = try #require(light[token.rawValue], "--color-\(token.rawValue) is not in @theme")
            #expect((Self.darkened[token] ?? token.hex.light) == expectedLight, "--color-\(token.rawValue)")
            #expect(token.hex.dark == dark[token.rawValue] ?? expectedLight, "--color-\(token.rawValue) (dark)")
        }
    }

    /// Each darkened token is at least 4.5:1 on the light fills text sits on (Tab, Brand Soft,
    /// Row, and the composer pill: Page with 6% Ink, AIComposer.css:21).
    @Test func darkenedTextPassesContrast() {
        let fills: [UInt32] = [Token.tab.hex.light, Token.brandSoft.hex.light, Token.row.hex.light, 0xedeeee]
        for token in Self.darkened.keys {
            for fill in fills {
                #expect(Self.contrast(token.hex.light, fill) >= 4.5, "--color-\(token.rawValue) on \(String(fill, radix: 16))")
            }
        }
    }

    /// The search field's tokens (index.css 40-41 light, 108-109 dark) and the dialog scrim
    /// (Modal.tsx `backdrop:bg-black/25`, no dark override).
    @Test func searchTokensAndScrim() throws {
        let css = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/index.css"), encoding: .utf8)
        let light = Self.block(css, "@theme {")
        let dark = Self.block(css, "\n.dark {")
        #expect(light["search-icon"] == 0x747474 && dark["search-icon"] == 0xb9c8be)
        #expect(light["search-placeholder"] == 0x69756d && dark["search-placeholder"] == 0xb9c8be)
        #expect(Token.searchIcon.hex.light == 0x747474 && Token.searchIcon.hex.dark == 0xb9c8be)
        #expect(Token.searchPlaceholder.hex.light == 0x69756d && Token.searchPlaceholder.hex.dark == 0xb9c8be)
        let modal = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/components/shared/Modal.tsx"), encoding: .utf8)
        #expect(modal.contains("backdrop:bg-black/25"))
        #expect(Token.scrimOpacity == 0.25)
    }

    /// Apple/DESIGN.md's color tokens, which Impeccable reads, match `Token`: `name` is the light
    /// value and `name-dark` the dark one.
    @Test func designDocMatchesTokens() throws {
        let doc = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../DESIGN.md"), encoding: .utf8)
        let colors = doc.matches(of: /\n  ([a-z0-9-]+): '#([0-9a-f]{6})'/)
        #expect(colors.count > 40)
        for color in colors {
            let name = String(color.1)
            let isDark = name.hasSuffix("-dark")
            let token = try #require(Token(rawValue: isDark ? String(name.dropLast(5)) : name), "\(name) is not a Token")
            #expect((isDark ? token.hex.dark : token.hex.light) == UInt32(color.2, radix: 16), "\(name)")
        }
    }

    @Test func interIsRegistered() {
        TextStyle.registerFonts()
        for weight in [TextStyle.Weight.regular, .medium, .semibold, .bold] {
            #expect(CTFontCopyPostScriptName(CTFontCreateWithName(weight.postScriptName as CFString, 17, nil)) as String == weight.postScriptName)
        }
    }
}
