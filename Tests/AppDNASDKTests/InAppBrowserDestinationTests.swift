import XCTest
@testable import AppDNASDK

/// #2758 + SPEC-561: the in-app browser is for web pages only.
///
/// `SFSafariViewController` raises `NSInvalidArgumentException` for any scheme other than http(s), and
/// `URLSafety` allows the host app's own scheme plus `mailto` / `tel` / `sms`. So an onboarding button
/// linked to a screen in the host app (`hostapp://settings`) used to be handed to the browser and crash the
/// app. These tests drive the production `present(url:source:)`: an app link must reach the host's deep-link
/// delegate (the router), a system scheme the system opener, and neither may reach the browser.
final class InAppBrowserDestinationTests: XCTestCase {

    private final class Spy: AppDNADeepLinkDelegate {
        var got: [(String, [String: String])] = []
        func onDeepLinkReceived(url: URL, params: [String: String]) { got.append((url.absoluteString, params)) }
    }

    private var opened: [URL] = []
    private var realOpener: ((URL) -> Void)!
    private var realHostSchemes: Set<String>!

    override func setUp() {
        super.setUp()
        opened = []
        realOpener = URLSafety.opener
        URLSafety.opener = { [weak self] url in self?.opened.append(url) }
        realHostSchemes = URLSafety.hostSchemes
        URLSafety.hostSchemes = ["hostapp"]
        AppDNA.deepLinks.resetPendingForTesting()
        AppDNA.deepLinks.configuredAt = nil
    }

    override func tearDown() {
        URLSafety.opener = realOpener
        URLSafety.hostSchemes = realHostSchemes
        AppDNA.deepLinks.setDelegate(nil)
        AppDNA.deepLinks.resetPendingForTesting()
        super.tearDown()
    }

    func testAHostSchemeLinkReachesTheHostsDeepLinkDelegateWithItsSource() {
        let spy = Spy()
        AppDNA.deepLinks.setDelegate(spy)
        let url = URL(string: "hostapp://settings?tab=account")!
        XCTAssertEqual(InAppBrowser.destination(for: url), .app)
        InAppBrowser.present(url: url, source: "onboarding")
        XCTAssertEqual(spy.got.map(\.0), ["hostapp://settings?tab=account"])
        XCTAssertEqual(spy.got.first?.1["appdna_source"], "onboarding")
        XCTAssertEqual(spy.got.first?.1["tab"], "account")
        XCTAssertEqual(opened, [], "the host handled it: the system is not also asked")
    }

    func testWithNoDelegateAHostSchemeLinkGoesToTheSystem() {
        // Not configured → outside the cold-start window → the OS at once; the host scheme comes back to the app.
        let url = URL(string: "hostapp://settings")!
        InAppBrowser.present(url: url, source: "onboarding")
        XCTAssertEqual(opened, [url])
    }

    func testMailtoAndTelGoToTheSystem() {
        for raw in ["mailto:help@example.com", "tel:+15555550100", "sms:+15555550100"] {
            XCTAssertEqual(InAppBrowser.destination(for: URL(string: raw)!), .system, raw)
        }
    }

    func testAWebPageStaysInTheInAppBrowser() {
        // Control: the browser path is still taken for web pages, so the fix did not just send everything out.
        XCTAssertEqual(InAppBrowser.destination(for: URL(string: "https://example.com/terms")!), .inAppBrowser)
        XCTAssertEqual(InAppBrowser.destination(for: URL(string: "http://example.com/terms")!), .refused, "cleartext stays refused")
    }

    func testAScriptLinkOpensNothing() {
        let spy = Spy()
        AppDNA.deepLinks.setDelegate(spy)
        let url = URL(string: "javascript:alert(1)")!
        XCTAssertEqual(InAppBrowser.destination(for: url), .refused)
        InAppBrowser.present(url: url, source: "onboarding")
        XCTAssertEqual(opened, [])
        XCTAssertTrue(spy.got.isEmpty)
    }
}
