/// A callback kept in the environment or a focused value. It is compared by the identity of its
/// box, which its provider keeps in @State, so readers are not invalidated each time the
/// provider's body runs; the provider swaps the closure inside the box. The closure must not
/// capture the provider (`self`): the provider's state holds the box, so that is a cycle. Capture
/// bindings or the objects it needs.
@MainActor final class ActionBox<Input> {
    var run: @MainActor (Input) -> Void = { _ in }

    nonisolated init() {}
}

struct EnvAction<Input>: Equatable, Sendable {
    let box: ActionBox<Input>?

    /// A no-op, for an environment default: no box, so every default compares equal.
    nonisolated init() { box = nil }

    init(_ box: ActionBox<Input>) { self.box = box }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.box === rhs.box }

    @MainActor func callAsFunction(_ input: Input) { box?.run(input) }
}

extension EnvAction where Input == Void {
    @MainActor func callAsFunction() { box?.run(()) }
}
