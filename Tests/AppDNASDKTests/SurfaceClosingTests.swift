import XCTest
import UIKit
@testable import AppDNASDK

/// A link waits until the SDK surface that is leaving the screen is gone. The first group drives the rule; the second
/// uses REAL view controllers: a surface presented on a root, and a host that answers the link by presenting its own
/// screen on whatever is on top, as a host app does. Synthetic values only.
@MainActor
final class SurfaceClosingTests: XCTestCase {
    private final class Host: AppDNADeepLinkDelegate {
        var got: [String] = []
        var answer: (() -> Void)?
        func onDeepLinkReceived(url: URL, params: [String: String]) { got.append(url.absoluteString); answer?() }
    }
    private let host = Host()

    override func setUp() { super.setUp(); SurfaceClosing.resetForTesting(); AppDNA.deepLinks.setDelegate(host) }
    override func tearDown() {
        AppDNA.deepLinks.setDelegate(nil); SurfaceClosing.resetForTesting(); UIView.setAnimationsEnabled(true); super.tearDown()
    }
    private func spin(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    private func route(_ s: String) { AppDNA.deepLinks.route(s, source: "push") }

    func testNothingClosingDeliversAtOnce() { route("exampleapp://now"); XCTAssertEqual(host.got, ["exampleapp://now"]) }

    func testASecondLinkDuringTheDismissalWaitsBehindTheSurfacesOwn() {
        var done: (() -> Void)?
        SurfaceClosing.close({ done = $0 }, then: { self.route("exampleapp://own") })
        route("exampleapp://second"); route("exampleapp://third")
        XCTAssertEqual(host.got, [], "delivered while the surface was still leaving")
        done?()
        XCTAssertEqual(host.got, ["exampleapp://own", "exampleapp://second", "exampleapp://third"])
        done?()
        XCTAssertEqual(host.got.count, 3, "a second completion delivered again")
    }

    func testAnInterruptedDismissalReleasesTheLinksOnceAfterTheLimit() {
        var fire: (() -> Void)?; var after: TimeInterval = 0
        SurfaceClosing.schedule = { after = $0; fire = $1 }
        var done: (() -> Void)?
        SurfaceClosing.close({ done = $0 }, then: { self.route("exampleapp://own") })
        route("exampleapp://second")
        XCTAssertEqual(after, SurfaceClosing.limit)
        XCTAssertEqual(host.got, [])
        fire?()
        XCTAssertEqual(host.got, ["exampleapp://own", "exampleapp://second"])
        done?()
        XCTAssertEqual(host.got.count, 2, "the late completion delivered again")
    }

    func testTwoSurfacesClosingHoldUntilBothAreGone() {
        var a: (() -> Void)?, b: (() -> Void)?
        SurfaceClosing.close({ a = $0 }, then: {}); SurfaceClosing.close({ b = $0 }, then: {})
        route("exampleapp://x"); a?(); XCTAssertEqual(host.got, []); b?(); XCTAssertEqual(host.got, ["exampleapp://x"])
    }

    func testALinkWithNoDelegateYetIsStillHeldForALateOne() {
        AppDNA.deepLinks.setDelegate(nil); AppDNA.deepLinks.configuredAt = Date()
        defer { AppDNA.deepLinks.configuredAt = nil }
        var done: (() -> Void)?
        SurfaceClosing.close({ done = $0 }, then: { self.route("exampleapp://late") })
        done?()
        XCTAssertEqual(host.got, [])
        AppDNA.deepLinks.setDelegate(host)
        XCTAssertEqual(host.got, ["exampleapp://late"])
    }

    // MARK: real view controllers

    /// Returns whether the host's screen is still presented one second after the surface's link was delivered.
    private func hostScreenSurvives(linkAfterDismissal: Bool, animated: Bool) throws -> Bool {
        UIView.setAnimationsEnabled(animated)
        let window = SceneWindow.make(width: 393, height: 852)
        let root = UIViewController(); window.rootViewController = root; window.makeKeyAndVisible()
        defer { window.isHidden = true }
        // Can this host finish a UIKit dismissal at all? Without a scene it never reports one done, and then the old order
        // and the new one both "lose" the host's screen, the negative control included.
        var dismissed = false
        root.present(UIViewController(), animated: animated); spin(1)
        root.dismiss(animated: animated) { dismissed = true }; spin(1)
        try XCTSkipUnless(dismissed, "this host has no scene, so UIKit never finishes a dismissal. The same tests run inside the host app (HostApp, AppDNAHostTests)")
        let surface = UIViewController(); surface.modalPresentationStyle = .fullScreen
        root.present(surface, animated: animated); spin(1)
        XCTAssertTrue(root.presentedViewController === surface, "control: the surface is up")
        let page = UIViewController(); page.modalPresentationStyle = .fullScreen
        host.answer = {
            var top: UIViewController = root
            while let n = top.presentedViewController { top = n }
            top.present(page, animated: false)
        }
        if linkAfterDismissal {
            SurfaceClosing.close({ done in root.dismiss(animated: animated, completion: done) }, then: { self.route("exampleapp://page") })
        } else {
            route("exampleapp://page"); root.dismiss(animated: animated)
        }
        spin(2)
        XCTAssertEqual(host.got.count, 1, "control: the link was delivered")
        return page.presentingViewController != nil && page.viewIfLoaded?.window != nil
    }

    // Read first, asserted after: a skip thrown inside an assertion counts as a failure.
    func testTheHostsScreenStaysWhenTheLinkWaits() throws {
        let stays = try hostScreenSurvives(linkAfterDismissal: true, animated: true)
        XCTAssertTrue(stays)
    }
    func testTheHostsScreenStaysWithAnimationsOff() throws {
        let stays = try hostScreenSurvives(linkAfterDismissal: true, animated: false)
        XCTAssertTrue(stays)
    }
    /// The harness sees the loss the rule exists for.
    func testControlTheOldOrderLosesTheHostsScreen() throws {
        let stays = try hostScreenSurvives(linkAfterDismissal: false, animated: true)
        XCTAssertFalse(stays)
    }
}
