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
/// This hosts the REAL `OnboardingFlowHost` in a key window and presents a REAL full-screen modal over it, the way
/// `PaywallManager` presents a full-screen paywall, then dismisses it.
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

    private func presentAndDismissModal(over hosted: HostedStep) {
        let modal = UIViewController()
        modal.view.backgroundColor = .white
        modal.modalPresentationStyle = .fullScreen
        var presented = false
        hosted.host.present(modal, animated: false) { presented = true }
        XCTAssertTrue(hosted.wait(4) { presented }, "the modal did not present")
        hosted.spin(0.4)
        var dismissed = false
        modal.dismiss(animated: false) { dismissed = true }
        XCTAssertTrue(hosted.wait(4) { dismissed }, "the modal did not dismiss")
        hosted.spin(0.6)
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

        presentAndDismissModal(over: hosted)

        XCTAssertEqual(seen, ["first"], "closing a modal over the step reported it as viewed again")
    }

    /// Control: the harness really does see the container re-appear. Without a modal, nothing more is reported,
    /// and a second modal cycle still reports nothing. If the modal never covered the host, the test above would pass
    /// for the wrong reason, so this asserts the host was actually covered.
    func testControlTheModalReallyCoversTheHost() throws {
        var seen: [String] = []
        let hosted = HostedStep(AnyView(OnboardingFlowHost(
            flow: try flow(), delegate: nil, eventTracker: nil,
            onStepViewed: { id, _ in seen.append(id) },
            onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
        )))
        defer { hosted.close() }
        XCTAssertTrue(hosted.wait(4) { seen == ["first"] })
        let modal = UIViewController()
        modal.modalPresentationStyle = .fullScreen
        var presented = false
        hosted.host.present(modal, animated: false) { presented = true }
        XCTAssertTrue(hosted.wait(4) { presented })
        XCTAssertTrue(hosted.host.presentedViewController === modal, "the modal must cover the flow host")
        XCTAssertNil(hosted.host.view.window, "a full-screen modal removes the covered host from the window")
        modal.dismiss(animated: false)
        hosted.spin(0.6)
        XCTAssertNotNil(hosted.host.view.window, "the host is back in the window, so its views re-appeared")
        XCTAssertEqual(seen, ["first"])
    }
}
