import Foundation

/// The Question Bank's search (src/data/questions.ts). The bank itself and its lookups are `Catalog`.
enum Questions {
    /// Every way this question is asked: the main wording first, then its variants.
    static func wordingsOf(_ x: Question) -> [String] {
        [x.q] + (x.variants ?? [])
    }

    /// What the search looks in: the number, every wording and the answer (not the key points),
    /// normalized. The web caches it per bank question; a list that searches on every keystroke can
    /// keep it per question too, recomputing it when an own question is edited.
    static func searchText(_ x: Question) -> String {
        Utils.normalize("\(x.number) \(wordingsOf(x).joined(separator: " ")) \(x.a)")
    }

    /// The Question Bank's search: a question matches when its number, wordings or answer contain the
    /// query, already `normalize`d (`Utils.normalize(Utils.trim(query))`); an empty query matches
    /// everything. Compares bytes, as JavaScript's `includes` compares code units: Swift's
    /// `String.contains` would match by whole characters and treat composed and decomposed accents
    /// as equal, which the web doesn't.
    static func matchesSearch(_ x: Question, _ q: String) -> Bool {
        q.isEmpty || searchText(x).utf8.firstRange(of: q.utf8) != nil
    }
}
