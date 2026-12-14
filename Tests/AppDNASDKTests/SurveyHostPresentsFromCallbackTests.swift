import XCTest
import SwiftUI
@testable import AppDNASDK

/// What a host gets when it presents its OWN controller from `onSurveyCompleted`, with the survey presented (animated)
/// on its root through the controller production uses, and submitted through the shipping view.
///
/// THE LIMIT, asserted: the callback comes at Submit, while the thank-you is still up, so a host screen presented on the
/// host's own root before the thank-you has closed does not stay up. On top of the survey, or after the wait, it stays.
@MainActor
final class SurveyHostPresentsFromCallbackTests: XCTestCase {
    private final class Host: NSObject, AppDNASurveyDelegate {
        var completed: () -> Void = {}
        func onSurveyCompleted(surveyId: String, responses: [SurveyResponse]) { completed() }
    }
    private final class Child: UIViewController {
        var appeared = false
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); appeared = true }
    }
    private enum How: String, CaseIterable {
        case onRoot, onTopmost, onRootAfterHalfASecond, onRootAfterOneSecond, onRootAfterTheThankYou
        /// On top of the survey: its own closing waits until the host's screen has gone. Under it, on the root: only once the
        /// thank-you has closed (1.6 s, and the closing animation).
        var stays: Bool { self == .onTopmost || self == .onRootAfterTheThankYou }
    }

    private var window: UIWindow!
    private var root: UIViewController!
    private func spin(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    private func freshRoot() {
        root = UIViewController()
        window = SceneWindow.make(width: 393, height: 852)
        window.rootViewController = root
        window.makeKeyAndVisible()
        spin(0.3)
    }

    func testControlAnAnimatedPresentationAndDismissalComplete() throws {
        try PackageHostPresentation.skipWithoutAppScene(runsHostedAs: "SurveyHostPresentsFromCallbackTests.testControlAnAnimatedPresentationAndDismissalComplete")
        freshRoot()
        defer { window.isHidden = true }
        let child = Child()
        root.present(child, animated: true)
        let soon = child.appeared
        spin(1.5)
        XCTAssertTrue(child.appeared, "an animated presentation completes here")
        XCTAssertFalse(soon, "and takes time, as on a device")
        var done = false
        root.dismiss(animated: true) { done = true }
        XCTAssertNotNil(root.presentedViewController, "a dismissal takes time too")
        let during = Child()
        root.present(during, animated: true)
        spin(1.5)
        XCTAssertTrue(done)
        print("[host-presents] control: UIKit, presented on the root while a dismissal runs: appeared=\(during.appeared)")
    }

    /// The order the SDK had up to 1.0.94: the survey starts to close, and the host is called on the next turn.
    func testTheOldOrderKeptAHostScreenUp() throws {
        try PackageHostPresentation.skipWithoutAppScene(runsHostedAs: "SurveyHostPresentsFromCallbackTests.testTheOldOrderKeptAHostScreenUp")
        freshRoot()
        defer { root.dismiss(animated: false); window.isHidden = true }
        let survey = UIViewController(); survey.modalPresentationStyle = .pageSheet
        root.present(survey, animated: true); spin(1.5)
        XCTAssertTrue(root.presentedViewController === survey, "control: presented")
        let child = Child()
        root.dismiss(animated: true)
        DispatchQueue.main.async { self.root.present(child, animated: true) }
        spin(4)
        let up = child.presentingViewController != nil && child.viewIfLoaded?.window != nil
        print("[host-presents] old order: appeared=\(child.appeared) stillUp=\(up)")
        XCTAssertTrue(up)
    }

    func testAHostScreenStaysOnTopOfTheSurveyOrAfterIt() throws {
        try PackageHostPresentation.skipWithoutAppScene(runsHostedAs: "SurveyHostPresentsFromCallbackTests.testAHostScreenStaysOnTopOfTheSurveyOrAfterIt")
        for how in How.allCases { XCTAssertEqual(try hostScreenStays(how, callbackAtSubmit: true), how.stays, how.rawValue) }
    }

    /// With the callback moved to the close (`completedCallbackAtSubmit: false`), no wait is needed.
    func testWithTheCallbackAtTheCloseAHostScreenStays() throws {
        try PackageHostPresentation.skipWithoutAppScene(runsHostedAs: "SurveyHostPresentsFromCallbackTests.testWithTheCallbackAtTheCloseAHostScreenStays")
        XCTAssertTrue(try hostScreenStays(.onRoot, callbackAtSubmit: false))
    }

    private func hostScreenStays(_ how: How, callbackAtSubmit: Bool) throws -> Bool {
        freshRoot()
        let host = Host()
        AppDNA.surveys.setDelegate(host)
        let cache = ConfigCache(ttl: 3600, suiteName: "ai.appdna.sdk.test.\(UUID().uuidString)")
        let rcm = RemoteConfigManager(firestorePath: "orgs/o/apps/a", configCache: cache, configTTL: 3600)
        let tracker = EventTracker(identityManager: IdentityManager(keychainStore: KeychainStore(service: "ai.appdna.sdk.test.\(UUID().uuidString)")))
        rcm._applyIndexedItemForTesting(indexPath: "survey_index", id: "fx", data: [
            "name": "fx", "survey_type": "custom",
            "questions": [["id": "q1", "type": "single_choice", "text": "Which part?", "required": true,
                           "choice_config": ["options": [["id": "a", "label": "Option A"], ["id": "b", "label": "Option B"]]]]],
            "appearance": ["presentation": "modal", "dismiss_allowed": true],
        ])
        let manager = SurveyManager(remoteConfigManager: rcm, eventTracker: tracker, completedCallbackAtSubmit: callbackAtSubmit)
        manager.updateConfigs(rcm.getSurveyConfigs())
        var survey: UIViewController?
        manager.presentForTesting = { [unowned self, unowned manager] config, onAnswered, _ in
            guard let lifecycle = manager.lifecycleForTesting else { return XCTFail("no lifecycle") }
            let c = SurveyRenderer.makeController(config: config, onQuestionAnswered: onAnswered, lifecycle: lifecycle)
            survey = c
            self.root.present(c, animated: true)
        }
        let child = Child()
        let t0 = Date()
        var calledAt: TimeInterval = -1
        var state = ""
        host.completed = { [unowned self] in
            calledAt = Date().timeIntervalSince(t0)
            state = "surveyPresented=\(self.root.presentedViewController === survey) beingDismissed=\(survey?.isBeingDismissed ?? false)"
            switch how {
            case .onRoot: self.root.present(child, animated: true)
            case .onTopmost:
                var top: UIViewController = self.root
                while let p = top.presentedViewController { top = p }
                top.present(child, animated: true)
            case .onRootAfterHalfASecond: DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.root.present(child, animated: true) }
            case .onRootAfterOneSecond: DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.root.present(child, animated: true) }
            case .onRootAfterTheThankYou: DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { self.root.present(child, animated: true) }
            }
        }
        manager.present(surveyId: "fx")
        spin(1.5)
        let shown = try XCTUnwrap(survey)
        XCTAssertNotNil(shown.presentingViewController, "control: the survey is presented")
        func tap(_ label: String) {
            let e = A11yTree.read([shown.view]).first { $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button) }
            XCTAssertNotNil(e, "\(label)")
            _ = e?.accessibilityActivate()
            spin(0.2)
        }
        tap("Option A")
        let submitAt = Date().timeIntervalSince(t0)
        tap("Submit")
        spin(5)
        let up = child.presentingViewController != nil && child.viewIfLoaded?.window != nil
        print("[host-presents] \(how.rawValue) atSubmit=\(callbackAtSubmit): called \(String(format: "%.2f", calledAt - submitAt))s after Submit, \(state); "
            + "child appeared=\(child.appeared) stillUp=\(up) surveyGone=\(shown.presentingViewController == nil)")
        XCTAssertGreaterThanOrEqual(calledAt, 0, "control: the host was called")
        AppDNA.surveys.setDelegate(nil)
        root.dismiss(animated: false)
        spin(0.5)
        window.isHidden = true
        return up
    }
}
