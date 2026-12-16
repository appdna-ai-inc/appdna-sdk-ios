// Batch3SurveyWalkUITests.swift — bottom-sheet surveys walked on the simulator, every question answered.
// Fixture: `WalkFlows/batch3-walk-surveys.json`.
//
//   p3_sv_sheet — four questions (an emoji scale, a four-option pick, an NPS, a five-option pick) in a bottom sheet:
//     at each question, BEFORE anything is dragged, every option and the Next / Submit button are on screen and
//     hittable; each is answered (the NPS with a 9, a positive score), then Submit shows the positive branch's message
//     before the sheet closes, and the completion is reported.
//   p3_sv_light — one NPS on white in a near-black ink (#10231B): the end labels and "Not now" (renderer-owned
//     secondary text) are drawn no lighter than #64706B, which is 4.5:1 on white; the old 40% mix was #707B76 (4.39:1).
// Screens: /tmp/batch3-sv-shots.
import XCTest

final class Batch3SurveyWalkUITests: XCTestCase {
    static let shotDir = "/tmp/batch3-sv-shots"

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: Self.shotDir, withIntermediateDirectories: true)
    }

    struct Shot {
        let px: [UInt8]; let w: Int; let h: Int; let scale: CGFloat
        /// The darkest pixel (lowest R+G+B) inside `region`, in points.
        func darkest(in region: CGRect) -> (Int, Int, Int) {
            let x0 = max(0, Int(region.minX * scale)), x1 = min(w, Int(region.maxX * scale))
            let y0 = max(0, Int(region.minY * scale)), y1 = min(h, Int(region.maxY * scale))
            var best = (255, 255, 255)
            guard x0 < x1, y0 < y1 else { return best }
            for y in y0..<y1 { for x in x0..<x1 {
                let i = (y * w + x) * 4
                let c = (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
                if c.0 + c.1 + c.2 < best.0 + best.1 + best.2 { best = c }
            } }
            return best
        }
    }

    private var points: CGFloat = 393
    private var screenH: CGFloat = 852

    @discardableResult
    private func shot(_ name: String) -> Shot {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: "\(Self.shotDir)/\(name).png"))
        let cg = s.image.cgImage!
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return Shot(px: px, w: w, h: h, scale: CGFloat(w) / points)
    }

    private func el(_ app: XCUIApplication, _ s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
    }
    private func onScreen(_ e: XCUIElement) -> Bool {
        e.exists && e.isHittable && e.frame.minY >= 0 && e.frame.maxY <= screenH - 20
    }
    private func r(_ b: CGRect) -> String { String(format: "y=%.1f..%.1f", b.minY, b.maxY) }

    private func open(_ id: String, first: String) -> XCUIApplication? {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedSurveys", "batch3-walk-surveys", "-appdnaSurvey", id, "-appdnaLogLevel", "debug"]
        app.launch()
        points = app.frame.width; screenH = app.frame.height
        guard app.staticTexts["host.title"].waitForExistence(timeout: 30) else { XCTFail("host did not launch"); return nil }
        var shown = false
        for _ in 0..<12 where !shown {
            if app.buttons["host.survey"].exists && app.buttons["host.survey"].isHittable { app.buttons["host.survey"].tap() }
            shown = el(app, first).waitForExistence(timeout: 5)
        }
        XCTAssertTrue(shown, "[\(id)] the seeded survey never presented")
        Thread.sleep(forTimeInterval: 1.5)
        return shown ? app : nil
    }

    /// Every named element is on screen and hittable at the question's opening height (nothing dragged).
    private func fits(_ app: XCUIApplication, _ labels: [String], cta: String, tag: String) -> Bool {
        var ok = true
        for l in labels {
            let e = el(app, l)
            NSLog("B3SV [\(tag)] \(l) \(r(e.frame)) hittable=\(e.exists && e.isHittable)")
            if !onScreen(e) { ok = false }
        }
        let b = app.buttons[cta]
        NSLog("B3SV [\(tag)] CTA \(cta) \(r(b.frame)) hittable=\(b.exists && b.isHittable) screenH=\(screenH)")
        if !onScreen(b) { ok = false }
        return ok
    }

    func testFourQuestionSheetFitsEveryQuestionAndThanksOnSubmit() {
        guard let app = open("p3_sv_sheet", first: "How does the synthetic app feel?") else { return }
        shot("sheet-01-q1")
        XCTAssertTrue(fits(app, ["Rough", "Great"], cta: "survey.next", tag: "q1"), "q1 fits at open")
        let faces = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "4", "5"))
        NSLog("B3SV [q1] face buttons=\(faces.count)")
        el(app, "\u{1F60A}").tap(); Thread.sleep(forTimeInterval: 0.6)
        app.buttons["survey.next"].tap()
        XCTAssertTrue(el(app, "Which part do you open most?").waitForExistence(timeout: 6))
        Thread.sleep(forTimeInterval: 1.2)
        shot("sheet-02-q2")
        XCTAssertTrue(fits(app, ["Option alpha", "Option bravo", "Option charlie", "Option delta"], cta: "survey.next", tag: "q2"),
                      "all four options of q2 are on screen at open")
        el(app, "Option delta").tap(); Thread.sleep(forTimeInterval: 0.6)
        app.buttons["survey.next"].tap()
        XCTAssertTrue(el(app, "How likely are you to recommend it?").waitForExistence(timeout: 6))
        Thread.sleep(forTimeInterval: 1.2)
        shot("sheet-03-q3")
        XCTAssertTrue(fits(app, ["0", "10"], cta: "survey.next", tag: "q3"), "the NPS row fits")
        app.buttons.matching(NSPredicate(format: "label == %@", "9")).firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6)
        app.buttons["survey.next"].tap()
        XCTAssertTrue(el(app, "What should come next?").waitForExistence(timeout: 6))
        Thread.sleep(forTimeInterval: 1.2)
        shot("sheet-04-q4")
        XCTAssertTrue(fits(app, ["Choice echo", "Choice foxtrot", "Choice golf", "Choice hotel", "Choice india"], cta: "survey.submit", tag: "q4"),
                      "all five options of q4 and Submit are on screen at open")
        el(app, "Choice golf").tap(); Thread.sleep(forTimeInterval: 0.6)
        app.buttons["survey.submit"].tap()
        let thanks = el(app, "Thanks, that helps.").waitForExistence(timeout: 4)
        shot("sheet-05-thanks")
        NSLog("B3SV [submit] thank-you message shown=\(thanks)")
        XCTAssertTrue(thanks, "Submit shows the positive branch's message before closing")
        let closed = el(app, "Thanks, that helps.").waitForNonExistence(timeout: 12)
        Thread.sleep(forTimeInterval: 1.0)
        let ev = app.staticTexts["host.lastEvents"].exists ? app.staticTexts["host.lastEvents"].label : ""
        NSLog("B3SV [submit] closed=\(closed) events=\(ev.suffix(400))")
        XCTAssertTrue(closed, "the sheet closes after the message")
        XCTAssertTrue(ev.contains("survey_completed") || ev.contains("survey_submitted"), "the completion is reported")
        shot("sheet-06-closed")
        app.terminate()
    }

    func testLightSurveySecondaryTextIsAA() {
        guard let app = open("p3_sv_light", first: "Would you recommend the synthetic app?") else { return }
        let s = shot("light-01")
        var worst = 0
        for l in ["Not likely", "Extremely likely", "Not now"] {
            let e = el(app, l)
            let d = s.darkest(in: e.frame.insetBy(dx: -1, dy: -1))
            NSLog("B3SV [light] \(l) frame=\(e.frame) darkest=\(d)")
            XCTAssertTrue(e.exists, "\(l) is drawn")
            XCTAssertLessThanOrEqual(d.0, 104, "\(l): no lighter than #64706B (R 100); the old 40% mix was #707B76 (R 112)")
            worst = max(worst, d.0)
        }
        let q = el(app, "Would you recommend the synthetic app?")
        let dq = s.darkest(in: q.frame)
        NSLog("B3SV [light] question darkest=\(dq) (control: the harness reads the full ink #10231B)")
        XCTAssertLessThanOrEqual(dq.0, 30, "control: the question is drawn in the full ink")
        // operate: answer and submit, the thank-you shows, then the sheet closes
        app.buttons.matching(NSPredicate(format: "label == %@", "8")).firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6)
        app.buttons["survey.submit"].tap()
        let thanks = el(app, "Thank you!").waitForExistence(timeout: 4)
        shot("light-02-thanks")
        XCTAssertTrue(thanks, "the authored thank-you text shows")
        XCTAssertTrue(el(app, "Thank you!").waitForNonExistence(timeout: 12), "then the sheet closes")
        app.terminate()
    }
}
