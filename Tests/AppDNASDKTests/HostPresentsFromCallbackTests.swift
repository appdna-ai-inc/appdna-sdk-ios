import XCTest
import UIKit
@testable import AppDNASDK

/*
 A host that presents a screen of its own from `onMessageAction` or `onOnboardingCompleted` keeps it: both callbacks
 come once the SDK's screen is gone, so the host presents over its own screen. In a REAL key window, with UIKit's
 real present / dismiss.

 - message: the REAL `MessageManager` over a real presenter (only the scene lookup is pointed at this window), its CTA
   tapped through the renderer's own `onCTATap`; the delegate presents a host screen from the top of the window.
 - onboarding: the REAL `OnboardingFlowManager.afterDismissal` the completion waits on, over a presented flow screen.

 RED before: both callbacks ran while the SDK's screen was up, so the host presented ON it and the SDK's dismissal
 (on the screen underneath) took the host's screen down with it. NEGATIVE CONTROL (same harness, `testTheOldOrderLoses…`):
 telling the host first and dismissing after, the old order, loses the host's screen, so the harness can see a loss.
*/
@MainActor
final class HostPresentsFromCallbackTests: XCTestCase {
    final class HostScreen: UIViewController {}

    private var window: UIWindow!
    private var root: UIViewController!

    // SYNCHRONOUS on purpose: an async test runs inside a main-queue job, and a nested run loop cannot drain the main
    // queue from there, so the message's present hop and UIKit's dismissal completions never ran (first iOS hold).
    override func setUpWithError() throws {
        root = UIViewController()
        window = SceneWindow.make(width: 393, height: 852)
        window.rootViewController = root
        window.makeKeyAndVisible()
        // A window with no scene (the package test host has none) runs no transition animation, so an ANIMATED present
        // or dismiss never completes and its completion never runs: the SDK's `dismiss(animated: true, completion:)`
        // then never told the delegate (green hold 4ab4702301: actions 0, completions 0). With animations off UIKit
        // completes them at once, as `ConfigMessageBackgroundLaunchTests` does. The ORDER under test is unchanged.
        UIView.setAnimationsEnabled(false)
        spin(0.3)
        // CONTROL: can this host complete a UIKit present / dismiss at all? The package test host has no connected scene,
        // and on the integration hold even the negative control's plain dismiss never completed, so every assertion below
        // would only measure the harness. `ConfigMessageBackgroundLaunchTests` skips on the same control. Where it cannot,
        // the order is proven by the fixture `host_callbacks_after_surface_closed` (the SDK's real completion path, red on
        // the old order), and this class runs inside the host app, which has a scene. A skip here is not a pass.
        var presented = false, dismissed = false
        root.present(UIViewController(), animated: false) { presented = true }
        spin(0.3)
        root.dismiss(animated: false) { dismissed = true }
        spin(0.5)
        harnessCompletesPresentAndDismiss = presented && dismissed && root.presentedViewController == nil
    }

    private var harnessCompletesPresentAndDismiss = false
    private func requireHarness() throws {
        try XCTSkipUnless(harnessCompletesPresentAndDismiss,
            "this host has no scene, so it cannot complete a UIKit present/dismiss. The same tests run inside the host app (HostApp, AppDNAHostTests); "
            + "here only the order is checked, by the fixture host_callbacks_after_surface_closed")
    }

    override func tearDownWithError() throws { window.isHidden = true; window = nil; UIView.setAnimationsEnabled(true) }

    private func spin(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    private func top() -> UIViewController { var t: UIViewController = root; while let p = t.presentedViewController { t = p }; return t }
    private func waitFor(_ cond: () -> Bool, _ timeout: TimeInterval = 5) { let end = Date().addingTimeInterval(timeout); while !cond() && Date() < end { spin(0.05) } }
    private func hostScreenIsUp() -> Bool { var t: UIViewController? = root; while let c = t { if c is HostScreen { return true }; t = c.presentedViewController }; return false }

    final class PresentingDelegate: AppDNAInAppMessageDelegate, AppDNAOnboardingDelegate {
        let present: () -> Void
        var actions = 0, completions = 0
        init(present: @escaping () -> Void) { self.present = present }
        func onMessageShown(messageId: String, trigger: String) {}
        func onMessageAction(messageId: String, action: String, data: [String: Any]?) { actions += 1; present() }
        func onMessageDismissed(messageId: String) {}
        func shouldShowMessage(messageId: String) -> Bool { true }
        func onOnboardingStarted(flowId: String) {}
        func onOnboardingStepChanged(flowId: String, stepId: String, stepIndex: Int, totalSteps: Int) {}
        func onOnboardingCompleted(flowId: String, responses: [String: Any]) { completions += 1; present() }
        func onOnboardingDismissed(flowId: String, atStep: Int) {}
    }

    func testAHostScreenPresentedFromOnMessageActionStaysUp() throws {
        try requireHarness()
        let id = "fx_cb_present_msg"
        UserDefaults.standard.removeObject(forKey: "ai.appdna.sdk.msg_freq.\(id).shown")
        UserDefaults.standard.removeObject(forKey: "ai.appdna.sdk.msg_freq.\(id).count")
        let remote = RemoteConfigManager(firestorePath: nil, configCache: ConfigCache(ttl: 3600, suiteName: "cb.\(UUID().uuidString)"), configTTL: 3600)
        remote._parseMessageDocForTesting(id: id, data: [
            "message_type": "modal",
            "content": ["title": "Hello", "body": "Body", "cta_text": "OK", "cta_action": ["type": "dismiss"]],
            "trigger_rules": ["event": "fx_cb_present", "frequency": "every_time"],
        ])
        let live = MessageSurface.live
        let manager = MessageManager(
            remoteConfigManager: remote, eventTracker: EventTracker(identityManager: IdentityManager(keychainStore: KeychainStore(service: "ai.appdna.sdk.test.\(UUID().uuidString)"))),
            surface: MessageSurface(host: { [unowned self] in self.top() }, show: live.show, close: live.close, observeActivation: { _ in {} })
        )
        let d = PresentingDelegate { [unowned self] in self.top().present(HostScreen(), animated: false) }
        let previous = AppDNA.inAppMessages.delegate
        AppDNA.inAppMessages.delegate = d
        defer { AppDNA.inAppMessages.delegate = previous }
        manager.onEvent(eventName: "fx_cb_present", properties: nil)
        waitFor { self.root.presentedViewController != nil }
        XCTAssertNotNil(root.presentedViewController, "control: the message is on screen")
        manager.tapCTAOnScreenForTesting()
        waitFor { d.actions > 0 && self.hostScreenIsUp() }
        spin(1.0)
        XCTAssertEqual(d.actions, 1)
        XCTAssertTrue(hostScreenIsUp(), "the host's screen presented from onMessageAction is still up")
        XCTAssertTrue(root.presentedViewController is HostScreen, "it sits right on the host's screen, the message gone: \(String(describing: root.presentedViewController))")
    }

    func testAHostScreenPresentedFromOnOnboardingCompletedStaysUp() throws {
        try requireHarness()
        root.present(UIViewController(), animated: false)   // the flow's screen
        spin(0.3)
        let d = PresentingDelegate { [unowned self] in self.top().present(HostScreen(), animated: false) }
        OnboardingCompletion.complete(flowId: "f", totalSteps: 1, durationMs: 0, responses: [:], track: { _, _ in },
                                      delegate: d, afterClose: OnboardingFlowManager.afterDismissal(of: root))
        waitFor { d.completions > 0 && self.hostScreenIsUp() }
        spin(1.0)
        XCTAssertEqual(d.completions, 1)
        XCTAssertTrue(root.presentedViewController is HostScreen, "the host's screen presented from onOnboardingCompleted is up, the flow gone: \(String(describing: root.presentedViewController))")
    }

    func testTheOldOrderLosesTheHostScreen_negativeControl() throws {
        try requireHarness()
        root.present(UIViewController(), animated: false)   // the flow's screen
        spin(0.3)
        // The old order: tell the host while the flow is up, then dismiss the flow from the screen underneath.
        top().present(HostScreen(), animated: false)
        root.dismiss(animated: true)
        waitFor { self.root.presentedViewController == nil }
        spin(0.5)
        XCTAssertFalse(hostScreenIsUp(), "the harness sees the loss the old order caused")
    }
}
