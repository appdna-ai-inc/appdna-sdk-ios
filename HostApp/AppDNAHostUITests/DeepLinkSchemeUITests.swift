import XCTest

/// The host declares the synthetic `appdnasample` scheme and routes `onOpenURL` to
/// `AppDNA.deepLinks.handleURL`: a URL the OS opens reaches the SDK's deep-link delegate, which the
/// host answers by showing its link screen. THE CONTROL: before the open, no such link was received.
final class DeepLinkSchemeUITests: XCTestCase {
    func testASampleSchemeURLReachesTheDeepLinkHandler() throws {
        let app = XCUIApplication()
        // Said, not assumed: the host remembers the last walk's answer, and one that ran with no delegate left it at none.
        app.launchArguments += ["-appdnaDeepLinkDelegate", "now"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 15))
        /*
         `XCUIApplication.open` hands the URL to the app through XCTest without asking LaunchServices,
         so it reaches `onOpenURL` even when the build declares no scheme at all. The OS only
         routes `appdnasample://` from a CTA, a push or Safari when `CFBundleURLTypes` declares it, and
         `URLSafety.hostSchemes` reads the same key — so the declaration is asserted directly.
         */
        let schemes = app.staticTexts["host.urlSchemes"]
        XCTAssertTrue(schemes.waitForExistence(timeout: 5))
        XCTAssertTrue(schemes.label.contains("appdnasample"),
                      "the host must declare the appdnasample scheme in CFBundleURLTypes; got '\(schemes.label)'")

        let events = app.staticTexts["host.lastEvents"]
        XCTAssertFalse((events.label).contains("deeplink:appdnasample://demo/offer"), "control: not there before the open")

        // `XCUIApplication.open(_:)` exists from iOS 16.4; the host deploys to 16.0.
        guard #available(iOS 16.4, *) else { throw XCTSkip("XCUIApplication.open needs iOS 16.4") }
        app.open(URL(string: "appdnasample://demo/offer?src=walk")!)
        // The delegate navigates: it shows the host's link screen, full screen, over the label read above. The screen names
        // the link and who delivered it, so it is the proof (`host.lastEvents` is covered by it).
        let delivered = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "host.linkScreen.via", "via=delegate"))
        XCTAssertTrue(delivered.firstMatch.waitForExistence(timeout: 15), "the SDK's deep-link delegate did not get the link")
        let link = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "appdnasample://demo/offer?src=walk"))
        XCTAssertTrue(link.firstMatch.exists, "the link screen names another link")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "scheme-link"; shot.lifetime = .keepAlways; add(shot)
    }
}
