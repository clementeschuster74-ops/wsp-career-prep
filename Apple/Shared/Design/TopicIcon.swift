import Foundation

/// A topic's Lucide glyph, one clear object per topic (Home's By topic tiles): every topic in the
/// bundled catalog has its own (HomeRulesTests pins that); a topic added later shows the open book
/// until it gets one.
enum TopicIcon {
    static func name(_ topic: String) -> String {
        "lucide." + (byTopic[topic] ?? "book-open")
    }

    static let byTopic: [String: String] = [
        "Accounting": "receipt-text",
        "EV / Equity Value / Capital Structure": "scale",
        "Valuation": "chart-candlestick",
        "M&A": "merge",
        "LBO / Sponsors": "layers",
        "Financial Modeling / Excel Logic": "table-2",
        "Corporate Finance / Markets": "landmark",
        "Brainteasers": "puzzle",
        "Industry / Deal Judgment": "handshake",
        "Behavioral / Practical Judgment": "messages-square",
    ]
}
