import Foundation
import Testing
@testable import WSPPrep

/// src/components/resume/ResumeBuilder.test.tsx, as far as it applies to the native Resume Builder:
/// the not-connected state's heading, local and hosted copy, and recovery links (`ResumeConnection`).
struct ResumeBuilderTests {
    private static let local = URL(string: "http://127.0.0.1:18990")!
    private static let hosted = URL(string: "https://career.example")!

    @Test func explainsTheLocalLauncherWithNoGatewayAddress() {
        #expect(ResumeConnection.heading(hosted: ResumeConnection.isHosted(nil)) == "Resume Builder is not connected")
        #expect(ResumeConnection.message(hosted: false, regularWidth: true, mac: true).contains("“Start WSP Workspace.command”"))
        #expect(ResumeConnection.recovery(gateway: nil) == nil)
    }

    @Test func localCopyOffTheMacPointsToTheGatewayNotTheLauncher() {
        for (regular, place) in [(false, "in Profile › Gateway"), (true, "under Gateway in the profile menu")] {
            let message = ResumeConnection.message(hosted: false, regularWidth: regular, mac: false)
            #expect(message == "Start the Wall Street Prep workspace on your computer and set its address \(place), then reconnect. Your saved resumes stay in that workspace.")
            #expect(!message.contains("WSP"))
        }
    }

    @Test func linksTheLocalWorkspaceOnTheSamePage() {
        let link = ResumeConnection.recovery(gateway: Self.local)
        #expect(link?.label == "Open the full local workspace")
        #expect(link?.url.absoluteString == "http://127.0.0.1:18990/WSP%20Interview%20Prep.html#/resume-builder")
        #expect(!ResumeConnection.isHosted(URL(string: "http://localhost:18990")))
        #expect(!ResumeConnection.isHosted(URL(string: "http://[::1]:18990")))
    }

    @Test func offersHostedRecoveryWithoutLocalLauncherInstructions() {
        #expect(ResumeConnection.isHosted(Self.hosted))
        let message = ResumeConnection.message(hosted: true, regularWidth: true, mac: true)
        #expect(!message.contains("Start WSP Workspace.command"))
        #expect(message.contains("saved work is unchanged"))
        #expect(ResumeConnection.heading(hosted: true) == "Resume Builder couldn’t finish opening")
        let link = ResumeConnection.recovery(gateway: Self.hosted)
        #expect(link?.label == "Open editor directly")
        #expect(link?.url.absoluteString == "https://career.example/resume-builder/")
    }
}
