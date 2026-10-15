import SwiftUI

/// src/lib/router.ts, natively. On the web the URL is the source of truth: reload, Back/Forward
/// and shared links all land in the same place. Here `Router` (Navigation.swift) holds where the
/// student is, and this file gives it the web router's three jobs:
/// - reading an incoming link the way the web reads its address, `#/path` links included (SH-37),
///   so `Routes` can map it onto a destination and screen;
/// - saving each window's place and bringing it back on relaunch (SH-35);
/// - a one-time payload that rides on a pushed screen, the web's history-entry `state` (SH-38).
enum DeepLinks {
    /// Where an address with no route in it lands (the web's file mode with an empty hash).
    static let home = "/progress"

    /// A link's route: the web's `{ path, params }` from `useLocation`.
    struct Location: Hashable, Sendable {
        struct Param: Hashable, Sendable {
            var name: String
            var value: String
        }

        /// The web's `pathname`: always starts with "/", percent-encoding kept as written (the
        /// web's `subpath` decodes the part it reads).
        var path: String
        /// The query's pairs in order, decoded as `URLSearchParams` decodes them.
        var params: [Param]

        /// Reads an in-app address like "/questions/ACC-1?topic=accounting", as
        /// `new URL(href, 'https://local.invalid')` does: a fragment is dropped, a missing leading
        /// slash is added.
        init(_ href: String) {
            let address = href.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map { String($0) } ?? ""
            let parts = address.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            let path = parts.first.map { String($0) } ?? ""
            self.path = path.hasPrefix("/") ? path : "/" + path
            params = parts.count > 1 ? Self.decode(String(parts[1])) : []
        }

        /// `params.get(name)`: the first value, nil when the name is absent.
        func get(_ name: String) -> String? {
            params.first { $0.name == name }?.value
        }

        /// `params.has(name)`: true for a bare `?plan` too.
        func has(_ name: String) -> Bool {
            params.contains { $0.name == name }
        }

        /// application/x-www-form-urlencoded, as `URLSearchParams` parses it: "&"-separated, "+"
        /// is a space, percent escapes decode, a malformed escape stays as written.
        private static func decode(_ query: String) -> [Param] {
            query.split(separator: "&").map { pair in
                let halves = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                return Param(name: text(halves[0]), value: halves.count > 1 ? text(halves[1]) : "")
            }
        }

        /// One name or value: "+" is a space, then each valid `%XX` becomes its byte on its own and
        /// anything else stays as written (`a%2Fb%zz` is `a/b%zz`), and the bytes read as UTF-8 with
        /// U+FFFD for a broken sequence, as the URL standard's percent-decode does.
        private static func text(_ raw: Substring) -> String {
            let units = Array(raw.utf8)
            var bytes: [UInt8] = []
            bytes.reserveCapacity(units.count)
            var i = 0
            while i < units.count {
                if units[i] == UInt8(ascii: "%"), i + 2 < units.count,
                   let high = hexValue(units[i + 1]), let low = hexValue(units[i + 2]) {
                    bytes.append(high << 4 | low)
                    i += 3
                } else {
                    bytes.append(units[i] == UInt8(ascii: "+") ? UInt8(ascii: " ") : units[i])
                    i += 1
                }
            }
            return String(decoding: bytes, as: UTF8.self)
        }

        private static func hexValue(_ unit: UInt8) -> UInt8? {
            switch unit {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): unit - UInt8(ascii: "0")
            case UInt8(ascii: "A")...UInt8(ascii: "F"): unit - UInt8(ascii: "A") + 10
            case UInt8(ascii: "a")...UInt8(ascii: "f"): unit - UInt8(ascii: "a") + 10
            default: nil
            }
        }
    }

    /// The route an opened link names. A web address keeps its path and query; a `#/path` link
    /// (the single-file build's form, SH-37) uses its hash; a `file:` link with no hash is Progress,
    /// as on the web; a custom-scheme link (`scheme://questions/ACC-1`) reads its host as the first
    /// path segment.
    static func location(from url: URL) -> Location {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return Location(home) }
        let scheme = parts.scheme?.lowercased()
        let hash = parts.percentEncodedFragment ?? ""
        if hash.hasPrefix("/") || (scheme == "file" && !hash.isEmpty) { return Location(hash) }
        if scheme == "file" { return Location(home) }
        let query = parts.percentEncodedQuery.map { "?" + $0 } ?? ""
        let host = scheme == "http" || scheme == "https" ? "" : (parts.encodedHost ?? "")
        let path = host.isEmpty ? parts.percentEncodedPath : "/" + host + parts.percentEncodedPath
        return Location(path + query)
    }

    /// One window's place, as saved between launches: the destination, each destination's
    /// screens and the Question Bank's list state.
    struct Place: Codable, Hashable, Sendable {
        var page: Page
        var paths: [Page: [Route]]
        var questionView: QuestionView

        /// The router's place, as each top screen shows it now (`Router.replaceInPlace`). A running
        /// drill isn't kept: coming back reopens the question, not its drill (lastPlace.ts drops
        /// `drill` the same way).
        @MainActor init(_ router: Router) {
            page = router.page
            paths = router.shownPaths.mapValues { $0.map(\.withoutDrill) }
            questionView = router.questionView
        }

        /// A saved place; nil when there is none or it's from a build whose routes no longer
        /// decode, so the window starts on Progress, as an unknown address does on the web.
        init?(_ data: Data?) {
            guard let data, let place = try? JSONDecoder().decode(Place.self, from: data) else { return nil }
            self = place
        }

        var data: Data? { try? JSONEncoder().encode(self) }

        @MainActor func apply(to router: Router) {
            router.page = page
            router.paths = paths
            router.questionView = questionView
        }
    }
}

private extension Route {
    var withoutDrill: Route {
        if case .question(let number, let list, true) = self { return .question(number: number, list: list) }
        return self
    }
}

// MARK: - History-entry state (SH-38)

extension Router {
    /// `navigate(to, { state })`: shows `route` with a payload its screen reads once with
    /// `takeState(_:for:)`, such as a study session's first message, files and attached question,
    /// or the voice flag (coachMode.ts `openStudy`, `openMockSetup`). Unlike a plain `open`, it
    /// always pushes, as the web always navigates when there is state.
    func open(_ route: Route, state: any Sendable) {
        entryStates[route] = state
        push(route)
    }

    /// `navigate(to, { replace: true, state })`.
    func replace(with route: Route, state: any Sendable) {
        entryStates[route] = state
        replaceTop(with: route)
    }

    /// The payload `route` was opened with, handed over once: a second call returns nil. A payload
    /// of another type is left in place.
    func takeState<T>(_ type: T.Type, for route: Route) -> T? {
        guard let state = entryStates[route] as? T else { return nil }
        entryStates[route] = nil
        return state
    }

    /// Drops payloads whose screen is no longer on any stack, so a later visit to the same screen
    /// can't pick up a message the student didn't send this time.
    func dropStaleStates() {
        let shown = Set(paths.values.joined())
        entryStates = entryStates.filter { shown.contains($0.key) }
    }
}

// MARK: - Restoration (SH-35)

extension View {
    /// Keeps the window's place (destination, screens, Question Bank list state) in scene storage
    /// and restores it when the window comes back. Apply once, at the root of each window, below
    /// `.environment(router)`.
    func restoresNavigation() -> some View {
        modifier(NavigationRestoration())
    }
}

private struct NavigationRestoration: ViewModifier {
    @Environment(Router.self) private var router
    @SceneStorage("navigation") private var saved: Data?
    @State private var restored = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !restored else { return }
                restored = true
                // Only a window that hasn't moved yet. A link that opened it waits on the router
                // (`pendingLink`) and is applied over the restored place by AppShell, so it wins.
                guard router.page == .progress, router.paths.values.allSatisfy(\.isEmpty) else { return }
                DeepLinks.Place(saved)?.apply(to: router)
            }
            .onChange(of: DeepLinks.Place(router)) { _, place in
                saved = place.data
                router.dropStaleStates()
            }
    }
}
