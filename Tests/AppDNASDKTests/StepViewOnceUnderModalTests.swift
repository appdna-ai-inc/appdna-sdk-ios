import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A step is viewed ONCE, even when a paywall opens over it and closes again.
///
/// The flow host's container `onAppear` fires again when a full-screen modal it presented is dismissed. The step
/// under the modal was never left, but iOS re-ran the step's appear side effects and so reported
/// `onboarding_step_viewed` (and `onOnboardingStepChanged`) a second time. Android reports a view only when the step
/// index changes, so the two platforms counted the same walk differently and funnels on iOS were inflated.
///
/// This hosts the REAL `OnboardingFlowHost` in a key window and takes its view out of the window and back, which is
/// what a full-screen paywall does to it. The red control (the dedupe removed) proves the harness re-runs the container's
/// `onAppear`: the first test then sees the step twice.
@MainActor
final class StepViewOnceUnderModalTests: XCTestCase {
    private func flow() throws -> OnboardingFlowConfig {
        let json = #"""
        {"id":"f","name":"f","version":1,"settings":{},"steps":[
          {"id":"first","type":"content","content_blocks":[{"id":"h1","type":"heading","text":"First screen"}]},
          {"id":"second","type":"content","content_blocks":[{"id":"h2","type":"heading","text":"Second screen"}]}
        ]}
        """#
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    /// What a full-screen paywall does to the flow host underneath, without UIKit modal presentation (which a
    /// scene-less test window cannot perform): the host's view leaves the window while the paywall covers it, then
    /// comes back when it closes. SwiftUI sends the container `onDisappear`, then `onAppear` again.
    private func coverAndUncover(_ hosted: HostedStep) {
        let cover = UIViewController()
        hosted.window.rootViewController = cover
        hosted.spin(0.4)
        XCTAssertNil(hosted.host.view.window, "the flow host must leave the window while covered")
        hosted.window.rootViewController = hosted.host
        hosted.spin(0.8)
        XCTAssertNotNil(hosted.host.view.window, "the flow host must be back in the window")
    }

    func testAStepUnderAClosedModalIsNotViewedAgain() throws {
        var seen: [String] = []
        let hosted = HostedStep(AnyView(OnboardingFlowHost(
            flow: try flow(), delegate: nil, eventTracker: nil,
            onStepViewed: { id, _ in seen.append(id) },
            onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
        )))
        defer { hosted.close() }
        XCTAssertTrue(hosted.wait(4) { seen == ["first"] }, "the first step must be viewed once on presentation; saw \(seen)")

        coverAndUncover(hosted)

        XCTAssertEqual(seen, ["first"], "closing a modal over the step reported it as viewed again")
    }

    /// Control: the dedupe must not swallow genuine views. A new presentation still reports its first step.
    func testControlANewPresentationIsStillViewed() throws {
        var seen: [String] = []
        let hosted = HostedStep(AnyView(OnboardingFlowHost(
            flow: try flow(), delegate: nil, eventTracker: nil,
            onStepViewed: { id, _ in seen.append(id) },
            onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
        )))
        defer { hosted.close() }
        XCTAssertTrue(hosted.wait(4) { seen == ["first"] })
        coverAndUncover(hosted)
        XCTAssertEqual(seen, ["first"])
        // A second, separate flow host is a new presentation: its first step is a new view.
        let again = HostedStep(AnyView(OnboardingFlowHost(
            flow: try flow(), delegate: nil, eventTracker: nil,
            onStepViewed: { id, _ in seen.append(id) },
            onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
        )))
        defer { again.close() }
        XCTAssertTrue(again.wait(4) { seen == ["first", "first"] }, "a new presentation must report its first step; saw \(seen)")
    }
}
