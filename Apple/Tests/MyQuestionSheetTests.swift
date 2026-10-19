import Foundation
import Testing
@testable import WSPPrep

/// The Add / Edit question form (src/components/questions/MyQuestionDialog.tsx) against the web
/// dialog's own outputs (Apple/scripts/goldens/myQuestion.json, written by
/// my-question.goldens.tsx, which pastes each case into the rendered dialog and presses Add
/// question): the key points as the field shows them, the errors under each field, the field
/// focused, and the record saved. Also the bullet editing steps of MyQuestions.test.tsx.
@MainActor
struct MyQuestionSheetTests {
    struct Golden: Decodable {
        struct Errors: Decodable {
            let q: String?
            let a: String?
            let points: String?
        }

        struct Saved: Decodable {
            let q: String
            let a: String
            let keyPoints: [String]
            let difficulty: String
            let topic: String?
            let number: String
        }

        struct Case: Decodable {
            let q: String
            let a: String
            let points: String
            let difficulty: String?
            let topic: String?
            let qValue: String
            let aLength: Int
            let lines: [String]
            let errors: Errors
            let focused: String?
            let saved: Saved?
        }

        struct Edit: Decodable {
            let title: String
            let points: String
            let submit: [String]
        }

        let chapters: [String]
        let cases: [Case]
        let edit: Edit
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/myQuestion.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func casesMatchTheWebDialog() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(catalog.chapters.map(\.name) == golden.chapters)
        for c in golden.cases {
            let model = MyQuestionModel()
            model.setQ(c.q)
            model.setA(c.a)
            model.setPoint(model.points[0].id, c.points)
            if let d = c.difficulty { model.difficulty = try #require(Difficulty(rawValue: d)) }
            if let t = c.topic { model.topic = t }
            #expect(model.q == c.qValue, "\(c.q.prefix(30))")
            #expect(model.a.utf16.count == c.aLength)
            #expect(model.points.map(\.text) == c.lines, "\(c.points)")
            #expect(MyQuestionForm.lines(c.points) == c.lines)

            let store = ProgressStore(fileURL: nil)
            let outcome = model.save(to: store, in: catalog)
            #expect(model.errors[.q] == c.errors.q)
            #expect(model.errors[.a] == c.errors.a)
            #expect(model.errors[.points] == c.errors.points, "\(c.points)")
            if let focused = c.focused {
                let key = try #require(MyQuestionForm.Key(rawValue: focused))
                #expect(outcome == .invalid(key))
                #expect(store.state.mine.isEmpty)
            }
            if let saved = c.saved {
                guard case .saved(let mine) = outcome else {
                    Issue.record("Not saved: \(c.points)")
                    continue
                }
                #expect(mine.q == saved.q)
                #expect(mine.a == saved.a)
                #expect(mine.keyPoints == saved.keyPoints)
                #expect(mine.difficulty.rawValue == saved.difficulty)
                #expect(mine.topic == saved.topic)
                #expect(mine.number == saved.number)
                #expect(store.state.mine[mine.id] == mine)
                #expect(!model.saving)
            }
        }
    }

    @Test func editShowsSavedPointsAndKeepsItsNumber() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        let store = ProgressStore(fileURL: nil)
        let mine = try store.saveMine(
            Progress.MineDraft(id: nil, q: "Edit me", a: "A", keyPoints: ["Dividends", "Cost of equity"], difficulty: .medium, topic: nil),
            in: catalog
        )
        #expect(MyQuestionForm.title(mine) == golden.edit.title)
        #expect(golden.edit.submit.contains(MyQuestionForm.submitLabel(mine)))
        #expect(MyQuestionForm.title(nil) == "Add a question")
        #expect(MyQuestionForm.submitLabel(nil) == "Add question")

        let model = MyQuestionModel(question: mine)
        #expect(model.points.map(\.text) == MyQuestionForm.lines(golden.edit.points))
        #expect(!model.changed)
        // MyQuestions.test.tsx: Enter, then pasted lines become points.
        let last = try #require(model.points.last)
        let fresh = try #require(model.setPoint(last.id, last.text + "\n"))
        model.setPoint(fresh, "- Payout ratio\n* ROE")
        #expect(model.points.map(\.text) == ["Dividends", "Cost of equity", "Payout ratio", "ROE"])
        model.setQ("Value a bank")
        #expect(model.changed)
        guard case .saved(let edited) = model.save(to: store, in: catalog) else {
            Issue.record("Edit not saved")
            return
        }
        #expect(edited.id == mine.id)
        #expect(edited.number == "MY-1")
        #expect(edited.at == mine.at)
        #expect(store.state.mine.count == 1)
        #expect(store.state.mine[mine.id]?.keyPoints == ["Dividends", "Cost of equity", "Payout ratio", "ROE"])
    }

    /// MyQuestions.test.tsx's `Dividends{Enter}{Backspace}{Enter}Cost of equity`.
    @Test func returnAndDeleteEditPoints() throws {
        let model = MyQuestionModel()
        let first = model.points[0].id
        // Typed, so Return comes as its own edit: "Dividends\n" put in at once is a paste, trimmed.
        model.setPoint(first, "Dividends")
        let second = try #require(model.setPoint(first, "Dividends\n"))
        #expect(model.points.map(\.text) == ["Dividends", ""])
        #expect(model.removePoint(second) == first)
        #expect(model.points.map(\.text) == ["Dividends"])
        // Delete on a point with text, or on the only field, doesn't remove it.
        #expect(model.removePoint(first) == nil)
        let third = try #require(model.setPoint(first, "Dividends\n"))
        model.setPoint(third, "Cost of equity")
        #expect(model.points.map(\.text) == ["Dividends", "Cost of equity"])

        // The first point, emptied and deleted, hands focus to the next.
        model.setPoint(first, "")
        #expect(model.removePoint(first) == third)

        // Leaving an empty point drops it; the last field stays for the placeholder.
        let added = model.addPoint(after: third)
        #expect(model.points.count == 2)
        model.leftPoint(added)
        #expect(model.points.map(\.text) == ["Cost of equity"])
        model.setPoint(third, "")
        model.leftPoint(third)
        #expect(model.points.count == 1)
        #expect(model.points[0].text.isEmpty)
    }

    /// Typing goes after the web's "• ", so only a pasted bullet goes: a typed dash stays and is
    /// saved, a space before a point doesn't. Leaving with only empty points shows the placeholder.
    @Test func typingKeepsDashesAndEmptyPointsReset() async throws {
        let catalog = try await ContentStore.shared.content()
        let model = MyQuestionModel()
        let first = model.points[0].id
        model.setPoint(first, " ")
        #expect(model.points[0].text == "")
        for typed in ["-", "-5", "-5%"] { model.setPoint(first, typed) }
        #expect(model.points[0].text == "-5%")
        // Return then a pasted line in the middle of a point.
        let second = try #require(model.setPoint(first, "-5%\n"))
        model.setPoint(second, "* ROE")
        #expect(model.points.map(\.text) == ["-5%", "ROE"])
        model.setQ("Q")
        model.setA("A")
        guard case .saved(let mine) = model.save(to: ProgressStore(fileURL: nil), in: catalog) else {
            Issue.record("Not saved")
            return
        }
        #expect(mine.keyPoints == ["-5%", "ROE"])

        // Return twice: three empty points. Leaving the key points leaves one empty field.
        let empty = MyQuestionModel()
        let next = try #require(empty.setPoint(empty.points[0].id, "\n"))
        let third = try #require(empty.setPoint(next, "\n"))
        #expect(empty.points.map(\.text) == ["", "", ""])
        empty.leftPoint(third)
        #expect(empty.points.count == 1)
        #expect(empty.points[0].text.isEmpty)
    }

    @Test func aSecondSaveAddsNothing() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let model = MyQuestionModel()
        model.setQ("Q")
        model.setA("A")
        guard case .saved = model.save(to: store, in: catalog) else {
            Issue.record("Not saved")
            return
        }
        #expect(model.save(to: store, in: catalog) == .busy)
        #expect(store.state.mine.count == 1)
    }

    @Test func editingAFieldClearsItsError() async throws {
        let catalog = try await ContentStore.shared.content()
        let model = MyQuestionModel()
        #expect(model.save(to: ProgressStore(fileURL: nil), in: catalog) == .invalid(.q))
        #expect(model.errors.count == 2)
        model.setQ("W")
        #expect(model.errors[.q] == nil)
        #expect(model.errors[.a] != nil)
        model.setA("A")
        #expect(model.errors.isEmpty)
    }

    @Test func clampKeepsWholeCharacters() {
        #expect(MyQuestionForm.clamp("abc", 5) == "abc")
        #expect(MyQuestionForm.clamp("abcdef", 3) == "abc")
        // An emoji is two UTF-16 units: one unit left over isn't half of one.
        #expect(MyQuestionForm.clamp("ab😀", 3) == "ab")
        #expect(MyQuestionForm.clamp("ab😀", 4) == "ab😀")
    }
}
