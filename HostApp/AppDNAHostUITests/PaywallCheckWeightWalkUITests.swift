// PaywallCheckWeightWalkUITests.swift — #2795, walked on the simulator.
//
// Owner decision (17 Dec): the check is drawn as a stroked path at the features section's `icon_weight`. The bundled
// synthetic paywall (`WalkFlows/check-weight-walk-paywalls.json`) has four one-row features sections whose `icon:
// "check"` items are tinted green (thin), blue (regular), red (bold) and orange (unset), and two award laurels: purple
// with `laurel_size` 80 and teal unset. The paywall is captured and measured off the pixels (a check's ink grows with
// its weight; the big laurel is 80/44 the default's height), then operated: a feature row tapped, the page scrolled
// down and back, and the paywall closed.
import XCTest

final class PaywallCheckWeightWalkUITests: XCTestCase {
    static let shotDir = "/tmp/check-weight-walk-shots"

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: Self.shotDir, withIntermediateDirectories: true)
    }

    private func shot(_ name: String) -> XCUIScreenshot {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: "\(Self.shotDir)/\(name).png"))
        return s
    }

    /// Pixels within `tol` of `rgb`, and their bounding box in points.
    static func ink(_ s: XCUIScreenshot, _ rgb: (Int, Int, Int), tol: Int = 60) -> (count: Int, box: CGRect?) {
        guard let cg = s.image.cgImage else { return (0, nil) }
        let w = cg.width, h = cg.height, scale = CGFloat(w) / s.image.size.width
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, nil) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var n = 0, x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4
            if abs(Int(px[i]) - rgb.0) <= tol, abs(Int(px[i + 1]) - rgb.1) <= tol, abs(Int(px[i + 2]) - rgb.2) <= tol {
                n += 1; x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            }
        } }
        return (n, x1 >= 0 ? CGRect(x: CGFloat(x0) / scale, y: CGFloat(y0) / scale, width: CGFloat(x1 - x0 + 1) / scale, height: CGFloat(y1 - y0 + 1) / scale) : nil)
    }

    func testTheChecksAreDrawnAtTheirWeightAndTheLaurelAtItsSize() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedPaywalls", "check-weight-walk-paywalls", "-appdnaPaywall", "check_weight_walk_pw", "-appdnaLogLevel", "debug"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        let title = app.staticTexts["Check weight paywall"]
        var shown = false
        for _ in 0..<12 where !shown {
            if app.buttons["host.paywall"].exists && app.buttons["host.paywall"].isHittable { app.buttons["host.paywall"].tap() }
            shown = title.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(shown, "the seeded paywall never presented")
        sleep(2)
        let s = shot("1-paywall")
        let thin = Self.ink(s, (0, 192, 0)), regular = Self.ink(s, (0, 0, 255)), bold = Self.ink(s, (255, 0, 0)), unset = Self.ink(s, (255, 140, 0))
        let big = Self.ink(s, (128, 0, 255), tol: 50), def = Self.ink(s, (0, 160, 160), tol: 50)
        NSLog("CHKWALK thin=\(thin.count) regular=\(regular.count) bold=\(bold.count) unset=\(unset.count) laurelBig=\(String(describing: big.box)) laurelDefault=\(String(describing: def.box))")
        XCTAssertGreaterThan(thin.count, 20, "CONTROL: the thin check is seen")
        XCTAssertGreaterThan(unset.count, 20, "CONTROL: the unset check (today's glyph) is seen")
        XCTAssertGreaterThan(Double(regular.count), Double(thin.count) * 1.25, "regular is heavier than thin")
        XCTAssertGreaterThan(Double(bold.count), Double(regular.count) * 1.25, "bold is heavier than regular")
        if let b = big.box, let d = def.box {
            XCTAssertEqual(b.height / d.height, 80.0 / 44.0, accuracy: 0.12, "laurel_size 80 draws the laurel 80/44 as tall (\(b) vs \(d))")
        } else { XCTFail("the laurels are not both drawn") }

        // Operate: tap a feature row, scroll down and back, close.
        let row = app.staticTexts["Synthetic bold check row"]
        XCTAssertTrue(row.exists, "the bold row is drawn")
        row.tap(); sleep(1)
        XCTAssertTrue(title.exists, "a feature row tap keeps the paywall up")
        let before = row.frame.minY
        app.swipeUp(); sleep(1); _ = shot("2-scrolled")
        let after = row.exists ? row.frame.minY : -1
        NSLog("CHKWALK scroll row y \(before) -> \(after)")
        app.swipeDown(); sleep(1); _ = shot("3-back")
        let close = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "xmark", "close")).firstMatch
        if close.exists { close.tap() } else { app.swipeDown() }
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 20), "the paywall closed back to the host")
        let events = app.staticTexts["host.lastEvents"]
        if events.waitForExistence(timeout: 5) { NSLog("CHKWALK events: \(events.label)") }
    }
}
