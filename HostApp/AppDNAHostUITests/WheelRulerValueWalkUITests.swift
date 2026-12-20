// WheelRulerValueWalkUITests.swift — the date wheel, the measurement ruler and the text-option wheel, OPERATED on the
// simulator: each is dragged like a finger, the value it shows is read back before and after, and the stored answers
// are read from the host's raw bucket at the end.
//
// Synthetic flow (`WalkFlows/wheel-ruler-walk.json`), one authored look per step:
//   date  — `date_wheel_picker`: day-month-year order, full month names, capsule band, packed columns 24 apart,
//           an opaque band colour (#FFC0FF), a 33pt row pitch curved at 20°;
//   ruler — measurement `wheel_picker` (ruler): a shaded passed side (#C8F0D2), grey minor / magenta major ticks
//           every 10, 1pt ticks 22/48 tall at a 10pt pitch, a heavy unit, a 3 x 70 blue needle;
//   pick  — `input_select` with `display_style: wheel`.
// The pixel counts read the simulator's own screenshot inside the element's frame, so they are what the phone drew.
import XCTest

final class WheelRulerValueWalkUITests: XCTestCase {
    static let flowId = "wheel_ruler_walk_flow"
    static let shotDir = "/tmp/blk-proofs-wheel-shots"
    private var screenPoints: CGFloat = 393

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: Self.shotDir, withIntermediateDirectories: true)
    }

    @discardableResult
    private func shot(_ name: String) -> XCUIScreenshot {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: "\(Self.shotDir)/\(name).png"))
        return s
    }

    /// Pixels within `tol` of (r, g, b) inside `frame` (points) of the screenshot.
    private func count(_ s: XCUIScreenshot, in frame: CGRect, _ r: Int, _ g: Int, _ b: Int, tol: Int = 10) -> Int {
        guard let cg = s.image.cgImage else { return -1 }
        let w = cg.width, h = cg.height
        let scale = CGFloat(w) / screenPoints
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let x0 = max(0, Int(frame.minX * scale)), x1 = min(w, Int(frame.maxX * scale))
        let y0 = max(0, Int(frame.minY * scale)), y1 = min(h, Int(frame.maxY * scale))
        var n = 0
        guard x0 < x1, y0 < y1 else { return 0 }
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * w + x) * 4
                if abs(Int(px[i]) - r) <= tol, abs(Int(px[i + 1]) - g) <= tol, abs(Int(px[i + 2]) - b) <= tol { n += 1 }
            }
        }
        return n
    }

    private func drag(_ e: XCUIElement, dx: CGFloat, dy: CGFloat) {
        let start = e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)),
                    withVelocity: .slow, thenHoldForDuration: 0.4)
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func value(_ e: XCUIElement) -> String { (e.value as? String) ?? "" }

    func testEachWheelAndTheRulerChangeValueWhenDraggedAndStoreIt() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "wheel-ruler-walk", "-appdnaFlow", Self.flowId, "-appdnaLogLevel", "debug"]
        app.launch()
        screenPoints = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Pick a date"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the seeded flow never presented")

        // ── date wheel ──────────────────────────────────────────────────────────────────────────────
        Thread.sleep(forTimeInterval: 2.0)
        try? app.debugDescription.write(toFile: "\(Self.shotDir)/tree-date.txt", atomically: true, encoding: .utf8)
        // each column is a scroll view named for its part (the column wrappers all carry the wheel's identifier)
        let day = app.scrollViews["Day"]
        let month = app.scrollViews["Month"]
        let year = app.scrollViews["Year"]
        XCTAssertTrue(day.waitForExistence(timeout: 10) && month.exists && year.exists, "three date columns")
        Thread.sleep(forTimeInterval: 1.0)
        let d0 = (value(day), value(month), value(year))
        let s1 = shot("blk-ios-01-date-before")
        let wheel = CGRect(x: 0, y: day.frame.minY, width: screenPoints, height: day.frame.height)
        NSLog("WHEELWALK date before day=\(d0.0) month=\(d0.1) year=\(d0.2) frames day=\(day.frame) month=\(month.frame) year=\(year.frame) wheel=\(wheel)")
        // day | month | year, full month names
        XCTAssertLessThan(day.frame.midX, month.frame.midX, "day left of month")
        XCTAssertLessThan(month.frame.midX, year.frame.midX, "month left of year")
        XCTAssertEqual(d0.1, "January", "full month name on 2000-01-01")
        // packed columns, 24pt apart, centred in the wheel
        let gap1 = month.frame.minX - day.frame.maxX, gap2 = year.frame.minX - month.frame.maxX
        NSLog("WHEELWALK packed gaps \(gap1) \(gap2) left=\(day.frame.minX - wheel.minX) right=\(wheel.maxX - year.frame.maxX)")
        XCTAssertEqual(gap1, 24, accuracy: 1.5, "packed gap day-month")
        XCTAssertEqual(gap2, 24, accuracy: 1.5, "packed gap month-year")
        XCTAssertEqual(day.frame.minX - wheel.minX, wheel.maxX - year.frame.maxX, accuracy: 2, "group centred")
        // the authored band colour is what the phone draws
        let band = count(s1, in: wheel, 0xFF, 0xC0, 0xFF)
        NSLog("WHEELWALK band #FFC0FF px=\(band)")
        XCTAssertGreaterThan(band, 2000, "band drawn in the authored colour")

        // operate: drag each column up by about three rows
        drag(day, dx: 0, dy: -99)
        drag(month, dx: 0, dy: -66)
        drag(year, dx: 0, dy: 66)
        let d1 = (value(day), value(month), value(year))
        shot("blk-ios-02-date-after")
        NSLog("WHEELWALK date after day=\(d1.0) month=\(d1.1) year=\(d1.2)")
        XCTAssertNotEqual(d1.0, d0.0, "day changed by a drag")
        XCTAssertNotEqual(d1.1, d0.1, "month changed by a drag")
        XCTAssertNotEqual(d1.2, d0.2, "year changed by a drag")
        XCTAssertGreaterThan(d1.1.count, 3, "month still a full name after the drag: \(d1.1)")
        app.buttons["Continue"].tap()

        // ── ruler ───────────────────────────────────────────────────────────────────────────────────
        XCTAssertTrue(app.staticTexts["Pick a weight"].waitForExistence(timeout: 10), "ruler step")
        Thread.sleep(forTimeInterval: 1.5)
        try? app.debugDescription.write(toFile: "\(Self.shotDir)/tree-ruler.txt", atomically: true, encoding: .utf8)
        let needle = app.descendants(matching: .any)["measurement.ruler_needle"]
        let fill = app.descendants(matching: .any)["measurement.ruler_fill"]
        XCTAssertTrue(needle.waitForExistence(timeout: 10), "the ruler needle")
        Thread.sleep(forTimeInterval: 1.0)
        let texts0 = app.staticTexts.allElementsBoundByIndex.map(\.label)
        let s3 = shot("blk-ios-03-ruler-before")
        NSLog("WHEELWALK ruler before texts=\(texts0) needle=\(needle.frame) fill=\(fill.exists ? fill.frame : .zero)")
        // a 3 x 70 needle
        XCTAssertEqual(needle.frame.width, 3, accuracy: 0.6, "needle width")
        XCTAssertEqual(needle.frame.height, 70, accuracy: 1, "needle length")
        let band2 = CGRect(x: 0, y: needle.frame.minY, width: screenPoints, height: needle.frame.height)
        // the passed side shaded; only to the needle's left
        let leftHalf = CGRect(x: band2.minX, y: band2.minY, width: needle.frame.minX - band2.minX, height: band2.height)
        let rightHalf = CGRect(x: needle.frame.maxX + 1, y: band2.minY, width: band2.maxX - needle.frame.maxX - 1, height: band2.height)
        let fillL = count(s3, in: leftHalf, 0xC8, 0xF0, 0xD2), fillR = count(s3, in: rightHalf, 0xC8, 0xF0, 0xD2)
        NSLog("WHEELWALK ruler fill left=\(fillL) right=\(fillR)")
        XCTAssertGreaterThan(fillL, 5000, "tape shaded left of the needle")
        XCTAssertLessThan(fillR, fillL / 20, "not shaded right of the needle")
        // magenta major ticks, authored tick geometry (tall majors), needle colour
        let major = count(s3, in: band2, 0xFF, 0x00, 0xFF, tol: 30), minor = count(s3, in: band2, 0x7D, 0x7D, 0x7D, tol: 12)
        let blue = count(s3, in: needle.frame.insetBy(dx: -2, dy: 0), 0, 0, 0xFF, tol: 30)
        NSLog("WHEELWALK ruler major(magenta)=\(major) minor(grey)=\(minor) needle(blue)=\(blue)")
        XCTAssertGreaterThan(major, 50, "major ticks drawn magenta")
        XCTAssertGreaterThan(minor, 50, "minor ticks grey")
        XCTAssertGreaterThan(blue, 300, "needle drawn")

        // operate: drag the tape left by ~10 ticks
        // a finger's flick: a press-and-hold before the move reads as a long press and leaves the tape where it is
        let tape = app.scrollViews.allElementsBoundByIndex.first { $0.frame.height < 200 && $0.frame.intersects(needle.frame) } ?? needle
        let c = tape.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        c.press(forDuration: 0.01, thenDragTo: c.withOffset(CGVector(dx: -120, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 2.0)
        let texts1 = app.staticTexts.allElementsBoundByIndex.map(\.label)
        let s4 = shot("blk-ios-04-ruler-after")
        NSLog("WHEELWALK ruler after texts=\(texts1)")
        XCTAssertNotEqual(texts0, texts1, "the ruler's shown value changed by a drag")
        let fillL2 = count(s4, in: leftHalf, 0xC8, 0xF0, 0xD2)
        NSLog("WHEELWALK ruler fill after drag left=\(fillL2)")
        XCTAssertGreaterThan(fillL2, 5000, "still shaded after the drag")
        app.buttons["Continue"].tap()

        // ── text-option wheel ───────────────────────────────────────────────────────────────────────
        XCTAssertTrue(app.staticTexts["Pick a remedy"].waitForExistence(timeout: 10), "pick step")
        Thread.sleep(forTimeInterval: 1.5)
        try? app.debugDescription.write(toFile: "\(Self.shotDir)/tree-pick.txt", atomically: true, encoding: .utf8)
        let sel = app.descendants(matching: .any)["select_wheel"]
        XCTAssertTrue(sel.waitForExistence(timeout: 10), "a text-option wheel is drawn")
        Thread.sleep(forTimeInterval: 1.0)
        let w0 = value(sel)
        shot("blk-ios-05-pick-before")
        drag(sel, dx: 0, dy: -60)
        let w1 = value(sel)
        shot("blk-ios-06-pick-after")
        NSLog("WHEELWALK pick before=\(w0) after=\(w1)")
        XCTAssertEqual(w0, "Select", "opens on the placeholder")
        XCTAssertNotEqual(w1, w0, "the wheel moved by a drag")
        // and to the last option
        drag(sel, dx: 0, dy: -200)
        let w2 = value(sel)
        shot("blk-ios-07-pick-last")
        NSLog("WHEELWALK pick last=\(w2)")
        app.buttons["Continue"].tap()

        XCTAssertTrue(app.staticTexts["Walk finished"].waitForExistence(timeout: 10), "reached the end")
        app.buttons["Finish"].tap()
        let raw = app.staticTexts["host.responsesRaw"]
        XCTAssertTrue(raw.waitForExistence(timeout: 10))
        NSLog("WHEELWALK responses=\(raw.label)")
        XCTAssertFalse(raw.label.contains("2000-01-01"), "the stored date is the dragged one: \(raw.label)")
        XCTAssertTrue(raw.label.contains("\"remedy\""), raw.label)
        XCTAssertTrue(raw.label.contains("\"weight\""), raw.label)
        XCTAssertFalse(raw.label.contains("\"weight\":77,"), "the stored weight is the dragged one: \(raw.label)")
        shot("blk-ios-08-responses")
    }

    /// The ruler alone, operated four ways a finger can: a flick, a fast drag, a slow drag, and a swipe on the tape.
    func testRulerDragVariants() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "wheel-ruler-walk", "-appdnaFlow", Self.flowId, "-appdnaLogLevel", "debug"]
        app.launch()
        screenPoints = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30))
        var presented = false
        for _ in 0..<12 where !presented { app.buttons["host.onboarding"].tap(); presented = app.staticTexts["Pick a date"].waitForExistence(timeout: 5) }
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Pick a weight"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        let needle = app.descendants(matching: .any)["measurement.ruler_needle"]
        let tape = app.scrollViews.allElementsBoundByIndex.first { $0.frame.height < 200 && $0.frame.intersects(needle.frame) }
        NSLog("RULERVAR tape=\(String(describing: tape?.frame))")
        func shown() -> String { app.staticTexts.allElementsBoundByIndex.prefix(3).map(\.label).joined(separator: "|") }
        NSLog("RULERVAR start \(shown())")
        guard let t = tape else { XCTFail("no tape"); return }
        let c = t.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        c.press(forDuration: 0.01, thenDragTo: c.withOffset(CGVector(dx: -120, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 2); NSLog("RULERVAR after fast drag \(shown())"); shot("blk-ios-r1-fast")
        c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: -150, dy: 0)), withVelocity: 300, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 2); NSLog("RULERVAR after 300pt/s drag \(shown())"); shot("blk-ios-r2-medium")
        t.swipeLeft()
        Thread.sleep(forTimeInterval: 2.5); NSLog("RULERVAR after swipeLeft \(shown())"); shot("blk-ios-r3-swipe")
        t.swipeRight(velocity: .slow)
        Thread.sleep(forTimeInterval: 2.5); NSLog("RULERVAR after slow swipeRight \(shown())"); shot("blk-ios-r4-swiperight")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Pick a remedy"].waitForExistence(timeout: 10))
        app.buttons["Continue"].tap()
        if app.staticTexts["Walk finished"].waitForExistence(timeout: 5) { app.buttons["Finish"].tap() }
        let raw = app.staticTexts["host.responsesRaw"]
        if raw.waitForExistence(timeout: 10) { NSLog("RULERVAR responses=\(raw.label)") }
    }
}
