import Testing
@testable import WSPPrep

/// Networking's start rows: the firms the student tracks in Applications (NetworkingStart.firmNames).
struct NetworkingStartTests {
    @Test func keepsTrackerOrderAndFirstSpelling() {
        let names = NetworkingStart.firmNames(["Goldman Sachs", "  evercore ", "goldman sachs", "Evercore", "Lazard"])
        #expect(names == ["Goldman Sachs", "evercore", "Lazard"])
    }

    @Test func leavesOutBlankNames() {
        #expect(NetworkingStart.firmNames(["", "   ", "Moelis"]) == ["Moelis"])
    }

    @Test func leavesOutFirmsTheCrmHas() {
        let names = NetworkingStart.firmNames(["Goldman Sachs", "Lazard", "Centerview"], without: [" lazard", "Blackstone"])
        #expect(names == ["Goldman Sachs", "Centerview"])
    }
}
