import Foundation
import Testing
@testable import WSPPrep

/// Sessions (src/data/sessions.ts) and Curriculum (src/data/curriculum.ts) against the web code's
/// outputs on the bundled curriculum (wave1-sessions.json, wave1-curriculum.json): searches built
/// from lesson and section titles, every lesson, edge topics and every role. Message and custom
/// session ids come from launch-wide counters, so only their texts are compared.
struct SessionsGoldenTests {
    struct Golden: Decodable {
        struct Match: Decodable {
            let query: String
            let ids: [String]
        }
        struct Find: Decodable {
            struct Found: Decodable {
                let chapter: String
                let section: String
            }
            let id: String
            let found: Found?
        }
        struct Title: Decodable {
            let topic: String
            let title: String
        }
        struct Custom: Decodable {
            let topic: String
            let title: String
            let trimmed: String
            let plan: Sessions.SessionPlan
            /// [from, text].
            let messages: [[String]]
        }
        /// The web's scripted opening messages are in the file too, but not ported: a lesson opens
        /// with no scripted lines (owner decision 28).
        struct Open: Decodable {
            let lessonId: String
            let title: String
        }
        let matchingLessons: [Match]
        let findLesson: [Find]
        let titleFromTopic: [Title]
        let customSessions: [Custom]
        let openLesson: [Open]
        let coachReply: [String]
    }

    static func texts(_ messages: [Sessions.Message]) -> [[String]] {
        messages.map { [$0.from.rawValue, $0.text] }
    }

    @Test func searchAndLookupMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "sessions")
        #expect(golden.matchingLessons.count > 30)
        for m in golden.matchingLessons {
            #expect(Sessions.matchingLessons(m.query, in: catalog).map(\.id) == m.ids, "\(m.query.debugDescription)")
        }
        #expect(golden.findLesson.count > 100)
        for f in golden.findLesson {
            let found = Sessions.findLesson(f.id, in: catalog)
            #expect(found?.chapter == f.found?.chapter && found?.section.id == f.found?.section, "\(f.id)")
        }
    }

    @Test func titlesMatchTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "sessions")
        for t in golden.titleFromTopic {
            #expect(Wave1Goldens.same(Sessions.titleFromTopic(t.topic), t.title), "\(t.topic.debugDescription)")
        }
    }

    @Test func customSessionsOpenAsOnTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "sessions")
        for c in golden.customSessions {
            let session = Sessions.newCustomSession(c.topic, "Accounting")
            #expect(Wave1Goldens.same(session.title, c.title), "\(c.topic.debugDescription)")
            #expect(Wave1Goldens.same(session.topic, c.trimmed), "\(c.topic.debugDescription)")
            let opened = Sessions.openSession(.custom(session: session, fresh: true), in: catalog)
            #expect(opened.plan == c.plan, "\(c.topic.debugDescription)")
            #expect(Self.texts(opened.messages) == c.messages)
        }
    }

    @Test func lessonsOpenWithTheWebTitlesAndNoScriptedLines() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "sessions")
        #expect(golden.openLesson.count > 20)
        for o in golden.openLesson {
            let opened = Sessions.openSession(.lesson(lessonId: o.lessonId), in: catalog)
            #expect(opened.title == o.title, "\(o.lessonId)")
            #expect(opened.messages.isEmpty, "\(o.lessonId)")
            #expect(opened.plan == nil)
        }
        // Still the drill's in-place study fallback (DrillPanel)
        #expect((0..<golden.coachReply.count).map(Sessions.coachReply) == golden.coachReply)
    }
}

struct CurriculumGoldenTests {
    struct Golden: Decodable {
        struct Topic: Decodable {
            let name: String
            let short: String
            let sections: [String]
        }
        struct Role: Decodable {
            let role: String
            let order: [String]
            /// One per topic, in `chapters` order.
            let priorities: [Priority]
        }
        let chapters: [Topic]
        let roles: [Role]
    }

    @Test func topicsRolesAndPrioritiesMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "curriculum")
        #expect(catalog.chapters.map(\.name) == golden.chapters.map(\.name))
        for topic in golden.chapters {
            #expect(Curriculum.short(topic.name, in: catalog) == topic.short)
            #expect(Curriculum.sections(topic.name, in: catalog).map(\.id) == topic.sections, "\(topic.name)")
        }
        #expect(Curriculum.ROLES == golden.roles.map(\.role))
        for r in golden.roles {
            #expect(Curriculum.chaptersFor(r.role, in: catalog) == r.order, "\(r.role)")
            #expect(golden.chapters.map { Curriculum.priorityFor(r.role, $0.name, in: catalog) } == r.priorities.map(Optional.some), "\(r.role)")
        }
    }
}
