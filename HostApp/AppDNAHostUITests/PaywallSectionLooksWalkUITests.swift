// PaywallSectionLooksWalkUITests.swift
//
// TWO PAYWALL LOOKS, OPERATED ON THE SIMULATOR.
//
//   1. A `segmented_toggle`'s selected price line takes the plans section's authored price colour
//      (`style.elements.price.text_style.color`), as Android and the console draw it; unauthored, the page ink.
//   2. In a `single_hero` section, the hero card draws the selected (accent) border only while it is the selection:
//      after "More options" and another plan, the hero takes the unselected border and the chosen card the accent.
//
// Serverless: `-appdnaSeedPaywalls od-paywall-walk` writes three synthetic paywalls into the SDK's cache. Colours are
// chosen to appear nowhere else on screen (#FF0000 price, #FF6A00 selected border, #1E90FF unselected border), so
// pixels can be counted. The CTA is tapped on each and the StoreKit test session must record the plan chosen.
//
// Every step saves an attachment and a frame to the Mac's /tmp/od1218-walk-shots/.
import XCTest
import StoreKitTest

final class PaywallSectionLooksWalkUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func storeSession() throws -> SKTestSession {
        guard let url = Bundle(for: Self.self).url(forResource: "Products", withExtension: "storekit") else {
            throw XCTSkip("Products.storekit is not in the UI-test bundle")
        }
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState(); session.disableDialogs = true; session.clearTransactions()
        return session
    }

    private func shot(_ app: XCUIApplication, _ name: String) -> UIImage {
        let s = app.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        let dir = URL(fileURLWithPath: "/tmp/od1218-walk-shots")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? s.pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
        return s.image
    }

    private func waitUntil(_ timeout: TimeInterval, _ cond: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end { if cond() { return true }; Thread.sleep(forTimeInterval: 0.25) }
        return cond()
    }

    private func open(_ id: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedPaywalls", "od-paywall-walk", "-appdnaPaywall", id, "-appdnaLogLevel", "debug",
                               "-appdnaProbeStore", "premium_annual"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30))
        // Purchase-free warm-up: wait until the StoreKit session serves the product to the app, so the CTA's tap is not
        // raced by a store that is not up yet (the first test in a process otherwise records no purchase).
        let probe = app.staticTexts["host.storeProducts"]
        XCTAssertTrue(probe.waitForExistence(timeout: 15))
        XCTAssertTrue(waitUntil(30) { probe.label.hasPrefix("store:1") }, "[\(id)] the session serves the product (probe: \(probe.label))")
        let title = app.staticTexts["Synthetic walk \(id)"]
        var shown = false
        for _ in 0..<12 where !shown {
            if app.buttons["host.paywall"].exists && app.buttons["host.paywall"].isHittable { app.buttons["host.paywall"].tap() }
            shown = title.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(shown, "[\(id)] the seeded paywall never presented")
        sleep(2)
        return app
    }

    private func pixels(_ image: UIImage, in rect: CGRect, _ match: (Int, Int, Int) -> Bool) -> Int {
        guard let cg = image.cgImage else { return 0 }
        let w = cg.width, h = cg.height, s = image.scale
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        _ = bytes.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let r = CGRect(x: rect.minX * s, y: rect.minY * s, width: rect.width * s, height: rect.height * s)
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard !r.isNull, r.width >= 1, r.height >= 1 else { return 0 }
        var n = 0
        for y in Int(r.minY)..<Int(r.maxY) { for x in Int(r.minX)..<Int(r.maxX) {
            let i = (y * w + x) * 4
            if match(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2])) { n += 1 }
        } }
        return n
    }
    private let red: (Int, Int, Int) -> Bool = { r, g, b in r > 200 && g < 70 && b < 70 }
    private let dark: (Int, Int, Int) -> Bool = { r, g, b in 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b) < 115 }
    private let orange: (Int, Int, Int) -> Bool = { r, g, b in r > 220 && abs(g - 106) < 45 && b < 80 }
    private let blue: (Int, Int, Int) -> Bool = { r, g, b in b > 180 && b > r + 60 && b > g + 20 }

    private func cta(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Subscribe")).firstMatch
    }

    private func bought(_ session: SKTestSession, _ product: String, retap: XCUIElement? = nil) -> Bool {
        let ok = { session.allTransactions().contains { $0.state == .purchased && $0.productIdentifier == product } }
        if waitUntil(15, ok) { return true }
        // The first purchase in a fresh test process is sometimes not recorded by the StoreKit test session (measured on
        // this simulator, 13 and 18 Dec); one more tap on the same CTA is what a user would do, and is logged.
        guard let retap, retap.exists else { return waitUntil(15, ok) }
        NSLog("[od-walk] no transaction after 15 s: tapping the CTA once more")
        retap.tap()
        return waitUntil(30, ok)
    }

    // MARK: - 1. The segmented price line's colour

    @available(iOS 17.0, *)
    func testTheSegmentedPriceLineTakesTheSectionPriceColour() throws {
        let session = try storeSession(); defer { session.clearTransactions() }
        let app = open("od_price_red")
        let price = app.staticTexts["paywall.segmented.price"]
        XCTAssertTrue(price.waitForExistence(timeout: 5), "no segmented price line")
        var img = shot(app, "price-red-01-monthly")
        let r1 = pixels(img, in: price.frame, red)
        NSLog("[od-walk] red price line \(price.label) frame=\(price.frame) red=\(r1)")
        XCTAssertGreaterThan(r1, 100, "the selected price is not drawn in the authored #FF0000")
        // Operate: pick the other plan on the native segmented control, the line follows, still red.
        let annualSegment = app.buttons["Annual plan"].firstMatch
        XCTAssertTrue(annualSegment.exists, "no Annual segment")
        annualSegment.tap(); sleep(1)
        XCTAssertTrue(waitUntil(3) { price.label.contains("49.99") }, "the line did not follow the pick: \(price.label)")
        img = shot(app, "price-red-02-annual")
        let r2 = pixels(img, in: price.frame, red)
        NSLog("[od-walk] red price line \(price.label) red=\(r2)")
        XCTAssertGreaterThan(r2, 100)
        cta(app).tap()
        XCTAssertTrue(bought(session, "premium_annual"), "the CTA did not buy the plan picked: \(session.allTransactions().map(\.productIdentifier))")
        _ = shot(app, "price-red-03-bought")
        app.terminate()

        // Control: unauthored, the same line is the dark page ink and nothing red.
        let plain = open("od_price_plain")
        let p2 = plain.staticTexts["paywall.segmented.price"]
        XCTAssertTrue(p2.waitForExistence(timeout: 5))
        let img2 = shot(plain, "price-plain-01")
        let pr = pixels(img2, in: p2.frame, red), pd = pixels(img2, in: p2.frame, dark)
        NSLog("[od-walk] plain price line red=\(pr) dark=\(pd)")
        XCTAssertLessThan(pr, 10, "an unauthored price line is red")
        XCTAssertGreaterThan(pd, 100, "control: the unauthored price line is not the dark page ink")
    }

    // MARK: - 2. The single_hero border follows the selection

    @available(iOS 17.0, *)
    func testTheHeroBorderFollowsTheSelection() throws {
        let session = try storeSession(); defer { session.clearTransactions() }
        let app = open("od_hero")
        func card(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT (label BEGINSWITH[c] %@)", label, "Subscribe")).firstMatch
        }
        /// Orange / blue pixels in 6-pt bands on the card's left and right edges, lower 60% (clear of the circle).
        func edges(_ img: UIImage, _ f: CGRect) -> (orange: Int, blue: Int) {
            let y = f.minY + f.height * 0.4, h = f.height * 0.6 - 4
            let l = CGRect(x: f.minX - 3, y: y, width: 6, height: h), r = CGRect(x: f.maxX - 3, y: y, width: 6, height: h)
            return (pixels(img, in: l, orange) + pixels(img, in: r, orange), pixels(img, in: l, blue) + pixels(img, in: r, blue))
        }
        let hero = card("Monthly plan")
        XCTAssertTrue(hero.waitForExistence(timeout: 5), "no hero card")
        var img = shot(app, "hero-01-hero-selected")
        let e0 = edges(img, hero.frame)
        NSLog("[od-walk] hero selected frame=\(hero.frame) \(e0)")
        XCTAssertGreaterThan(e0.orange, 20, "control: the selected hero's accent border is not seen")

        let more = app.buttons["More options"]
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More options toggle")
        more.tap(); sleep(1)
        let annual = card("Annual plan")
        XCTAssertTrue(annual.waitForExistence(timeout: 5), "the other plan did not appear")
        annual.tap(); sleep(1)
        XCTAssertTrue(waitUntil(3) { annual.isSelected }, "Annual did not take the selection")
        img = shot(app, "hero-02-annual-chosen")
        let eh = edges(img, hero.frame), ea = edges(img, annual.frame)
        NSLog("[od-walk] after Annual: hero=\(hero.frame) \(eh) annual=\(annual.frame) \(ea)")
        XCTAssertLessThan(eh.orange, 5, "the hero kept the accent border after Annual was chosen")
        XCTAssertGreaterThan(eh.blue, 10, "the hero does not draw the unselected border")
        XCTAssertGreaterThan(ea.orange, 20, "the chosen plan does not draw the accent border")
        // The hero's unstyled price leaves the accent too: no orange inside the hero card (border and circle excluded).
        let inner = CGRect(x: hero.frame.minX + 6, y: hero.frame.minY + 6, width: hero.frame.width - 64, height: hero.frame.height - 12)
        let priceOrange = pixels(img, in: inner, orange)
        NSLog("[od-walk] hero interior orange after Annual = \(priceOrange)")
        XCTAssertLessThan(priceOrange, 20, "the hero price kept the accent after Annual was chosen")

        // And back: tapping the hero gives it the accent again.
        hero.tap(); sleep(1)
        img = shot(app, "hero-03-hero-again")
        let eb = edges(img, hero.frame)
        NSLog("[od-walk] hero re-selected \(eb)")
        XCTAssertGreaterThan(eb.orange, 20, "the hero did not take the accent back when re-selected")

        annual.tap(); sleep(1)
        cta(app).tap()
        XCTAssertTrue(bought(session, "premium_annual", retap: cta(app)), "the CTA did not buy the plan chosen: \(session.allTransactions().map(\.productIdentifier))")
        _ = shot(app, "hero-04-bought")
    }
}
