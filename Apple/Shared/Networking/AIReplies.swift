import Foundation

/// The gateway's AI reply contract (src/data/aiReplies.ts). The server's output schemas and the
/// app's reply checks share it: a reply that doesn't match its schema exactly (missing or extra
/// keys, a value outside its choices, the wrong number of marks) is unusable, and the caller takes
/// the web's offline path instead. Limits only reject unusable transport payloads.
///
/// Use: `APIClient.post` decodes the reply as `AIReplies.JSONValue`, validates it with
/// `validReply(schema, $0)`, and the route file decodes its typed reply with `decode(_:from:)`.
enum AIReplies {
    /// A plain-data reply schema. Objects require every listed key except the optional ones, and
    /// allow no others, as the web's `object(…)` builds them.
    indirect enum ReplySchema: Hashable, Sendable {
        /// A string, limited to `oneOf` when given (the web's `enum`).
        case text(oneOf: [String]?)
        case flag
        case list(ReplySchema, minItems: Int, maxItems: Int)
        case record([String: ReplySchema], optional: Set<String> = [])
    }

    /// Any JSON value, decoded as `JSON.parse` would see it.
    enum JSONValue: Codable, Hashable, Sendable {
        case null
        case bool(Bool)
        case number(Double)
        case string(String)
        case array([JSONValue])
        case object([String: JSONValue])

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                self = .null
            } else if let value = try? container.decode(Bool.self) {
                self = .bool(value)
            } else if let value = try? container.decode(Double.self) {
                self = .number(value)
            } else if let value = try? container.decode(String.self) {
                self = .string(value)
            } else if let value = try? container.decode([JSONValue].self) {
                self = .array(value)
            } else {
                self = .object(try container.decode([String: JSONValue].self))
            }
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .null: try container.encodeNil()
            case .bool(let value): try container.encode(value)
            case .number(let value): try container.encode(value)
            case .string(let value): try container.encode(value)
            case .array(let value): try container.encode(value)
            case .object(let value): try container.encode(value)
            }
        }
    }

    private static let string = ReplySchema.text(oneOf: nil)
    private static let boolean = ReplySchema.flag
    private static func choice(_ values: [String]) -> ReplySchema { .text(oneOf: values) }
    private static func array(_ items: ReplySchema) -> ReplySchema {
        .list(items, minItems: 0, maxItems: 200)
    }
    private static func object(_ properties: [String: ReplySchema], optional: Set<String> = []) -> ReplySchema {
        .record(properties, optional: optional)
    }
    private static func results(_ count: Int) -> ReplySchema {
        .list(choice(["hit", "partial", "missed"]), minItems: count, maxItems: count)
    }

    static func drillAttemptReply(_ fragmentable: Bool, _ count: Int) -> ReplySchema {
        object([
            "quality": choice(
                ["strong", "partial", "wrong", "non_answer"] + (fragmentable ? ["fragment"] : [])),
            "results": results(count),
            "notes": .list(string, minItems: count, maxItems: count),
            "fell_into_trap": boolean,
            "takeaway": string,
            "missed": array(string),
            // Asked for, but a reply without them still scores on content (no delivery cap) rather
            // than falling back to the rules.
            "delivery": choice(["pass", "fail"]),
            "delivery_note": string,
            "reply": string,
        ], optional: ["delivery", "delivery_note"])
    }

    static let drillExplainReply = object(["explanation": string])

    static let drillChatReply = object([
        "reply": string, "off_topic": boolean, "wants_retry": boolean,
    ])

    /// The app's view of a session reply. The model's own schema also marks whether the tutor had
    /// to explain each concept; the server caps that at shaky and drops the flag, so a reply that
    /// still carries it is rejected here, as on the web.
    static func sessionReply(_ ids: [String]) -> ReplySchema {
        object([
            "reply": string,
            "current": choice(ids + ["done"]),
            "updates": array(
                object([
                    "concept": choice(ids),
                    "status": choice(["understood", "shaky"]),
                ])),
        ])
    }

    static let interviewSummaryReply = object([
        "overall": string, "strengths": array(string), "improve": array(string),
    ])

    static func interviewFollowUpReply(_ count: Int) -> ReplySchema {
        object(["results": results(count), "takeaway": string, "reply": string])
    }

    static func interviewAnswerReply(_ count: Int) -> ReplySchema {
        object([
            "results": results(count),
            "takeaway": string,
            // Asked for, but a reply without it still scores on content, as in a drill.
            "delivery": choice(["pass", "fail"]),
            "follow_up": string,
            "reply": string,
        ], optional: ["delivery"])
    }

    static func coordinatorReply(_ roles: [String], _ topics: [String]) -> ReplySchema {
        func unchanged(_ values: [String]) -> ReplySchema { choice(values + ["unchanged"]) }
        return object([
            "role": unchanged(roles),
            "mix": unchanged(["full", "technical", "behavioral"]),
            "topics_changed": boolean,
            "topics": array(choice(topics)),
            "difficulty": unchanged(["standard", "advanced", "adaptive"]),
            "length": unchanged(["quick", "interview", "superday"]),
            "source": unchanged(["all", "needs-work", "starred", "not-tried"]),
            "all_of_list": boolean,
            "start": boolean,
            "reply": string,
            "note": string,
        ])
    }

    /// Whether `value` matches `schema` exactly. Strings are capped at 65,536 UTF-16 code units
    /// (JavaScript's `length`), arrays at 200 items unless the schema sets its own bounds.
    static func validReply(_ schema: ReplySchema, _ value: JSONValue) -> Bool {
        switch (schema, value) {
        case (.text(let oneOf), .string(let text)):
            return (oneOf?.contains(text) ?? true) && text.utf16.count <= 65_536
        case (.flag, .bool):
            return true
        case (.list(let items, let minItems, let maxItems), .array(let values)):
            return values.count <= maxItems && values.count >= minItems
                && values.allSatisfy { validReply(items, $0) }
        case (.record(let properties, let optional), .object(let record)):
            return properties.keys.allSatisfy { optional.contains($0) || record[$0] != nil }
                && record.allSatisfy { entry in
                    guard let property = properties[entry.key] else { return false }
                    return validReply(property, entry.value)
                }
        default:
            return false
        }
    }

    /// The typed reply from a value `validReply` accepted; nil if it doesn't decode as `type`.
    static func decode<T: Decodable>(_ type: T.Type, from value: JSONValue) -> T? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
