// SignInActionWalkUITests.swift — SPEC-571 (#2864): the `sign_in` action ("I already have an account"), OPERATED.
//
// Synthetic and serverless: `WalkFlows/sign-in-action-walk.json` is seeded into the SDK's cache before `configure`.
//   sign_in_action_flow      welcome: "Get started" (next) + "I already have an account" (sign_in, action_value
//                            "sign_in"), a name step, and an in-flow sign-in step.
//   sign_in_action_end_flow  the same link with no fallback step.
// The host (TrackedEventLog.swift) answers `onSignInRequested` with true under `-appdnaSignInAction host` and then
// shows `host.signInScreen`; otherwise it answers false. `host.authLog` mirrors the host's notes and the SDK's
// `onboarding_sign_in_requested` / `onboarding_flow_dismissed` events with their `outcome` / `reason`.
//
// Each case taps the link and reads back where the user landed and what the host was told (Rules 23/24).
import XCTest

private func shot(_ app: XCUIApplication, _ test: XCTestCase, _ name: String) {
    let png = app.screenshot().pngRepresentation
    let a = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
    a.name = name; a.lifetime = .keepAlways; test.add(a)
    let dir = "/tmp/sign-in-action-walk"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? png.write(to: URL(fileURLWithPath: "\(dir)/i-\(name).png"))
}

final class SignInActionWalkUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(flow: String = "sign_in_action_flow", handler: String?, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "sign-in-action-walk", "-appdnaFlow", flow, "-appdnaLogLevel", "debug"]
            + (handler.map { ["-appdnaSignInHandler", $0] } ?? []) + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        return app
    }

    private func openFlow(_ app: XCUIApplication) {
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Welcome to the sample app"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the seeded flow never presented")
    }

    private func authLog(_ app: XCUIApplication, containing needle: String, timeout: TimeInterval = 10) -> String {
        let log = app.staticTexts["host.authLog"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if log.exists, log.label.contains(needle) { return log.label }
            usleep(250_000)
        }
        return log.exists ? log.label : ""
    }

    /// The app answers true: the flow closes, the app's sign-in shows, `onOnboardingDismissed` is NOT called.
    func testTheAppTakesTheUserToItsOwnSignIn() {
        let app = launch(handler: "1", extra: ["-appdnaSignInAction", "host"])
        openFlow(app)
        shot(app, self, "01-welcome")
        app.buttons["I already have an account"].tap()
        XCTAssertTrue(app.staticTexts["host.signInScreen"].waitForExistence(timeout: 10), "the host's sign-in must show")
        XCTAssertFalse(app.staticTexts["Welcome to the sample app"].exists, "the flow must be closed")
        XCTAssertFalse(app.staticTexts["First, what should we call you?"].exists, "never into onboarding")
        let log = authLog(app, containing: "reason=sign_in")
        shot(app, self, "02-host-sign-in")
        XCTAssertTrue(log.contains("sign-in requested flow=sign_in_action_flow step=welcome answer=true"), log)
        XCTAssertTrue(log.contains("onboarding_sign_in_requested") && log.contains("outcome=host"), log)
        XCTAssertTrue(log.contains("onboarding_flow_dismissed") && log.contains("reason=sign_in"), log)
        XCTAssertFalse(log.contains("onboarding dismissed"), "the host took over: no onOnboardingDismissed: \(log)")
        XCTAssertFalse(log.contains("onboarding completed"), "nothing completed: \(log)")
    }

    /// The app answers false and the button names a step: the in-flow sign-in step opens.
    func testTheAppDeclinesAndTheInFlowSignInStepOpens() {
        let app = launch(handler: "1")
        openFlow(app)
        app.buttons["I already have an account"].tap()
        XCTAssertTrue(app.staticTexts["Welcome back"].waitForExistence(timeout: 10), "the fallback step must open")
        shot(app, self, "03-fallback-step")
        XCTAssertFalse(app.staticTexts["First, what should we call you?"].exists, "never into onboarding")
        // The host's log lives on the host screen under the flow (not in the accessibility tree while the flow is up), so
        // the flow is closed with its own ✕ first. That close is an ordinary dismissal: no `reason`.
        let close = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "xmark", "close"))
            .allElementsBoundByIndex.filter { $0.isHittable }.last
        XCTAssertNotNil(close, "the sign-in step draws a close control")
        close?.tap()
        let log = authLog(app, containing: "onboarding dismissed")
        XCTAssertTrue(log.contains("answer=false"), log)
        XCTAssertTrue(log.contains("outcome=step"), log)
        XCTAssertFalse(log.contains("reason=sign_in"), "the sign-in press did not end the flow: \(log)")
        XCTAssertTrue(log.contains("onboarding dismissed flow=sign_in_action_flow at_step=2"), "closed later, from the sign-in step: \(log)")
    }

    /// The app answers false and the button names no step: the flow ends as a dismissal, the host hears it.
    func testNoFallbackStepEndsTheFlowAsADismissal() {
        let app = launch(flow: "sign_in_action_end_flow", handler: "1")
        openFlow(app)
        app.buttons["I already have an account"].tap()
        let log = authLog(app, containing: "onboarding dismissed")
        shot(app, self, "04-dismissed")
        XCTAssertFalse(app.staticTexts["Welcome to the sample app"].exists, "the flow must be closed")
        XCTAssertFalse(app.staticTexts["host.signInScreen"].exists)
        XCTAssertTrue(log.contains("outcome=dismissed"), log)
        XCTAssertTrue(log.contains("onboarding_flow_dismissed") && log.contains("reason=sign_in"), log)
        XCTAssertTrue(log.contains("onboarding dismissed flow=sign_in_action_end_flow at_step=0"), log)
    }

    /// A delegate that does not implement `onSignInRequested` (the default answers false): the fallback step opens.
    func testADelegateWithoutTheMethodGetsTheFallbackStep() {
        let app = launch(handler: "silent")
        openFlow(app)
        app.buttons["I already have an account"].tap()
        XCTAssertTrue(app.staticTexts["Welcome back"].waitForExistence(timeout: 10), "the default answer is false")
        shot(app, self, "05-default-false")
    }

    /// No onboarding delegate at all: the SDK does not open a sign-in form nothing could answer; the flow ends.
    func testNoDelegateEndsTheFlowInsteadOfOpeningADeadForm() {
        let app = launch(handler: nil)
        openFlow(app)
        app.buttons["I already have an account"].tap()
        let log = authLog(app, containing: "outcome=dismissed")
        shot(app, self, "06-no-delegate")
        XCTAssertFalse(app.staticTexts["Welcome to the sample app"].exists, "the flow must be closed")
        XCTAssertFalse(app.staticTexts["Welcome back"].exists, "no dead sign-in form")
        XCTAssertTrue(log.contains("onboarding_flow_dismissed") && log.contains("reason=sign_in"), log)
    }

    /// "Get started" is untouched: it still onboards.
    func testGetStartedStillOnboards() {
        let app = launch(handler: "1", extra: ["-appdnaSignInAction", "host"])
        openFlow(app)
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.staticTexts["First, what should we call you?"].waitForExistence(timeout: 10))
        shot(app, self, "07-get-started")
        XCTAssertFalse(app.staticTexts["host.signInScreen"].exists)
        let log = app.staticTexts["host.authLog"]
        XCTAssertFalse(log.exists && log.label.contains("sign-in requested"), "the host was not asked")
    }

    /// A double tap asks the host once.
    func testADoubleTapAsksOnce() {
        let app = launch(handler: "1", extra: ["-appdnaSignInAction", "host"])
        openFlow(app)
        app.buttons["I already have an account"].doubleTap()
        XCTAssertTrue(app.staticTexts["host.signInScreen"].waitForExistence(timeout: 10))
        let log = authLog(app, containing: "reason=sign_in")
        XCTAssertEqual(log.components(separatedBy: "sign-in requested").count - 1, 1, "asked once: \(log)")
        XCTAssertEqual(log.components(separatedBy: "onboarding_sign_in_requested").count - 1, 1, "tracked once: \(log)")
    }
}
