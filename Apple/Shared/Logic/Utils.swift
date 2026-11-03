import Foundation

/// Text and date rules shared across the app (src/lib/utils.ts): `normalize` for search and scoring,
/// `midSentence` for titles inside a sentence, `relativeDay` for when something happened, and the
/// JavaScript string built-ins they and their callers rely on. The rest of utils.ts is web plumbing
/// SwiftUI already does: `cn` and `viewTab` are class names (views use `Token` styles and
/// `.textStyle`), and `rovingTabs` is a tablist's arrow-key focus, which native pickers and tab
/// views give for free.
enum Utils {
    /// Lowercase and drop a trailing "s" from each word, on both the query and the text, so singular
    /// and plural match either way ("ETFs" finds "ETF", "swap" finds "Swaps").
    ///
    /// The web's `text.toLowerCase().replace(/\b([a-z0-9]{2,}?)s\b/g, '$1')`. A word there is a run of
    /// JavaScript's ASCII `\w` (`[A-Za-z0-9_]`), so "é", "$", "-" and curly quotes end one. Both `\b`
    /// anchors pin the match to a whole run, so a run loses its last "s" exactly when it is three or
    /// more of `[a-z0-9]` ending in "s": "class" → "clas", "is" stays, "foo_bars" stays.
    /// JavaScript's `text.includes(q)` for normalized text: compares bytes, as `includes` compares
    /// code units (`String.contains` would match whole characters and treat composed and decomposed
    /// accents as equal). memmem: the generic `utf8.firstRange(of:)` took 150 ms (Debug) to search
    /// the bank once.
    static func includes(_ text: String, _ q: String) -> Bool {
        var text = text, q = q
        return text.withUTF8 { t in q.withUTF8 { n in n.isEmpty || memmem(t.baseAddress, t.count, n.baseAddress, n.count) != nil } }
    }

    static func normalize(_ text: String) -> String {
        let lower = toLowerCase(text)
        var out: [UInt8] = []
        out.reserveCapacity(lower.utf8.count)
        var length = 0
        var plain = true
        // UTF-8 bytes: a non-ASCII character is all bytes ≥ 0x80, so it never reads as a word byte,
        // and dropping an ASCII "s" keeps the rest valid.
        for byte in lower.utf8 {
            switch byte {
            case 0x61...0x7A, 0x30...0x39: // a-z 0-9
                length += 1
            case 0x41...0x5A, 0x5F: // A-Z _ : word characters the stem can't contain
                length += 1
                plain = false
            default:
                if plain && length >= 3 && out.last == 0x73 { out.removeLast() } // "s"
                length = 0
                plain = true
            }
            out.append(byte)
        }
        if plain && length >= 3 && out.last == 0x73 { out.removeLast() }
        return String(decoding: out, as: UTF8.self)
    }

    /// JavaScript's `String.prototype.toLowerCase`: Unicode's full lowercase mapping scalar by scalar
    /// ("İ" → "i̇", the Kelvin sign → "k"), plus its one context rule: a capital sigma that ends a
    /// word becomes "ς". Swift's `lowercased()` skips that rule, so search would differ on Greek.
    static func toLowerCase(_ text: String) -> String {
        // Nearly every question is plain ASCII, and search lowercases them all on each keystroke.
        if text.utf8.allSatisfy({ $0 < 0x80 }) {
            return String(decoding: text.utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }, as: UTF8.self)
        }
        let scalars = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView()
        for (i, s) in scalars.enumerated() {
            if s.isASCII {
                out.append(s.value >= 0x41 && s.value <= 0x5A ? Unicode.Scalar(UInt8(s.value) + 0x20) : s)
            } else if s == "\u{03A3}" && isFinalSigma(scalars, i) {
                out.append("\u{03C2}")
            } else {
                out.append(contentsOf: s.properties.lowercaseMapping.unicodeScalars)
            }
        }
        return String(out)
    }

    /// Unicode's Final_Sigma condition, as ICU (and so V8) applies it: a cased letter comes before,
    /// and none comes after, skipping case-ignorable characters such as accents and apostrophes.
    private static func isFinalSigma(_ scalars: [Unicode.Scalar], _ i: Int) -> Bool {
        func casedLetter<S: Sequence>(_ indices: S) -> Bool where S.Element == Int {
            for j in indices {
                let p = scalars[j].properties
                if p.isCaseIgnorable { continue }
                return p.isCased
            }
            return false
        }
        return casedLetter((0..<i).reversed()) && !casedLetter((i + 1)..<scalars.count)
    }

    /// JavaScript's `String.prototype.trim`, as the search box applies it before `normalize`. It
    /// strips JavaScript's white space and line terminators, which differ from Foundation's
    /// `.whitespacesAndNewlines` (U+FEFF is stripped here, U+0085 isn't).
    static func trim(_ text: String) -> String {
        let scalars = text.unicodeScalars
        guard let first = scalars.firstIndex(where: { !isJSSpace($0) }) else { return "" }
        let last = scalars.lastIndex(where: { !isJSSpace($0) })!
        return String(scalars[first...last])
    }

    /// ECMAScript WhiteSpace (tab, VT, FF, ZWNBSP and every Zs) and LineTerminator (LF, CR, LS, PS).
    static func isJSSpace(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default:
            false
        }
    }

    /// A title lowercased to sit mid-sentence, keeping acronyms as written: any word with two or more
    /// capitals stays ("DCF strengths" -> "DCF strengths", "Free cash flow" -> "free cash flow").
    ///
    /// The web's `text.replace(/\S+/g, (w) => (/[A-Z].*[A-Z]/.test(w) ? w : w.toLowerCase()))`: a
    /// word is a run of anything but JavaScript white space, "capitals" are ASCII A-Z only, and the
    /// white space between words is kept exactly.
    static func midSentence(_ text: String) -> String {
        var out = ""
        var word = String.UnicodeScalarView()
        func flush() {
            guard !word.isEmpty else { return }
            let capitals = word.lazy.filter { $0.value >= 0x41 && $0.value <= 0x5A }.count
            let w = String(word)
            out += capitals >= 2 ? w : toLowerCase(w)
            word = String.UnicodeScalarView()
        }
        for s in text.unicodeScalars {
            if isJSSpace(s) {
                flush()
                out.unicodeScalars.append(s)
            } else {
                word.append(s)
            }
        }
        flush()
        return out
    }

    /// When something happened, in days: Today, Yesterday, 3 days ago, then the date ("Oct 9").
    /// `t` and `now` are milliseconds since 1970; days are counted between local midnights, rounded
    /// as `Math.round` does so a daylight-saving day still counts as one. A time in the future reads
    /// Today, as on the web.
    static func relativeDay(_ t: Double, _ now: Double = Progress.now()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        func midnight(_ x: Double) -> Double {
            calendar.startOfDay(for: Date(timeIntervalSince1970: x / 1000)).timeIntervalSince1970 * 1000
        }
        // Kept a Double, as on the web: Int(_:) would trap on a far-off or corrupt timestamp.
        let days = ((midnight(now) - midnight(t)) / 86_400_000 + 0.5).rounded(.down)
        if days <= 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        if days < 7 { return "\(Int(days)) days ago" }
        // toLocaleDateString('en-US', { month: 'short', day: 'numeric' }): "Oct 9".
        return DateText.string(Date(timeIntervalSince1970: t / 1000), "MMM d", timeZone: calendar.timeZone)
    }
}
