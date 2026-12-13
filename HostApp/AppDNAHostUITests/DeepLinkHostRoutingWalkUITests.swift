// DeepLinkHostRoutingWalkUITests.swift — a link an author configured opens a screen in the HOST app.
//
// Synthetic and serverless: the onboarding flow (`WalkFlows/deeplink-walk.json`) and the message
// (`WalkFlows/deeplink-walk-messages.json`) are seeded into the SDK's caches before `configure`, and the host declares
// the synthetic `appdnasample` scheme. The host "navigates" by showing `host.linkScreen`, which names the link, how it
// arrived (`via=delegate` — the host's AppDNADeepLinkDelegate — or `via=system` — the OS handed it to `onOpenURL`) and
// its `appdna_source`.
//
// Operated, screen by screen (Rule 24): each button is TAPPED and where it lands is read back.
//   1. onboarding: "Open settings in the app" (`link` → `appdnasample://settings`) with a delegate → delegate, source
//      onboarding. 🔴 Before this tap handed the host scheme to SFSafariViewController and the app CRASHED;
//   2. the same tap with NO delegate → the OS opens it → `onOpenURL` (via=system);
//   3. control: "Read the terms" (https) still opens the in-app browser, not the host screen;
//   4. "Book after onboarding" (`link_on_complete`) on the last step → the flow finishes → delegate, source onboarding;
//   5. a message's "Open the offer" CTA (`deep_link`) → delegate, source in_app_message;
//   6. a paywall CTA authored "Open a link" → `appdnasample://settings?from=paywall-cta` → delegate, source paywall;
//   7. a post-purchase "open a deep link" (`WalkFlows/deeplink-walk-paywalls.json`), bought through a REAL StoreKit test
//      session (`SKTestSession` over `Products.storekit`): with a paywall delegate the link goes to
//      `onPostPurchaseDeepLink` ONLY (`via=paywall-delegate`, the deep-link delegate is not called); with NO paywall
//      delegate it goes through the router (delegate, source paywall), once.
// Push (warm and cold) is `DeepLinkPushWalkUITests` below: it needs an operator to `simctl push`.
import XCTest
import StoreKitTest

private func shot(_ app: XCUIApplication, _ test: XCTestCase, _ name: String) {
    let png = app.screenshot().pngRepresentation
    let a = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
    a.name = name; a.lifetime = .keepAlways; test.add(a)
    let dir = "/tmp/deeplink-walk"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? png.write(to: URL(fileURLWithPath: "\(dir)/i-\(name).png"))
}

private func linkScreenSays(_ app: XCUIApplication, _ fragment: String, timeout: TimeInterval = 10) -> Bool {
    let via = app.staticTexts["host.linkScreen.via"]
    guard via.waitForExistence(timeout: timeout) else { return false }
    return via.label.contains(fragment)
}

final class DeepLinkHostRoutingWalkUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(delegate: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "deeplink-walk", "-appdnaFlow", "deeplink_walk_flow",
                                "-appdnaDeepLinkDelegate", delegate, "-appdnaLogLevel", "debug"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        return app
    }

    private func openFlow(_ app: XCUIApplication) {
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.buttons["Open settings in the app"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the seeded flow never presented")
    }

    func testAnOnboardingButtonOpensTheHostScreenThroughTheDelegate() {
        let app = launch(delegate: "now")
        openFlow(app)
        shot(app, self, "1-onboarding-links")
        app.buttons["Open settings in the app"].tap()
        XCTAssertEqual(app.state, .runningForeground, "the app must still be running (it crashed before the fix)")
        XCTAssertTrue(linkScreenSays(app, "via=delegate source=onboarding"), "the host's delegate must receive the link")
        XCTAssertTrue(app.staticTexts["appdnasample://settings?tab=account"].exists)
        shot(app, self, "2-onboarding-host-screen-delegate")
    }

    func testWithNoDelegateTheSystemOpensTheLinkIntoTheApp() {
        let app = launch(delegate: "none")
        openFlow(app)
        app.buttons["Open settings in the app"].tap()
        XCTAssertTrue(linkScreenSays(app, "via=system"), "with no delegate the OS must open the link, back into the app")
        shot(app, self, "3-onboarding-host-screen-system")
    }

    func testAWebLinkStillOpensTheInAppBrowser() {
        let app = launch(delegate: "now")
        openFlow(app)
        app.buttons["Read the terms"].tap()
        // The in-app browser is up when its web page is. It may live in its own process (iOS 27), and its close control is
        // "Done" on some versions and an unnamed-to-the-app "×" on others, so neither the app's tree alone nor a button
        // name is the test.
        let browser = XCUIApplication(bundleIdentifier: "com.apple.SafariViewService")
        let deadline = Date().addingTimeInterval(12)
        var up = false
        while !up && Date() < deadline {
            up = app.webViews.firstMatch.exists || browser.webViews.firstMatch.exists
            if !up { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
        }
        shot(app, self, "4-onboarding-web-page")
        // One snapshot of the whole tree: indexing live buttons fails while the page is still drawing.
        let tree = app.debugDescription
        let labels = tree.split(separator: "\n").filter { $0.contains("Button") }.joined(separator: " ; ")
        try? tree.write(toFile: "/tmp/deeplink-walk/web-page.txt", atomically: true, encoding: .utf8)
        print("WEB-PAGE-BUTTONS \(labels)")
        XCTAssertTrue(up, "a web page must still open in the in-app browser; buttons: \(labels)")
        XCTAssertFalse(app.staticTexts["host.linkScreen.via"].exists, "a web page is not a screen in the app")
    }

    /// A scheme the host does not declare (`otherapp://`): the host's delegate still receives it (it may route it
    /// itself), with its source; nothing crashes.
    func testAnUndeclaredSchemeStillReachesTheDelegate() {
        let app = launch(delegate: "now")
        openFlow(app)
        app.buttons["Open another app's link"].tap()
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(linkScreenSays(app, "via=delegate source=onboarding"), "the delegate must receive an undeclared scheme")
        XCTAssertTrue(app.staticTexts["otherapp://promo"].exists)
        shot(app, self, "4b-undeclared-scheme-delegate")
    }

    /// The same link with NO delegate: no app declares `otherapp`, so the OS fallback refuses it (scheme-checked):
    /// the app stays up on the flow, and no host screen appears.
    func testAnUndeclaredSchemeWithNoDelegateOpensNothingAndDoesNotCrash() {
        let app = launch(delegate: "none")
        openFlow(app)
        app.buttons["Open another app's link"].tap()
        XCTAssertFalse(linkScreenSays(app, "via=", timeout: 4), "nothing may claim to have opened an undeclared scheme")
        XCTAssertEqual(app.state, .runningForeground, "the app must still be running")
        XCTAssertTrue(app.buttons["Open another app's link"].exists, "the flow stays where it was")
        shot(app, self, "4c-undeclared-scheme-no-delegate")
    }

    func testAnAfterOnboardingLinkOpensWhenTheFlowFinishes() { afterOnboarding(delegate: "now", says: "via=delegate source=onboarding") }
    func testAnAfterOnboardingLinkWithNoDelegateOpensThroughTheSystem() { afterOnboarding(delegate: "none", says: "via=system") }

    private func afterOnboarding(delegate: String, says: String) {
        let app = launch(delegate: delegate)
        openFlow(app)
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Book after onboarding"].waitForExistence(timeout: 10))
        shot(app, self, "5-onboarding-finish-step")
        app.buttons["Book after onboarding"].tap()
        XCTAssertTrue(linkScreenSays(app, says, timeout: 15))
        Thread.sleep(forTimeInterval: 3) // it must STAY: our own surface closing must not take it down
        XCTAssertTrue(app.staticTexts["appdnasample://booking"].exists)
        shot(app, self, "6-after-onboarding-host-screen-\(delegate)")
    }

    func testAMessageCtaOpensTheHostScreen() { messageCta(delegate: "now", says: "via=delegate source=in_app_message") }
    func testAMessageCtaWithNoDelegateOpensThroughTheSystem() { messageCta(delegate: "none", says: "via=system") }

    private func messageCta(delegate: String, says: String) {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedMessages", "deeplink-walk-messages", "-appdnaDeepLinkDelegate", delegate,
                                "-appdnaAutoPresent", "track:deeplink_walk_msg", "-appdnaAutoPresentDelay", "4",
                                "-appdnaLogLevel", "debug"]
        app.launch()
        let cta = app.buttons["Open the offer"]
        XCTAssertTrue(cta.waitForExistence(timeout: 30), "the seeded message never showed")
        shot(app, self, "7-message-\(delegate)")
        cta.tap()
        XCTAssertTrue(linkScreenSays(app, says, timeout: 15))
        Thread.sleep(forTimeInterval: 3) // it must STAY: our own surface closing must not take it down
        XCTAssertTrue(app.staticTexts["appdnasample://offer?from=message"].exists)
        shot(app, self, "8-message-host-screen-\(delegate)")
    }
}

extension DeepLinkHostRoutingWalkUITests {
    private func launchPaywall(_ id: String, paywallDelegate: String = "now") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedPaywalls", "deeplink-walk-paywalls", "-appdnaPaywall", id,
                                "-appdnaDeepLinkDelegate", "now", "-appdnaPaywallDelegate", paywallDelegate,
                                "-appdnaAutoPresent", "paywall", "-appdnaAutoPresentDelay", "4", "-appdnaLogLevel", "debug"]
        app.launch()
        return app
    }

    /// The paywall's CTA, by whichever label the renderer drew (the section's `cta_text`, else the paywall's `cta.text`).
    private func cta(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let authored = app.buttons[label]
        if authored.waitForExistence(timeout: 30) { return authored }
        return app.buttons["Continue"]
    }

    func testAPaywallCtaLinkOpensTheHostScreen() {
        let app = launchPaywall("dl_walk_cta")
        let button = cta(app, "Open settings from the paywall")
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the seeded paywall never showed")
        shot(app, self, "9-paywall-cta-link")
        button.tap()
        XCTAssertTrue(linkScreenSays(app, "via=delegate source=paywall", timeout: 15))
        XCTAssertTrue(app.staticTexts["appdnasample://settings?from=paywall-cta"].exists)
        shot(app, self, "10-paywall-cta-host-screen")
    }

    @available(iOS 17.0, *)
    private func storeSession() throws -> SKTestSession {
        guard let url = Bundle(for: Self.self).url(forResource: "Products", withExtension: "storekit") else {
            throw XCTSkip("Products.storekit is not in the UI-test bundle")
        }
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true   // no Apple purchase sheet: the walk is about what happens AFTER the purchase
        session.clearTransactions()
        return session
    }

    func testAPostPurchaseLinkGoesToThePaywallDelegateOnly() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("SKTestSession needs iOS 17") }
        let session = try storeSession(); defer { session.clearTransactions() }
        let app = launchPaywall("dl_walk_buy", paywallDelegate: "now")
        let button = cta(app, "Buy and open welcome")
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the seeded paywall never showed")
        shot(app, self, "11-purchase-paywall")
        button.tap()
        XCTAssertTrue(linkScreenSays(app, "via=paywall-delegate", timeout: 30), "onPostPurchaseDeepLink was not called")
        XCTAssertTrue(app.staticTexts["appdnasample://welcome?from=purchase"].exists)
        // The deep-link delegate must NOT also get it: its screen would replace this one with via=delegate.
        Thread.sleep(forTimeInterval: 6)
        shot(app, self, "12-post-purchase-paywall-delegate")
        XCTAssertTrue(linkScreenSays(app, "via=paywall-delegate", timeout: 1), "the host's screen did not stay up")
        XCTAssertFalse(linkScreenSays(app, "via=delegate", timeout: 1), "the post-purchase link navigated twice")
    }

    func testAPostPurchaseLinkWithNoPaywallDelegateGoesThroughTheRouter() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("SKTestSession needs iOS 17") }
        let session = try storeSession(); defer { session.clearTransactions() }
        let app = launchPaywall("dl_walk_buy", paywallDelegate: "none")
        let button = cta(app, "Buy and open welcome")
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the seeded paywall never showed")
        button.tap()
        XCTAssertTrue(linkScreenSays(app, "via=delegate source=paywall", timeout: 30), "the router did not deliver it")
        XCTAssertTrue(app.staticTexts["appdnasample://welcome?from=purchase"].exists)
        shot(app, self, "13-post-purchase-router")
    }
}

// The push half. An OPERATOR sends the push with `xcrun simctl push` when this test prints a READY line:
//   PUSH-WALK-READY warm  → send `dlwalk-warm.apns`  (the app is in the background)
//   PUSH-WALK-READY cold  → send `dlwalk-cold.apns`  (the app has been terminated)
// Both carry `action: {type: deep_link, value: appdnasample://inbox?...}`. The cold run sets the host's delegate
// 1.5 s AFTER its first screen appears (`late:1.5`, persisted, because a notification tap launches the app with no
// arguments), so the link reaches the SDK before any delegate exists and must be HELD for it.
final class DeepLinkPushWalkUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func tapBanner(_ title: String, timeout: TimeInterval) -> Bool {
        let banner = springboard.descendants(matching: .any)
            .containing(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        guard banner.waitForExistence(timeout: timeout) else { return false }
        banner.tap()
        return true
    }

    private func grantPush(_ app: XCUIApplication) {
        let alertAllow = springboard.alerts.buttons["Allow"]
        if alertAllow.waitForExistence(timeout: 15) { alertAllow.tap() }
    }

    func testAPushTappedWarmOpensTheHostScreen() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaDeepLinkDelegate", "now", "-appdnaAutoPresent", "push", "-appdnaAutoPresentDelay", "2"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30))
        grantPush(app)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 10))
        print("PUSH-WALK-READY warm")
        XCTAssertTrue(tapBanner("Deep link walk warm", timeout: 120), "the operator's push banner never showed")
        XCTAssertTrue(linkScreenSays(app, "via=delegate source=push", timeout: 15), "a warm push tap must reach the delegate")
        XCTAssertTrue(app.staticTexts["appdnasample://inbox?from=push-warm"].exists)
        shot(app, self, "9-push-warm-host-screen")
    }

    func testAPushTappedColdOpensTheHostScreenThroughALateDelegate() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaDeepLinkDelegate", "late:1.5", "-appdnaAutoPresent", "push", "-appdnaAutoPresentDelay", "2"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30))
        grantPush(app)
        app.terminate()
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 10))
        print("PUSH-WALK-READY cold")
        XCTAssertTrue(tapBanner("Deep link walk cold", timeout: 120), "the operator's push banner never showed")
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "the tap must launch the app")
        XCTAssertTrue(linkScreenSays(app, "via=delegate source=push", timeout: 20),
                      "a cold push tap must be held until the late delegate is set, then delivered to it")
        XCTAssertTrue(app.staticTexts["appdnasample://inbox?from=push-cold"].exists)
        shot(app, self, "10-push-cold-host-screen")
    }
}
