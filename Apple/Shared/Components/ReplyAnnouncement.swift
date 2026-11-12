import SwiftUI

/// A Coach reply that finished, said to VoiceOver by its first sentence (the Chat, the drill), so a
/// student who isn't looking at the screen hears that it came and how it starts.
enum ReplyAnnouncement {
    static func post(_ reply: String) {
        let first = firstSentence(reply)
        if !first.isEmpty { AccessibilityNotification.Announcement(first).post() }
    }

    /// The reply's first sentence as plain words: its first line with text, without Markdown's
    /// marks, up to the first full stop, question or exclamation mark that ends a sentence.
    static func firstSentence(_ reply: String) -> String {
        let plain = reply.filter { !"*_`#>".contains($0) }
        let line = plain.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .map { $0.hasPrefix("- ") ? String($0.dropFirst(2)) : $0 }
            .first { !$0.isEmpty } ?? ""
        guard let end = line.firstRange(of: /[.?!](\s|$)/) else { return line }
        return String(line[..<end.lowerBound]) + String(line[end.lowerBound])
    }
}
