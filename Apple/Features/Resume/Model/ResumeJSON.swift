import Foundation

// The Resume Builder's data is the web's plain JSON (resume-builder/app/state.mjs works on plain
// objects): a library holds resumes, each a tree of sections, entries, details and bullets keyed by
// stable ids, and any field the app doesn't know yet (newer metadata, formatting runs, a document
// reference) must survive every save and backup. So the native store keeps the same JSON values,
// `AIReplies.JSONValue`, instead of typed structs that would drop unknown keys, and reads and edits
// them through the accessors and tree walks below, as state.mjs's `findNode` and `childCollection` do.

/// The web's JSON values (`JSON.parse`), shared with the AI replies.
typealias JSONValue = AIReplies.JSONValue

extension AIReplies.JSONValue {
    /// An object's field, nil for a missing key or a value that isn't an object. Setting a field on
    /// anything but an object does nothing; setting nil removes the key (`delete value[key]`).
    subscript(key: String) -> JSONValue? {
        get {
            guard case .object(let fields) = self else { return nil }
            return fields[key]
        }
        set {
            guard case .object(var fields) = self else { return }
            self = .null  // Drops the enum's reference, so the dictionary mutates in place.
            fields[key] = newValue
            self = .object(fields)
        }
    }

    var textValue: String? {
        if case .string(let text) = self { text } else { nil }
    }

    var flagValue: Bool? {
        if case .bool(let flag) = self { flag } else { nil }
    }

    /// A number with no fraction that fits a safe integer (`Number.isSafeInteger`).
    var integerValue: Int? {
        guard case .number(let number) = self, number.rounded() == number, abs(number) <= 9_007_199_254_740_991
        else { return nil }
        return Int(number)
    }

    var items: [JSONValue]? {
        if case .array(let items) = self { items } else { nil }
    }

    var fields: [String: JSONValue]? {
        if case .object(let fields) = self { fields } else { nil }
    }

    /// `value[key]` as text, "" when it isn't text (the web's `String(value ?? "")` for fields).
    func text(_ key: String) -> String { self[key]?.textValue ?? "" }

    /// `value.hidden === true`.
    var isHidden: Bool { self["hidden"]?.flagValue == true }

    var nodeID: String { text("id") }
    var nodeType: String { text("type") }

    /// The value as JSON text with sorted keys: state.mjs's `canonicalJson`, for comparing.
    var canonical: String {
        switch self {
        case .null: "null"
        case .bool(let flag): flag ? "true" : "false"
        case .number(let number): JSONValue.numberText(number)
        case .string(let text): JSONValue.quoted(text)
        case .array(let items): "[" + items.map(\.canonical).joined(separator: ",") + "]"
        case .object(let fields):
            "{" + fields.keys.sorted().map { "\(JSONValue.quoted($0)):\(fields[$0]!.canonical)" }.joined(separator: ",") + "}"
        }
    }

    /// `JSON.stringify` of a number: integers without a fraction.
    static func numberText(_ number: Double) -> String {
        if number.rounded() == number, abs(number) < 9e15 { return String(Int64(number)) }
        return String(number)
    }

    static func quoted(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    /// The value as the JSON the gateway and the web read, or nil when it holds a number JSON can't
    /// carry (NaN or infinity).
    func encoded() -> Data? {
        guard isFinite else { return nil }
        return canonical.data(using: .utf8)
    }

    /// No NaN or infinity anywhere (the web's `safeJson` numbers).
    var isFinite: Bool {
        switch self {
        case .number(let number): number.isFinite
        case .array(let items): items.allSatisfy(\.isFinite)
        case .object(let fields): fields.values.allSatisfy(\.isFinite)
        default: true
        }
    }

    static func decoded(_ data: Data) -> JSONValue? {
        try? JSONDecoder().decode(JSONValue.self, from: data)
    }
}

// MARK: - The resume tree

/// state.mjs's walks over a resume: its sections, then each node's `entries`, `details` and
/// `bullets`, in that order.
enum ResumeTree {
    static let childKeys = ["entries", "details", "bullets"]

    /// Where a node sits: its collection's owner (nil for a section) and its index there.
    struct Place: Equatable {
        let parentID: String?
        let key: String
        let index: Int
    }

    /// `findNode(resume, id)`: the node and its parent, or nil.
    static func find(_ resume: JSONValue, _ id: String) -> (node: JSONValue, parent: JSONValue?)? {
        func walk(_ nodes: [JSONValue], _ parent: JSONValue?) -> (JSONValue, JSONValue?)? {
            for node in nodes {
                if node.nodeID == id { return (node, parent) }
                for key in childKeys {
                    if let children = node[key]?.items, let found = walk(children, node) { return found }
                }
            }
            return nil
        }
        return walk(resume["sections"]?.items ?? [], nil)
    }

    static func node(_ resume: JSONValue, _ id: String) -> JSONValue? { find(resume, id)?.node }

    /// `childCollection(resume, id)` as a place: which list holds the node and where.
    static func place(_ resume: JSONValue, _ id: String) -> Place? {
        let sections = resume["sections"]?.items ?? []
        if let index = sections.firstIndex(where: { $0.nodeID == id }) {
            return Place(parentID: nil, key: "sections", index: index)
        }
        func walk(_ nodes: [JSONValue]) -> Place? {
            for parent in nodes {
                for key in childKeys {
                    guard let list = parent[key]?.items else { continue }
                    if let index = list.firstIndex(where: { $0.nodeID == id }) {
                        return Place(parentID: parent.nodeID, key: key, index: index)
                    }
                    if let found = walk(list) { return found }
                }
            }
            return nil
        }
        return walk(sections)
    }

    /// Every node, depth first, with its parent (resume_core.py `iter_nodes`).
    static func all(_ resume: JSONValue) -> [(node: JSONValue, parent: JSONValue?)] {
        var out: [(JSONValue, JSONValue?)] = []
        func walk(_ nodes: [JSONValue], _ parent: JSONValue?) {
            for node in nodes {
                out.append((node, parent))
                for key in childKeys { walk(node[key]?.items ?? [], node) }
            }
        }
        walk(resume["sections"]?.items ?? [], nil)
        return out
    }

    /// Changes the node with `id` in place. False when there's no such node.
    @discardableResult
    static func update(_ resume: inout JSONValue, _ id: String, _ change: (inout JSONValue) -> Void) -> Bool {
        func walk(_ nodes: inout [JSONValue]) -> Bool {
            for index in nodes.indices {
                if nodes[index].nodeID == id {
                    change(&nodes[index])
                    return true
                }
                for key in childKeys {
                    guard var children = nodes[index][key]?.items else { continue }
                    nodes[index][key] = .null
                    let found = walk(&children)
                    nodes[index][key] = .array(children)
                    if found { return true }
                }
            }
            return false
        }
        guard var sections = resume["sections"]?.items else { return false }
        resume["sections"] = .null
        let found = walk(&sections)
        resume["sections"] = .array(sections)
        return found
    }

    /// Changes the list that holds `place` (the sections, or a node's children) in place.
    @discardableResult
    static func updateList(_ resume: inout JSONValue, _ place: Place, _ change: (inout [JSONValue]) -> Void) -> Bool {
        guard let parentID = place.parentID else {
            guard var sections = resume["sections"]?.items else { return false }
            resume["sections"] = .null
            change(&sections)
            resume["sections"] = .array(sections)
            return true
        }
        return update(&resume, parentID) { parent in
            guard var list = parent[place.key]?.items else { return }
            parent[place.key] = .null
            change(&list)
            parent[place.key] = .array(list)
        }
    }

    /// state.mjs `editorItemHidden`: hidden itself, or a contact section whose entries are all hidden.
    static func editorHidden(_ node: JSONValue) -> Bool {
        if node.isHidden { return true }
        guard node.nodeType == "personal", let entries = node["entries"]?.items, !entries.isEmpty else { return false }
        return entries.allSatisfy(\.isHidden)
    }

    /// The resume's contact details: the first visible entry of its visible personal section.
    static func personal(_ resume: JSONValue) -> JSONValue? {
        resume["sections"]?.items?
            .first { !$0.isHidden && $0.nodeType == "personal" }?["entries"]?.items?
            .first { !$0.isHidden }
    }
}
