import Foundation
import Testing
@testable import WSPPrep

/// AIReplies (src/data/aiReplies.ts) against the web code's outputs (wave1-aireplies.json): every
/// reply schema, read as the web's JSON Schema with its defaults spelled out, and `validReply` on a
/// valid reply and every way the generator breaks each part of it (missing, null, extra and
/// wrong-typed keys, values outside the choices, lists at and past their bounds, strings at and
/// past 65,536 code units).
struct AIRepliesGoldenTests {
    typealias JSON = AIReplies.JSONValue

    struct Golden: Decodable {
        struct Value: Decodable {
            /// Packed by the generator: `{text, count}` and `{repeat, count}` repeat a string or a
            /// value, `{list}`, `{object}` and `{value}` hold the rest.
            let value: JSON
            let ok: Bool
        }
        struct Schema: Decodable {
            let name: String
            let args: [JSON]
            let shape: JSON
            let values: [Value]
        }
        let schemas: [Schema]
    }

    static func unpack(_ packed: JSON) -> JSON {
        guard case .object(let o) = packed else { return packed }
        if case .string(let unit)? = o["text"], case .number(let n)? = o["count"] {
            return .string(String(repeating: unit, count: Int(n)))
        }
        if let item = o["repeat"], case .number(let n)? = o["count"] {
            return .array(Array(repeating: unpack(item), count: Int(n)))
        }
        if case .array(let items)? = o["list"] { return .array(items.map(unpack)) }
        if case .object(let fields)? = o["object"] { return .object(fields.mapValues(unpack)) }
        return o["value"] ?? .null
    }

    /// The Swift schema in the web's shape: `{type, enum?, minItems, maxItems, items}` for lists,
    /// `{type, properties, required (sorted)}` for objects.
    static func shape(_ schema: AIReplies.ReplySchema) -> JSON {
        switch schema {
        case .text(let oneOf):
            var o: [String: JSON] = ["type": .string("string")]
            if let oneOf { o["enum"] = .array(oneOf.map(JSON.string)) }
            return .object(o)
        case .flag:
            return .object(["type": .string("boolean")])
        case .list(let items, let minItems, let maxItems):
            return .object([
                "type": .string("array"), "minItems": .number(Double(minItems)),
                "maxItems": .number(Double(maxItems)), "items": shape(items),
            ])
        case .record(let properties, let optional):
            return .object([
                "type": .string("object"), "properties": .object(properties.mapValues(shape)),
                "required": .array(properties.keys.filter { !optional.contains($0) }.sorted().map(JSON.string)),
            ])
        }
    }

    static func strings(_ v: JSON) throws -> [String] {
        guard case .array(let items) = v else { throw CocoaError(.coderReadCorrupt) }
        return try items.map { item in
            guard case .string(let s) = item else { throw CocoaError(.coderReadCorrupt) }
            return s
        }
    }

    static func number(_ v: JSON) throws -> Int {
        guard case .number(let n) = v else { throw CocoaError(.coderReadCorrupt) }
        return Int(n)
    }

    /// The Swift schema the web built from these arguments.
    static func schema(_ name: String, _ args: [JSON]) throws -> AIReplies.ReplySchema {
        switch name {
        case "drillAttemptReply":
            guard case .bool(let fragmentable) = args[0] else { throw CocoaError(.coderReadCorrupt) }
            return AIReplies.drillAttemptReply(fragmentable, try number(args[1]))
        case "drillExplainReply": return AIReplies.drillExplainReply
        case "drillChatReply": return AIReplies.drillChatReply
        case "sessionReply": return AIReplies.sessionReply(try strings(args[0]))
        case "interviewSummaryReply": return AIReplies.interviewSummaryReply
        case "interviewFollowUpReply": return AIReplies.interviewFollowUpReply(try number(args[0]))
        case "interviewAnswerReply": return AIReplies.interviewAnswerReply(try number(args[0]))
        case "coordinatorReply": return AIReplies.coordinatorReply(try strings(args[0]), try strings(args[1]))
        default: throw CocoaError(.coderReadCorrupt)
        }
    }

    @Test func schemasAndChecksMatchTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "aireplies")
        #expect(golden.schemas.count == 11)
        for g in golden.schemas {
            let schema = try Self.schema(g.name, g.args)
            #expect(Self.shape(schema) == g.shape, "\(g.name) \(g.args)")
            #expect(g.values.count > 10)
            for (i, v) in g.values.enumerated() {
                #expect(AIReplies.validReply(schema, Self.unpack(v.value)) == v.ok, "\(g.name) \(g.args) value \(i)")
            }
        }
    }
}
