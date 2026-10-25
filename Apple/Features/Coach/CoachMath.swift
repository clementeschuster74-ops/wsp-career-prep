import Foundation

// The Coach's math, as the web sets it (scripts/build-coach.mjs: remark-math with
// `singleDollarTextMath: false`, and `\(…\)` rewritten to `$$…$$`). Only `$$…$$` (inline or on its
// own line) and `\(…\)` are math; a single `$` is always plain text, so "$100 and $200" is money.
// SwiftUI has no TeX typesetter, so a formula is shown as Unicode text: commands become their symbols
// (\times ×, \le ≤, Greek letters), \frac{a}{b} becomes a/b, \text{…} its words, simple powers and
// indices super- and subscripts, and escaped spaces and signs plain ones.
enum CoachMath {
    /// `\(…\)` as `$$…$$`, the way the web's rich text normalizes it before parsing.
    private nonisolated static func normalized(_ line: String) -> String {
        line.replacing(#/\\\((.+?)\\\)/#) { "$$\($0.1)$$" }
    }

    /// The display formulas on a line of their own: `$$a$$`, or several in a row (`$$a$$ $$b$$`),
    /// each as TeX; nil for any other line.
    nonisolated static func display(_ line: String) -> [String]? {
        let line = normalized(line)
        guard line.count > 4, line.hasPrefix("$$"), line.hasSuffix("$$") else { return nil }
        let parts = line.dropFirst(2).dropLast(2).components(separatedBy: "$$")
        // Between formulas there is only space; anything else means the line isn't all math.
        guard parts.enumerated().allSatisfy({ $0.offset.isMultiple(of: 2) || $0.element.allSatisfy(\.isWhitespace) })
        else { return nil }
        return parts.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element)
    }

    /// A line with each inline `$$…$$` or `\(…\)` turned into text; a single `$` is left alone.
    nonisolated static func inline(_ line: String) -> String {
        // An escaped \$ is a dollar sign, never a delimiter.
        let escaped = "\u{E000}"
        return normalized(line.replacing("\\$", with: escaped))
            .replacing(#/\$\$([^\n]+?)\$\$/#) { text(String($0.1)) }
            .replacing(escaped, with: "$")
    }

    /// TeX as readable Unicode text.
    nonisolated static func text(_ tex: String) -> String {
        // Environments (aligned, cases) keep only their rows; a bare & is an alignment mark.
        let ampersand = "\u{E001}"
        var s = tex.replacing("\\&", with: ampersand)
            .replacing(#/\\(?:begin|end)\{[^{}]*\}/#, with: "")
            .replacing("&", with: "")
            .replacing(ampersand, with: "\\&")
        // Words in the formula, innermost first.
        for command in ["text", "textbf", "textit", "mathrm", "mathbf", "mathit", "operatorname"] {
            s = s.replacing(try! Regex("\\\\\(command)\\{([^{}]*)\\}")) { String($0.output[1].substring ?? "") }
        }
        s = s.replacing(#/\^\{([^{}]*)\}|\^(\S)/#) { script(String($0.1 ?? $0.2 ?? ""), superscripts, "^") }
        s = s.replacing(#/_\{([^{}]*)\}|_(\S)/#) { script(String($0.1 ?? $0.2 ?? ""), subscripts, "_") }
        // Fractions and roots, innermost first; a fraction's side with more than one term bracketed.
        while true {
            if let m = s.firstMatch(of: #/\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}/#) {
                s.replaceSubrange(m.range, with: "\(group(String(m.1)))/\(group(String(m.2)))")
            } else if let m = s.firstMatch(of: #/\\sqrt\{([^{}]*)\}/#) {
                s.replaceSubrange(m.range, with: "√(\(m.1))")
            } else {
                break
            }
        }
        s = s.replacing(#/\\([A-Za-z]+|.)/#) { symbols[String($0.1)] ?? String($0.1) }
        // Each row on its own line (a `\\` break, or the block's own lines).
        return s.replacing(#/[{}]/#, with: "").replacing(#/ {2,}/#, with: " ")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private nonisolated static func group(_ side: String) -> String {
        side.contains(where: { " +-−×·".contains($0) }) ? "(\(side))" : side
    }

    /// A power or index as raised or lowered characters when all of them have one, else `^(…)`.
    private nonisolated static func script(_ body: String, _ table: [Character: Character], _ mark: String) -> String {
        let mapped = body.compactMap { table[$0] }
        if mapped.count == body.count, !body.isEmpty { return String(mapped) }
        return body.count == 1 ? "\(mark)\(body)" : "\(mark)(\(body))"
    }

    private nonisolated static let superscripts: [Character: Character] = Dictionary(
        uniqueKeysWithValues: zip("0123456789+-=()n", "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ⁿ"))
    private nonisolated static let subscripts: [Character: Character] = Dictionary(
        uniqueKeysWithValues: zip("0123456789+-=()aehijklmnoprstuvx", "₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎ₐₑₕᵢⱼₖₗₘₙₒₚᵣₛₜᵤᵥₓ"))

    private nonisolated static let symbols: [String: String] = [
        "times": "×", "cdot": "·", "div": "÷", "pm": "±", "mp": "∓",
        "le": "≤", "leq": "≤", "ge": "≥", "geq": "≥", "neq": "≠", "ne": "≠", "approx": "≈", "equiv": "≡",
        "infty": "∞", "sum": "Σ", "prod": "Π", "partial": "∂",
        "to": "→", "rightarrow": "→", "leftarrow": "←", "Rightarrow": "⇒", "Leftarrow": "⇐",
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "Delta": "Δ", "epsilon": "ε",
        "theta": "θ", "lambda": "λ", "mu": "μ", "pi": "π", "rho": "ρ", "sigma": "σ", "Sigma": "Σ",
        "tau": "τ", "phi": "φ", "omega": "ω",
        "left": "", "right": "", "big": "", "Big": "", "displaystyle": "",
        "quad": " ", "qquad": " ", " ": " ", ",": " ", ";": " ", ":": " ", "!": "",
        "%": "%", "$": "$", "&": "&", "\\": "\n", "_": "_", "#": "#",
    ]
}
