// SignInWalkUITests.swift — sign-in, sign-up and forgot password inside onboarding, OPERATED on a simulator.
//
// Synthetic and serverless: the flow (`WalkFlows/sign-in-walk.json`) is seeded into the SDK's cache before `configure`,
// and `-appdnaSignInHandler 1` installs the host's synthetic `onBeforeStepAdvance` (TrackedEventLog.swift): the
// password "correct-pass" signs in and answers `.complete`; anything else is refused with a message. The host
// "navigates" by showing `host.deepLinkScreen` for the link the SDK opened after completion.
//
// Screen by screen (Rule 23/24), each control is typed into or tapped and where it lands is read back:
//   1. welcome → "I already have an account" → the sign-in step;
//   2. "Forgot password?" with nothing typed → the forgot-password step (no gate, no host call);
//   3. an email typed, "Send reset link" → the host's "Check your email", still on the step;
//   4. back to sign-in, a wrong password → the host's error, still on the step, no completion;
//   5. the right password → onboarding completes and the app shows the authored `appdnasample://home`;
//   6. the social button → the host's handler receives `social_login` and its own link opens.
import XCTest

private func shot(_ app: XCUIApplication, _ test: XCTestCase, _ name: String) {
    let png = app.screenshot().pngRepresentation
    let a = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
    a.name = name; a.lifetime = .keepAlways; test.add(a)
    let dir = "/tmp/sign-in-walk"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? png.write(to: URL(fileURLWithPath: "\(dir)/i-\(name).png"))
}

final class SignInWalkUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(flow: String = "sign_in_walk_flow", handler: String = "1", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "sign-in-walk", "-appdnaFlow", flow,
                                "-appdnaSignInHandler", handler, "-appdnaLogLevel", "debug"] + extra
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

    private func toSignIn(_ app: XCUIApplication) {
        openFlow(app)
        app.buttons["I already have an account"].tap()
        XCTAssertTrue(app.staticTexts["Welcome back"].waitForExistence(timeout: 10), "the existing-account link must open sign-in")
    }

    private func type(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        if let current = field.value as? String, !current.isEmpty, current != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(text)
    }

    func testForgotPasswordOpensItsStepAndTheResetStays() {
        let app = launch()
        openFlow(app)
        shot(app, self, "01-welcome")
        app.buttons["I already have an account"].tap()
        XCTAssertTrue(app.staticTexts["Welcome back"].waitForExistence(timeout: 10))
        shot(app, self, "02-sign-in")
        // Nothing typed: the gate must not stop a "Forgot password?" that opens its own step.
        app.buttons["Forgot password?"].tap()
        XCTAssertTrue(app.staticTexts["Reset your password"].waitForExistence(timeout: 10), "Forgot must open the forgot step")
        shot(app, self, "03-forgot-step")
        type(app.textFields.firstMatch, "user@example.com")
        app.buttons["Send reset link"].tap()
        XCTAssertTrue(app.staticTexts["Check your email"].waitForExistence(timeout: 10), "the host's stay message")
        XCTAssertTrue(app.staticTexts["Reset your password"].exists, "a reset stays on its step")
        shot(app, self, "04-reset-sent")
    }

    func testAWrongPasswordStaysAndTheRightOneOpensTheHomeScreen() {
        let app = launch()
        toSignIn(app)
        type(app.textFields.firstMatch, "user@example.com")
        type(app.secureTextFields.firstMatch, "wrong-pass")
        shot(app, self, "05-typed-wrong")
        app.buttons["Sign in"].tap()
        XCTAssertTrue(app.staticTexts["That password is not right."].waitForExistence(timeout: 10), "the host's error")
        XCTAssertTrue(app.staticTexts["Welcome back"].exists, "a refused sign-in stays on the step")
        XCTAssertFalse(app.staticTexts["host.deepLinkScreen"].exists)
        shot(app, self, "06-wrong-password")
        type(app.secureTextFields.firstMatch, "correct-pass")
        app.buttons["Sign in"].tap()
        let home = app.staticTexts["host.deepLinkScreen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15), "a completed sign-in must open the authored screen")
        XCTAssertEqual(app.staticTexts["host.deepLinkUrl"].label, "appdnasample://home")
        let log = app.staticTexts["host.authLog"].label
        XCTAssertTrue(log.contains("onboarding completed"), "the flow completed: \(log)")
        XCTAssertTrue(log.contains("password_len=12"), "the host received the password: \(log)")
        XCTAssertFalse(log.contains("correct-pass") || log.contains("user@example.com"), "no credential in what completion handed on: \(log)")
        shot(app, self, "07-home-screen")
    }

    /// The welcome step's other exit: "Get started" goes on with onboarding and never reaches the sign-in path.
    func testGetStartedSkipsTheSignInPath() {
        let app = launch()
        openFlow(app)
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.staticTexts["What should we call you?"].waitForExistence(timeout: 10), "Get started goes on with onboarding")
        XCTAssertFalse(app.staticTexts["Welcome back"].exists)
        type(app.textFields.firstMatch, "walknick")
        shot(app, self, "22-get-started-name")
        app.staticTexts["What should we call you?"].tap()
        app.buttons["Finish"].tap()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 10))
        let log = app.staticTexts["host.authLog"].label
        XCTAssertTrue(log.contains("onboarding completed"), "the onboarding path completes: \(log)")
        XCTAssertFalse(log.contains("auth hook"), "no sign-in was asked for: \(log)")
        XCTAssertFalse(app.staticTexts["host.deepLinkScreen"].exists, "no sign-in link opens")
    }

    /// The password eye shows what was typed and hides it again.
    func testThePasswordEyeShowsAndHidesWhatWasTyped() {
        let app = launch()
        toSignIn(app)
        type(app.secureTextFields.firstMatch, "wrong-pass")
        XCTAssertEqual(app.secureTextFields.count, 1)
        let eye = app.buttons["onboarding.password.reveal"]
        XCTAssertTrue(eye.waitForExistence(timeout: 5), "the password field draws its eye")
        eye.tap()
        let shown = app.textFields.matching(NSPredicate(format: "value == %@", "wrong-pass"))
        XCTAssertTrue(shown.firstMatch.waitForExistence(timeout: 5), "the eye shows the typed password")
        XCTAssertEqual(app.secureTextFields.count, 0)
        shot(app, self, "23-password-shown")
        eye.tap()
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 5), "a second tap hides it again")
        XCTAssertFalse(shown.firstMatch.exists)
        shot(app, self, "24-password-hidden")
    }

    /// Dismiss: credentials typed, then the flow's close control. The flow closes without asking the host, nothing is
    /// completed, and no screen opens.
    func testDismissFromSignInClosesTheFlowWithoutSigningIn() {
        let app = launch()
        toSignIn(app)
        type(app.textFields.firstMatch, "user@example.com")
        type(app.secureTextFields.firstMatch, "correct-pass")
        shot(app, self, "20-typed-before-dismiss")
        let close = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "xmark", "close"))
            .allElementsBoundByIndex.filter { $0.isHittable }.last
        XCTAssertNotNil(close, "the sign-in step draws a close control")
        close?.tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.staticTexts["Welcome back"])
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 10), "back on the host")
        XCTAssertFalse(app.staticTexts["host.deepLinkScreen"].exists, "a dismissed flow opens no screen")
        let log = app.staticTexts["host.authLog"].label
        XCTAssertTrue(log.contains("onboarding dismissed"), "the host was told the flow closed: \(log)")
        XCTAssertFalse(log.contains("auth hook"), "a dismiss never asks the host to sign in: \(log)")
        XCTAssertFalse(log.contains("onboarding completed"), "a dismiss completes nothing: \(log)")
        shot(app, self, "21-dismissed")
    }

    /// Password sign-up: "Create account" (`register`) with the password the host accepts completes the flow and opens
    /// ITS authored link, not the Sign in button's.
    func testCreateAccountCompletesAndOpensItsOwnLink() {
        let app = launch()
        toSignIn(app)
        type(app.textFields.firstMatch, "user@example.com")
        type(app.secureTextFields.firstMatch, "correct-pass")
        app.buttons["Create account"].tap()
        let home = app.staticTexts["host.deepLinkScreen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15), "a completed sign-up must open its authored screen")
        XCTAssertEqual(app.staticTexts["host.deepLinkUrl"].label, "appdnasample://welcome-new")
        XCTAssertTrue(app.staticTexts["host.authLog"].label.contains("action=register"))
        shot(app, self, "09-sign-up-home")
    }

    private func openSocialGate(_ app: XCUIApplication) {
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Create your profile"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the social gate flow never presented")
    }

    /// a required Nickname and Email, both empty, hold "Sign up" but never the social press.
    func testASocialPressIsNotHeldByRequiredFieldsButSignUpIs() {
        let app = launch(flow: "social_gate_flow")
        openSocialGate(app)
        app.buttons["Sign up"].tap()
        XCTAssertFalse(app.staticTexts["You should not be here"].waitForExistence(timeout: 3), "RED CONTROL: sign-up is held")
        shot(app, self, "10-sign-up-held")
        app.buttons["Continue with Google"].tap()
        XCTAssertTrue(app.staticTexts["host.deepLinkScreen"].waitForExistence(timeout: 15), "the social press reaches the host")
        XCTAssertEqual(app.staticTexts["host.deepLinkUrl"].label, "appdnasample://home?via=google")
        shot(app, self, "11-social-with-empty-fields")
    }

    /// test mode: the published setting works with sandbox + a test key, and is ignored with a live key or in
    /// production, where the host is asked (its own link opens).
    private func testModePress(_ extra: [String], _ name: String) -> XCUIApplication {
        let app = launch(flow: "test_mode_flow", extra: extra)
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Test mode step"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented)
        app.buttons["Continue with Google"].tap()
        sleep(3)
        shot(app, self, name)
        return app
    }

    /// Test mode answers a press in place of the host, through the same one-press-one-decision gate: a double tap moves
    /// the two-step flow on ONCE (a second advance would complete it).
    func testTestModeDoubleTapMovesOnce() {
        let app = launch(flow: "test_mode_flow", extra: ["-appdnaApiKey", "adn_test_0123456789abcdef0123"])
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Test mode step"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented)
        app.buttons["Continue with Google"].doubleTap()
        sleep(3)
        shot(app, self, "25-test-mode-double-tap")
        XCTAssertTrue(app.staticTexts["Past the sign-in"].exists, "the flow moved on")
        // Test mode never asks the host, so the host's log may be empty, and an empty Text is not in the accessibility
        // tree: read it only when it exists. A second advance would complete the two-step flow and log it there.
        let log = app.staticTexts["host.authLog"]
        XCTAssertFalse(log.exists && log.label.contains("onboarding completed"), "it moved once, not twice")
        XCTAssertTrue(app.staticTexts["Past the sign-in"].exists, "still on the second step")
    }

    func testTestModeSkipsSignInInSandboxWithATestKey() {
        let app = testModePress(["-appdnaApiKey", "adn_test_0123456789abcdef0123"], "14-test-mode-sandbox")
        XCTAssertTrue(app.staticTexts["Past the sign-in"].exists)
        XCTAssertTrue(app.staticTexts["Test mode: sign-in skipped"].exists)
        XCTAssertFalse(app.staticTexts["host.deepLinkScreen"].exists, "the host was not asked")
    }

    func testTestModeIsIgnoredWithALiveKey() {
        let app = testModePress(["-appdnaApiKey", "adn_live_0123456789abcdef0123"], "15-test-mode-live-key")
        XCTAssertFalse(app.staticTexts["Past the sign-in"].exists)
        XCTAssertEqual(app.staticTexts["host.deepLinkUrl"].label, "appdnasample://home?via=google", "the host decided")
    }

    func testTestModeIsIgnoredInProduction() {
        let app = testModePress(["-appdnaApiKey", "adn_test_0123456789abcdef0123", "-appdnaEnvironment", "production"], "16-test-mode-production")
        XCTAssertFalse(app.staticTexts["Past the sign-in"].exists)
        XCTAssertEqual(app.staticTexts["host.deepLinkUrl"].label, "appdnasample://home?via=google", "the host decided")
    }

    /// The control for every "no credential stored" claim: an ordinary typed answer IS kept where the grep looks.
    func testAnOrdinaryTypedAnswerIsStored() {
        let app = launch(flow: "plain_answer_flow")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Plain answer step"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented)
        type(app.textFields.firstMatch, "visiblenick")
        app.staticTexts["Plain answer step"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Plain done"].waitForExistence(timeout: 10))
        sleep(2)
    }

    /// the email provider emits two actions; one tap must leave one step.
    func testTheEmailProviderLeavesExactlyOneStep() {
        let app = launch(flow: "email_double_flow")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Choose how to sign up"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented)
        app.buttons["Continue with Email"].tap()
        sleep(3)
        shot(app, self, "13-email-one-step")
        XCTAssertTrue(app.staticTexts["Your account form"].exists, "the account form must be shown, not skipped")
        XCTAssertFalse(app.staticTexts["Your goals"].exists)
    }

    /// nobody signed the user in, so the step stays.
    func testAHostWithoutTheHookNeverAdvancesASocialPress() {
        let app = launch(flow: "social_gate_flow", handler: "silent")
        openSocialGate(app)
        app.buttons["Continue with Google"].tap()
        XCTAssertTrue(app.staticTexts["Sign-in isn't available right now. Please try again later."].waitForExistence(timeout: 8), "the user is told")
        XCTAssertTrue(app.staticTexts["Create your profile"].exists)
        XCTAssertFalse(app.staticTexts["You should not be here"].exists)
        shot(app, self, "12-silent-host-stays")
    }

    func testTheSocialButtonReachesTheHost() {
        let app = launch()
        toSignIn(app)
        app.buttons["Continue with Google"].tap()
        let home = app.staticTexts["host.deepLinkScreen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15), "the host's completeWithDeepLink must open its screen")
        XCTAssertEqual(app.staticTexts["host.deepLinkUrl"].label, "appdnasample://home?via=google")
        XCTAssertTrue(app.staticTexts["host.authLog"].label.contains("action=social_login"))
        shot(app, self, "08-social-home")
    }
}
