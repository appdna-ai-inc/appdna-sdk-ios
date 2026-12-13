// PaywallPinnedCtaScrollWalkUITests.swift — #2662, operated on the simulator with real touches.
//
// A paywall whose body is taller than the room above its pinned group (a guarantee row and the CTA, both
// `zone: bottom`), on an IMAGE page, a VIDEO page and (control) a colour page. Synthetic seed:
// `WalkFlows/pinned-cta-walk-paywall.json`. For each page:
//   1. at rest: the headline, the pinned guarantee row and the CTA are on screen; screenshot;
//   2. swipe up until nothing moves: the body MOVED (the headline went up), and the last chip ("Night readings")
//      ends ABOVE the pinned guarantee row's top, not under it; screenshot;
//   3. swipe down until nothing moves: the headline is back where it started; screenshot;
//   4. tap the CTA: StoreKit's own ledger (`SKTestSession`, no dialogs) records the default plan's product.
// Frames are read from the accessibility tree (window points). Screens are saved to /tmp/pinned-cta-walk.
import XCTest
import StoreKitTest

final class PaywallPinnedCtaScrollWalkUITests: XCTestCase {
    static let shotDir = "/tmp/pinned-cta-walk"

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: Self.shotDir, withIntermediateDirectories: true)
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let png = app.screenshot().pngRepresentation
        let a = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        a.name = name; a.lifetime = .keepAlways; add(a)
        try? png.write(to: URL(fileURLWithPath: "\(Self.shotDir)/\(name).png"))
    }

    private func element(_ app: XCUIApplication, _ fragment: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", fragment)).firstMatch
    }

    private func f(_ v: CGFloat) -> String { String(format: "%.1f", v) }

    /// Swipes in `direction` until the headline's y stops changing (or 8 swipes); returns how many moved it.
    private func swipeUntilStill(_ app: XCUIApplication, up: Bool, anchor: XCUIElement, log tag: String) -> Int {
        var moved = 0
        var last = anchor.frame.minY
        for i in 0..<8 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.55 : 0.25))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.2 : 0.6))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.1)
            sleep(1)
            let now = anchor.frame.minY
            NSLog("[pinned-cta-walk] \(tag) swipe \(up ? "up" : "down") \(i + 1): headline.y \(f(last)) -> \(f(now))")
            if abs(now - last) < 0.5 { break }
            moved += 1
            last = now
        }
        return moved
    }

    private func walk(_ paywallId: String, session: SKTestSession) throws {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedPaywalls", "pinned-cta-walk-paywall", "-appdnaPaywall", paywallId, "-appdnaLogLevel", "debug"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        let headline = element(app, "A synthetic headline")
        var shown = false
        for _ in 0..<12 where !shown {
            if app.buttons["host.paywall"].exists && app.buttons["host.paywall"].isHittable { app.buttons["host.paywall"].tap() }
            shown = headline.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(shown, "[\(paywallId)] the seeded paywall never presented")
        sleep(2)
        let guarantee = element(app, "No commitment")
        let lastChip = element(app, "Night readings")
        let cta = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Continue")).firstMatch
        XCTAssertTrue(guarantee.exists && cta.exists, "[\(paywallId)] CONTROL: the pinned guarantee row and the CTA are drawn")
        let window = app.windows.firstMatch.frame
        let rest = (headline: headline.frame, guarantee: guarantee.frame, chip: lastChip.exists ? lastChip.frame : .zero, cta: cta.frame)
        NSLog("[pinned-cta-walk] \(paywallId) rest: window=\(window) headline=\(rest.headline) guarantee=\(rest.guarantee) lastChip=\(rest.chip) cta=\(rest.cta)")
        shot(app, "\(paywallId)-1-rest")

        // 2. To the end.
        let movedUp = swipeUntilStill(app, up: true, anchor: headline, log: paywallId)
        let endHeadline = headline.frame, endChip = lastChip.frame, endGuarantee = guarantee.frame
        NSLog("[pinned-cta-walk] \(paywallId) end: movedUp=\(movedUp) headline=\(endHeadline) lastChip=\(endChip) guarantee=\(endGuarantee) "
              + "chipBottom-guaranteeTop=\(f(endChip.maxY - endGuarantee.minY))")
        shot(app, "\(paywallId)-2-end")
        XCTAssertGreaterThan(movedUp, 0, "[\(paywallId)] 🔴 a swipe up scrolls the body (headline \(f(rest.headline.minY)) -> \(f(endHeadline.minY)))")
        XCTAssertLessThan(endHeadline.minY, rest.headline.minY - 40, "[\(paywallId)] the body scrolled by more than a nudge")
        XCTAssertTrue(lastChip.exists, "[\(paywallId)] the last chip exists")
        XCTAssertLessThanOrEqual(endChip.maxY, endGuarantee.minY,
                                 "[\(paywallId)] 🔴 scrolled to the end, the last chip ends above the pinned group (chip bottom \(f(endChip.maxY)), group top \(f(endGuarantee.minY)))")
        XCTAssertEqual(endGuarantee.minY, rest.guarantee.minY, accuracy: 1, "[\(paywallId)] the pinned group did not move")

        // 3. And back.
        let movedDown = swipeUntilStill(app, up: false, anchor: headline, log: paywallId)
        let back = headline.frame
        NSLog("[pinned-cta-walk] \(paywallId) back: movedDown=\(movedDown) headline=\(back)")
        shot(app, "\(paywallId)-3-back")
        XCTAssertEqual(back.minY, rest.headline.minY, accuracy: 2, "[\(paywallId)] a swipe down brings the top back")

        // 4. Buy.
        session.clearTransactions()
        cta.tap()
        var bought: [String] = []
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline && bought.isEmpty {
            bought = session.allTransactions().map(\.productIdentifier)
            if bought.isEmpty { Thread.sleep(forTimeInterval: 0.5) }
        }
        NSLog("[pinned-cta-walk] \(paywallId) cta bought: \(bought)")
        shot(app, "\(paywallId)-4-after-cta")
        XCTAssertEqual(bought, ["premium_annual"], "[\(paywallId)] the CTA buys the default plan through StoreKit")
        app.terminate()
    }

    private func session() throws -> SKTestSession {
        guard let url = Bundle(for: Self.self).url(forResource: "Products", withExtension: "storekit") else {
            throw XCTSkip("Products.storekit is not in the UI-test bundle")
        }
        let s = try SKTestSession(contentsOf: url)
        s.resetToDefaultState(); s.disableDialogs = true; s.clearTransactions()
        return s
    }

    func testImagePage() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("SKTestSession needs iOS 17") }
        let s = try session(); defer { s.clearTransactions() }
        try walk("pinned_cta_image", session: s)
    }

    func testVideoPage() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("SKTestSession needs iOS 17") }
        let s = try session(); defer { s.clearTransactions() }
        try walk("pinned_cta_video", session: s)
    }

    func testControlColourPage() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("SKTestSession needs iOS 17") }
        let s = try session(); defer { s.clearTransactions() }
        try walk("pinned_cta_colour", session: s)
    }
}
