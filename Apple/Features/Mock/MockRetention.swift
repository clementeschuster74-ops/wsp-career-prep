import Observation

// The web keeps MockInterviews mounted in a hidden div (src/App.tsx:199-216) and remembers the
// mock page it last showed (MockInterviews.tsx:21-54), so leaving a mock (Back, the AI Coach tab,
// another destination) and coming back finds the same setup or interview (FEATURES M-09,
// ModeRetention.test.tsx). Natively those screens are destroyed when the Coach stack pops, so their
// models live here instead: one per window, owned by RootView beside the Router.
//
// The web's rules, kept:
// - The setup is keyed `${start}:${message}` (MockInterviews.tsx:40): the same key gets the same
//   setup (its thread, open card and draft); a new suggestion or message replaces it.
// - Showing an interview replaces the setup (the web shows one mock page at a time): Start, or
//   opening a mock from Jump back in, drops it.
// - An interview keeps its model while it shows and while away; a different interview replaces it,
//   and a finished one (Results) drops it.
// One addition, the reason this exists: a model still waiting on the interviewer is never replaced,
// so its reply lands on the one model the screen shows and a second answer can't run beside it.

/// A window's retained mock setup and interview models (see above). Nothing here is observed: the
/// screens observe the models themselves.
@MainActor @Observable final class MockRetention {
    /// The web's `${start}:${message}`.
    struct SetupKey: Hashable, Sendable {
        var start: String?
        var list: Mock.List? = nil
        var message: String?
    }

    @ObservationIgnored private var kept: (key: SetupKey, model: MockCoordinatorModel)?
    @ObservationIgnored private var runners: [String: InterviewRunnerModel] = [:]

    init() {}

    /// The setup for `key`, made once; showing it lets go of interviews that aren't waiting on a reply.
    func setup(for key: SetupKey, make: () -> MockCoordinatorModel) -> MockCoordinatorModel {
        runners = runners.filter { $0.value.working }
        if let kept, kept.key == key { return kept.model }
        let model = make()
        kept = (key, model)
        return model
    }

    /// The interview `id`'s model, made once. Only reads and adds, so a view body can call it.
    func runner(for id: String, make: () -> InterviewRunnerModel) -> InterviewRunnerModel {
        if let model = runners[id] { return model }
        let model = make()
        runners[id] = model
        return model
    }

    /// Interview `id` shows: the setup goes, and so does every other interview not waiting on a reply.
    func show(runner id: String) {
        kept = nil
        runners = runners.filter { $0.key == id || $0.value.working }
    }

    /// Interview `id` finished: its results show from the record, so its model goes.
    func finished(_ id: String) {
        runners[id] = nil
    }
}
