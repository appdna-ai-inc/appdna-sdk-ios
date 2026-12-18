// ImageHeightMaxWalkUITests.swift — #3477, walked on the simulator.
//
// Owner decision (17 Dec): an image block's `height` is a MAXIMUM that keeps the picture's proportions. The bundled
// synthetic flow (`WalkFlows/image-height-walk.json`) draws an 8:1 magenta banner (800 x 100, `height` 100) and a 3:2
// cyan photo (600 x 400, `height` 200) in the TOP zone, then the same banner on a step whose blocks are all in the
// CENTER zone (which proposes a height to its children), then an end step. Every screen is captured and measured off
// the pixels; every button is tapped, and the flow is walked to its end.
//   expected: banner = column wide and column / 8 tall in BOTH zones; photo = column wide and 200 tall (cropped).
//   before the fix: the centre-zone banner was 99 pt tall on iOS (the top zone 41).
import XCTest

final class ImageHeightMaxWalkUITests: XCTestCase {
    static let shotDir = "/tmp/image-height-walk-shots"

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

    /// The bounding box, in points, of the pixels within `tol` of `rgb`, or nil.
    static func box(_ s: XCUIScreenshot, _ rgb: (Int, Int, Int), tol: Int = 40) -> CGRect? {
        guard let cg = s.image.cgImage else { return nil }
        let w = cg.width, h = cg.height, scale = CGFloat(w) / s.image.size.width
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4
            if abs(Int(px[i]) - rgb.0) <= tol, abs(Int(px[i + 1]) - rgb.1) <= tol, abs(Int(px[i + 2]) - rgb.2) <= tol {
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            }
        } }
        guard x1 >= 0 else { return nil }
        return CGRect(x: CGFloat(x0) / scale, y: CGFloat(y0) / scale, width: CGFloat(x1 - x0 + 1) / scale, height: CGFloat(y1 - y0 + 1) / scale)
    }

    private func waitForBox(_ name: String, _ rgb: (Int, Int, Int)) -> (CGRect?, XCUIScreenshot) {
        var s = shot(name)
        for _ in 0..<20 { if Self.box(s, rgb) != nil { break }; sleep(1); s = shot(name) }
        sleep(1); s = shot(name)
        return (Self.box(s, rgb), s)
    }

    func testTheHeightIsAMaximumThatKeepsThePicturesProportionsOnEveryScreen() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "image-height-walk", "-appdnaFlow", "image_height_walk_flow", "-appdnaLogLevel", "debug"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Top zone banner"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the seeded flow never presented")

        // Screen 1, top zone: the banner and the photo.
        let (banner, s1) = waitForBox("1-top", (255, 0, 255))
        let photo = Self.box(s1, (0, 255, 255))
        NSLog("IMGWALK top banner=\(String(describing: banner)) photo=\(String(describing: photo))")
        if let b = banner {
            XCTAssertEqual(b.height, b.width / 8, accuracy: 3, "top zone: the 8:1 banner keeps its ratio (\(b))")
        } else { XCTFail("top zone: the banner is not drawn") }
        if let p = photo, let b = banner {
            XCTAssertEqual(p.height, 200, accuracy: 3, "top zone: the 3:2 photo stops at its height 200 (\(p))")
            XCTAssertEqual(p.width, b.width, accuracy: 2, "top zone: the photo fills the column, cropped (\(p) vs \(b))")
        } else { XCTFail("top zone: the photo is not drawn") }
        app.buttons["Continue"].firstMatch.tap()

        // Screen 2, centre zone: the same banner.
        XCTAssertTrue(app.staticTexts["Centre zone banner"].waitForExistence(timeout: 10), "the centre-zone step did not open")
        let (centre, _) = waitForBox("2-center", (255, 0, 255))
        NSLog("IMGWALK center banner=\(String(describing: centre))")
        if let c = centre {
            XCTAssertEqual(c.height, c.width / 8, accuracy: 3, "centre zone: the 8:1 banner keeps its ratio (\(c))")
            if let b = banner { XCTAssertEqual(c.width, b.width, accuracy: 2, "centre zone: the same column as the top zone") }
        } else { XCTFail("centre zone: the banner is not drawn") }
        app.buttons["Continue"].firstMatch.tap()

        // Screen 3: the end, and the flow closes on its button.
        XCTAssertTrue(app.staticTexts["Image walk finished"].waitForExistence(timeout: 10), "the end step did not open")
        _ = shot("3-done")
        app.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 15), "the flow did not close back to the host")
        NSLog("IMGWALK done: flow closed")
    }
}
