import CoreText
import Foundation
import Testing
@testable import WSPPrep

/// Every color token matches src/index.css, light (`@theme`) and dark (`.dark`).
struct TokenTests {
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
            #expect(token.hex.light == expectedLight, "--color-\(token.rawValue)")
            #expect(token.hex.dark == dark[token.rawValue] ?? expectedLight, "--color-\(token.rawValue) (dark)")
        }
    }

    @Test func interIsRegistered() {
        TextStyle.registerFonts()
        for weight in [TextStyle.Weight.regular, .medium, .semibold, .bold] {
            #expect(CTFontCopyPostScriptName(CTFontCreateWithName(weight.postScriptName as CFString, 17, nil)) as String == weight.postScriptName)
        }
    }
}
