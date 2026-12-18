import XCTest
import SwiftUI
@testable import AppDNASDK

/// What happens as a thank-you leaves the screen, through the controller production presents
/// (`SurveyRenderer.makeController`) and the manager's own lifecycle. Synthetic content.
@MainActor
final class SurveyThankYouCloseTests: XCTestCase {
    private final class Host: NSObject, AppDNASurveyDelegate {
        var onCompleted: () -> Void = {}
        var log: (String) -> Void = { _ in }
        func onSurveyCompleted(surveyId: String, responses: [SurveyResponse]) { log("delegate:completed"); onCompleted() }
        func onSurveyDismissed(surveyId: String) { log("delegate:dismissed") }
    }

    private var log: [String] = []
    private let delegate = Host()
    private var manager: SurveyManager!
    private var window: UIWindow!
    private var root: UIViewController!

    override func setUp() {
        super.setUp()
        delegate.log = { [weak self] in self?.log.append($0) }
        AppDNA.surveys.setDelegate(delegate)
        root = UIViewController()
        window = SceneWindow.make(width: 393, height: 852)
        window.rootViewController = root
        window.makeKeyAndVisible()
        spin(0.2)
    }

    override func tearDown() {
        AppDNA.surveys.setDelegate(nil)
        window.isHidden = true
        manager = nil
        super.tearDown()
    }

    private func spin(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    private func makeManager(atSubmit: Bool = SurveyLifecycle.completedCallbackAtSubmit, action: String = "trigger_winback") -> SurveyManager {
        let cache = ConfigCache(ttl: 3600, suiteName: "ai.appdna.sdk.test.\(UUID().uuidString)")
        let rcm = RemoteConfigManager(firestorePath: "orgs/o/apps/a", configCache: cache, configTTL: 3600)
        let identity = IdentityManager(keychainStore: KeychainStore(service: "ai.appdna.sdk.test.\(UUID().uuidString)"))
        let tracker = EventTracker(identityManager: identity)
        tracker.eventSink = { [weak self] in self?.log.append($0.event_name) }
        let triggers = TriggerDispatcher(executor: { $0() })
        tracker.triggerSink = { triggers.record(event: $0, properties: $1) }
        triggers.attach { [weak self] surface, event, _ in if surface == .message { self?.log.append("message:\(event)") } }
        triggers.markConfigReady()
        for id in ["fx_a", "fx_b"] {
            rcm._applyIndexedItemForTesting(indexPath: "survey_index", id: id, data: [
                "name": id, "survey_type": "custom",
                "questions": [["id": "q1", "type": "nps", "text": "?"]],
                "appearance": ["presentation": "modal", "dismiss_allowed": true],
                "follow_up_actions": ["on_positive": ["action": action], "on_negative": ["action": action], "on_neutral": ["action": action]],
            ])
        }
        let m = SurveyManager(remoteConfigManager: rcm, eventTracker: tracker, holdTriggers: { triggers.holdForThankYou($0) },
                              completedCallbackAtSubmit: atSubmit)
        m.updateConfigs(rcm.getSurveyConfigs())
        m.presentForTesting = { _, _, _ in }
        manager = m
        return m
    }

    private let answers = [SurveyAnswer(question_id: "q1", answer: 8)]

    private func drive(atSubmit: Bool) throws -> (submitted: [String], closed: [String]) {
        let m = makeManager(atSubmit: atSubmit)
        m.present(surveyId: "fx_a")
        spin(0.1)
        log = []
        let lifecycle = try XCTUnwrap(m.lifecycleForTesting)
        lifecycle.submit(answers); spin(0.1)
        let submitted = log
        log = []
        lifecycle.close(); spin(0.1)
        return (submitted, log)
    }

    func testTheCallbackAtSubmit() throws {
        let r = try drive(atSubmit: true)
        XCTAssertEqual(r.submitted, ["survey_completed", "survey_followup_winback", "delegate:completed"])
        XCTAssertEqual(r.closed, ["message:survey_completed", "message:survey_followup_winback"])
    }

    func testTheCallbackAtClose() throws {
        let r = try drive(atSubmit: false)
        XCTAssertEqual(r.submitted, ["survey_completed", "survey_followup_winback"])
        XCTAssertEqual(r.closed, ["message:survey_completed", "message:survey_followup_winback", "delegate:completed"])
    }

    /// What ships: the answers at Submit, the host's callback once the survey is gone (a screen it presents stays up).
    func testTheShippedTiming() throws {
        let r = try drive(atSubmit: SurveyLifecycle.completedCallbackAtSubmit)
        XCTAssertTrue(r.submitted.contains("survey_completed"), "\(r.submitted)")
        XCTAssertFalse(r.submitted.contains("delegate:completed"), "not while the thank-you is up: \(r.submitted)")
        XCTAssertEqual(r.closed.filter { $0 == "delegate:completed" }.count, 1, "once, after it: \(r.closed)")
    }

    func testASurveyAskedForFromTheCallbackIsShownAfterTheFirst() throws {
        let m = makeManager()
        m.present(surveyId: "fx_a")
        let first = try XCTUnwrap(m.lifecycleForTesting)
        first.submit(answers)
        m.present(surveyId: "fx_b")
        spin(0.1)
        XCTAssertEqual(log.filter { $0 == "survey_shown" }.count, 1, "not over the thank-you: \(log)")
        first.close()
        spin(0.1)
        XCTAssertEqual(log.filter { $0 == "survey_shown" }.count, 2, "shown once it closed: \(log)")
    }

    // MARK: The presented controller

    /// Submitted, then the sheet goes away early (a swipe, the host): closed once, never a dismissal.
    func testASheetGoneDuringTheThankYouIsClosedOnce() throws {
        try PackageHostPresentation.skipWithoutAppScene(runsHostedAs: "SurveyThankYouCloseTests.testASheetGoneDuringTheThankYouIsClosedOnce")
        var out: [String] = []
        let lifecycle = SurveyLifecycle(onResult: { r in
            if case .completed = r { out.append("completed") } else { out.append("dismissed") }
        }, onClosed: { out.append("closed") })
        var controller: SurveyHostingController? = SurveyRenderer.makeController(config: try config(), lifecycle: lifecycle)
        root.present(try XCTUnwrap(controller), animated: false)
        spin(0.5)
        XCTAssertNotNil(root.presentedViewController, "control: presented")
        lifecycle.submit(answers)
        root.dismiss(animated: false)
        spin(0.5)
        XCTAssertEqual(out, ["completed", "closed"])
        controller = nil
        spin(0.3)
        XCTAssertEqual(out, ["completed", "closed"], "and its release reports nothing more")
    }

    /// Something presented over the thank-you stays: the survey waits for it, then leaves.
    func testTheSurveyDoesNotTakeDownWhatWasPresentedOverIt() throws {
        try PackageHostPresentation.skipWithoutAppScene(runsHostedAs: "SurveyThankYouCloseTests.testTheSurveyDoesNotTakeDownWhatWasPresentedOverIt")
        var out: [String] = []
        let lifecycle = SurveyLifecycle(onResult: { _ in }, onClosed: { out.append("closed") })
        let controller = SurveyRenderer.makeController(config: try config(), lifecycle: lifecycle)
        root.present(controller, animated: false)
        spin(0.5)
        lifecycle.submit(answers)
        let over = UIViewController()
        controller.present(over, animated: false)
        spin(0.5)
        XCTAssertTrue(controller.presentedViewController === over, "control: presented over the survey")
        controller.rootView.onThankYouDone?()
        spin(1.0)
        XCTAssertTrue(controller.presentedViewController === over, "it is still there")
        XCTAssertEqual(out, [])
        controller.dismiss(animated: false)
        XCTAssertTrue(wait(3) { out == ["closed"] }, "then the survey leaves: \(out)")
        XCTAssertNil(root.presentedViewController)
    }

    /// A swipe, or a tap outside, BEFORE Submit: dismissed once with the answered count, and the next survey can show.
    func testASheetGoneBeforeSubmitIsDismissedAndFreesTheNextSurvey() throws {
        try PackageHostPresentation.skipWithoutAppScene(runsHostedAs: "SurveyThankYouCloseTests.testASheetGoneBeforeSubmitIsDismissedAndFreesTheNextSurvey")
        let m = makeManager()
        m.present(surveyId: "fx_a")
        let lifecycle = try XCTUnwrap(m.lifecycleForTesting)
        let controller = SurveyRenderer.makeController(config: try config(), lifecycle: lifecycle)
        root.present(controller, animated: false)
        spin(0.8)
        let eight = A11yTree.read([controller.view]).first { $0.accessibilityLabel == "8" || ($0.accessibilityLabel ?? "").hasPrefix("8 ") }
        XCTAssertNotNil(eight, "\(A11yTree.read([controller.view]).compactMap(\.accessibilityLabel))")
        _ = eight?.accessibilityActivate()
        spin(0.3)
        XCTAssertEqual(lifecycle.answeredCount, 1)
        root.dismiss(animated: false)
        spin(0.5)
        XCTAssertEqual(log.filter { $0 == "survey_dismissed" }.count, 1, "\(log)")
        XCTAssertEqual(log.filter { $0 == "delegate:dismissed" }.count, 1, "\(log)")
        XCTAssertFalse(log.contains("survey_completed"))
        m.present(surveyId: "fx_b")
        XCTAssertEqual(log.filter { $0 == "survey_shown" }.count, 2, "the next survey shows: \(log)")
    }

    private func wait(_ timeout: TimeInterval, _ cond: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end { if cond() { return true }; spin(0.05) }
        return cond()
    }

    private func config() throws -> SurveyConfig {
        let json = #"{"id":"s","name":"s","survey_type":"nps","questions":[{"id":"q1","type":"nps","text":"How likely?"}],"appearance":{"presentation":"modal","dismiss_allowed":true}}"#
        return try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
    }
}
