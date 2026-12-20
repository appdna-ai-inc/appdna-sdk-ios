// Batch3OnboardingWalkUITests.swift — an onboarding flow walked screen by screen on the simulator, every screen
// operated. Fixture: `WalkFlows/batch3-walk-onboarding.json`; `p3_onb_walk` (authored) and `p3_onb_ctrl` (control)
// differ only in `settings.status_bar_scrim: false` and one published mixed-sign margin (`signed_margin_top: -24`).
//
//   dark    — a #1E3A8A full-bleed step: the top of the screen is the step's own colour (no status-bar band).
//   list    — a numbered list in #0B3D91: its numbers are drawn in the list's full ink; an unstyled input placeholder is
//             #636874 (AA on white); a nickname is typed and read back from the stored answers.
//   margin  — a #FF00FF block published as margin_top 0 + signed_margin_top -24 is pulled up by 24 against the control.
//   loading — a step with auto_advance_seconds AND an auto-advancing checklist loader: the next screen ("Result screen")
//             is shown, not skipped; the loader's unstyled pending rows are #636874.
//   consent — (last, so a gate that never opens stops the walk only after everything else is measured) an Agreement with
//             three consents gates "Agree and continue" (all_selected): tapped with none, with two (it must not
//             advance), then with all three (it advances).
// Screens: /tmp/batch3-onb-shots.
import XCTest

final class Batch3OnboardingWalkUITests: XCTestCase {
    static let shotDir = "/tmp/batch3-onb-shots"

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: Self.shotDir, withIntermediateDirectories: true)
    }

    struct Shot {
        let px: [UInt8]; let w: Int; let h: Int; let scale: CGFloat
        func box(_ hex: UInt32, tol: Int = 12, in region: CGRect? = nil, minPerRow: Int = 1) -> CGRect? {
            let r = Int((hex >> 16) & 0xFF), g = Int((hex >> 8) & 0xFF), b = Int(hex & 0xFF)
            let reg = region ?? CGRect(x: 0, y: 0, width: CGFloat(w) / scale, height: CGFloat(h) / scale)
            let x0 = max(0, Int(reg.minX * scale)), x1 = min(w, Int(reg.maxX * scale))
            let y0 = max(0, Int(reg.minY * scale)), y1 = min(h, Int(reg.maxY * scale))
            var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
            guard x0 < x1, y0 < y1 else { return nil }
            for y in y0..<y1 {
                var hits = 0, rmin = Int.max, rmax = -1
                for x in x0..<x1 {
                    let i = (y * w + x) * 4
                    if abs(Int(px[i]) - r) <= tol, abs(Int(px[i + 1]) - g) <= tol, abs(Int(px[i + 2]) - b) <= tol {
                        hits += 1; rmin = min(rmin, x); rmax = max(rmax, x)
                    }
                }
                if hits >= minPerRow { minY = min(minY, y); maxY = max(maxY, y); minX = min(minX, rmin); maxX = max(maxX, rmax) }
            }
            guard maxX >= 0 else { return nil }
            return CGRect(x: CGFloat(minX) / scale, y: CGFloat(minY) / scale,
                          width: CGFloat(maxX - minX + 1) / scale, height: CGFloat(maxY - minY + 1) / scale)
        }
        func count(_ hex: UInt32, tol: Int = 12, in region: CGRect) -> Int {
            let r = Int((hex >> 16) & 0xFF), g = Int((hex >> 8) & 0xFF), b = Int(hex & 0xFF)
            let x0 = max(0, Int(region.minX * scale)), x1 = min(w, Int(region.maxX * scale))
            let y0 = max(0, Int(region.minY * scale)), y1 = min(h, Int(region.maxY * scale))
            var n = 0
            guard x0 < x1, y0 < y1 else { return 0 }
            for y in y0..<y1 { for x in x0..<x1 {
                let i = (y * w + x) * 4
                if abs(Int(px[i]) - r) <= tol, abs(Int(px[i + 1]) - g) <= tol, abs(Int(px[i + 2]) - b) <= tol { n += 1 }
            } }
            return n
        }
        func rgb(atX x: CGFloat, y: CGFloat) -> (Int, Int, Int) {
            let i = (min(h - 1, Int(y * scale)) * w + min(w - 1, Int(x * scale))) * 4
            return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
        }
    }

    private var points: CGFloat = 393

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

    private func r(_ b: CGRect?) -> String {
        guard let b else { return "nil" }
        return String(format: "x=%.1f y=%.1f w=%.1f h=%.1f", b.minX, b.minY, b.width, b.height)
    }

    private func el(_ app: XCUIApplication, _ s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
    }

    private func walk(_ flowId: String, tag: String) -> [String: CGFloat] {
        var m: [String: CGFloat] = [:]
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "batch3-walk-onboarding", "-appdnaFlow", flowId, "-appdnaLogLevel", "debug"]
        app.launch()
        points = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = el(app, "Scrim walk").waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "[\(tag)] the seeded flow never presented")
        Thread.sleep(forTimeInterval: 1.5)

        // ── dark full-bleed step ──
        let s1 = shot("\(tag)-01-dark")
        let top = s1.rgb(atX: 12, y: 4), mid = s1.rgb(atX: 12, y: 300)
        m["dark.top.dr"] = CGFloat(abs(top.0 - mid.0) + abs(top.1 - mid.1) + abs(top.2 - mid.2))
        NSLog("B3ONB [\(tag)] dark top=\(top) mid=\(mid)")
        app.buttons["Continue"].firstMatch.tap()

        // ── numbered list + placeholder ──
        XCTAssertTrue(el(app, "List walk").waitForExistence(timeout: 8), "[\(tag)] list step")
        Thread.sleep(forTimeInterval: 1.2)
        let s2 = shot("\(tag)-02-list")
        let item = el(app, "Alpha item").frame
        let markerZone = CGRect(x: 0, y: item.minY - 2, width: max(0, item.minX - 1), height: item.height + 4)
        let textZone = item.insetBy(dx: -1, dy: -1)
        m["list.marker.full"] = CGFloat(s2.count(0x0B3D91, tol: 24, in: markerZone))
        m["list.text.full"] = CGFloat(s2.count(0x0B3D91, tol: 24, in: textZone))
        m["list.marker.dim60"] = CGFloat(s2.count(0x6D8BBD, tol: 14, in: markerZone))
        let ph = el(app, "Type a nickname").frame
        m["ph.ink"] = CGFloat(s2.count(0x636874, tol: 18, in: ph.insetBy(dx: -2, dy: -2)))
        m["ph.oldgrey"] = CGFloat(s2.count(0xC4C4C7, tol: 10, in: ph.insetBy(dx: -2, dy: -2)))
        NSLog("B3ONB [\(tag)] list item \(r(item)) marker full=\(m["list.marker.full"]!) dim60=\(m["list.marker.dim60"]!) text full=\(m["list.text.full"]!); placeholder \(r(ph)) ink=\(m["ph.ink"]!) oldgrey=\(m["ph.oldgrey"]!)")
        let field = app.textFields.firstMatch
        if field.waitForExistence(timeout: 3) { field.tap(); field.typeText("Kit") }
        shot("\(tag)-02b-typed")
        app.buttons["Continue"].firstMatch.tap()

        // ── mixed-sign margin ──
        XCTAssertTrue(el(app, "Margin walk").waitForExistence(timeout: 8), "[\(tag)] margin step")
        Thread.sleep(forTimeInterval: 1.2)
        let s4 = shot("\(tag)-04-margin")
        let green = s4.box(0x20C020, tol: 10, minPerRow: 20), mag = s4.box(0xFF00FF, tol: 10, minPerRow: 20), cyan = s4.box(0x00C0FF, tol: 10, minPerRow: 20)
        m["margin.green.maxY"] = green?.maxY ?? -1; m["margin.mag.minY"] = mag?.minY ?? -1; m["margin.mag.maxY"] = mag?.maxY ?? -1
        m["margin.cyan.minY"] = cyan?.minY ?? -1
        NSLog("B3ONB [\(tag)] margin green \(r(green)) magenta \(r(mag)) cyan \(r(cyan))")
        app.buttons["Continue"].firstMatch.tap()

        // ── loading with two auto-advances: the next screen is not skipped ──
        XCTAssertTrue(el(app, "Loading walk").waitForExistence(timeout: 8), "[\(tag)] loading step")
        Thread.sleep(forTimeInterval: 0.6)
        let s5 = shot("\(tag)-05-loading")
        let pending = el(app, "Finishing touches")
        m["load.pending.ink"] = pending.exists ? CGFloat(s5.count(0x636874, tol: 18, in: pending.frame.insetBy(dx: -2, dy: -2))) : -1
        NSLog("B3ONB [\(tag)] loading pending row \(r(pending.frame)) ink=\(m["load.pending.ink"]!)")
        m["result.shown"] = el(app, "Result screen").waitForExistence(timeout: 15) ? 1 : 0
        Thread.sleep(forTimeInterval: 2.5)
        m["result.stayed"] = el(app, "Result screen").exists ? 1 : 0
        shot("\(tag)-06-result")
        NSLog("B3ONB [\(tag)] result shown=\(m["result.shown"]!) still there 2.5s later=\(m["result.stayed"]!)")
        if m["result.shown"] == 1 { app.buttons["Continue"].firstMatch.tap() }

        // ── consents gating the CTA ──
        XCTAssertTrue(el(app, "Consent walk").waitForExistence(timeout: 8), "[\(tag)] consent step")
        Thread.sleep(forTimeInterval: 1.0)
        shot("\(tag)-07-consent")
        let cta = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Agree and continue")).firstMatch
        cta.tap(); Thread.sleep(forTimeInterval: 1.2)
        m["consent.none.held"] = el(app, "Consent walk").exists ? 1 : 0
        el(app, "I accept the terms.").tap(); Thread.sleep(forTimeInterval: 0.5)
        el(app, "I have read the privacy notice.").tap(); Thread.sleep(forTimeInterval: 0.5)
        shot("\(tag)-07b-two-ticked")
        cta.tap(); Thread.sleep(forTimeInterval: 1.2)
        m["consent.two.held"] = el(app, "Consent walk").exists ? 1 : 0
        el(app, "Process the data I log.").tap(); Thread.sleep(forTimeInterval: 0.5)
        shot("\(tag)-07c-all-ticked")
        cta.tap()
        m["consent.all.advanced"] = el(app, "Walk finished").waitForExistence(timeout: 8) ? 1 : 0
        NSLog("B3ONB [\(tag)] consent none.held=\(m["consent.none.held"]!) two.held=\(m["consent.two.held"]!) all.advanced=\(m["consent.all.advanced"]!)")

        XCTAssertTrue(el(app, "Walk finished").waitForExistence(timeout: 4), "[\(tag)] done step")
        shot("\(tag)-08-finished")
        app.buttons["Finish"].firstMatch.tap()
        let raw = app.staticTexts["host.responsesRaw"]
        if raw.waitForExistence(timeout: 10) {
            let s = raw.label.replacingOccurrences(of: " ", with: "")
            NSLog("B3ONB [\(tag)] responses=\(raw.label)")
            m["stored.nick"] = s.contains("\"nick\":\"Kit\"") ? 1 : 0
            m["stored.consents"] = (s.contains("tos") && s.contains("pp") && s.contains("health")) ? 1 : 0
        }
        shot("\(tag)-09-host")
        app.terminate()
        return m
    }

    func testOnboardingBatch3AuthoredAgainstControl() {
        let a = walk("p3_onb_walk", tag: "authored"), c = walk("p3_onb_ctrl", tag: "control")
        NSLog("B3ONB RESULT authored=\(a.sorted { $0.key < $1.key })")
        NSLog("B3ONB RESULT control=\(c.sorted { $0.key < $1.key })")
        for (t, v) in [("authored", a), ("control", c)] {
            XCTAssertLessThan(v["dark.top.dr"] ?? 999, 30, "[\(t)] iOS draws the step colour to the top edge")
            XCTAssertGreaterThan(v["list.text.full"] ?? 0, 20, "[\(t)] the harness sees the list ink on the item text")
            XCTAssertGreaterThan(v["list.marker.full"] ?? 0, 10, "[\(t)] the number is drawn in the list's full ink")
            XCTAssertLessThan(v["list.marker.dim60"] ?? 999, 5, "[\(t)] not at 60%")
            XCTAssertGreaterThan(v["ph.ink"] ?? 0, 10, "[\(t)] the placeholder is #636874")
            XCTAssertEqual(v["consent.none.held"], 1, "[\(t)] no consent: the CTA holds")
            XCTAssertEqual(v["consent.two.held"], 1, "[\(t)] two of three: the CTA holds")
            XCTAssertEqual(v["consent.all.advanced"], 1, "[\(t)] all three: the CTA advances")
            XCTAssertGreaterThan(v["load.pending.ink"] ?? 0, 5, "[\(t)] pending checklist rows are #636874")
            XCTAssertEqual(v["result.shown"], 1, "[\(t)] the screen after the loader is shown")
            XCTAssertEqual(v["result.stayed"], 1, "[\(t)] and not skipped past")
            XCTAssertEqual(v["stored.nick"], 1, "[\(t)] the typed nickname is stored")
            XCTAssertEqual(v["stored.consents"], 1, "[\(t)] the consents are stored")
        }
        XCTAssertEqual((c["margin.mag.minY"] ?? 0) - (a["margin.mag.minY"] ?? 0), 24, accuracy: 2, "signed_margin_top -24 pulls the block up 24")
        XCTAssertEqual((c["margin.cyan.minY"] ?? 0) - (a["margin.cyan.minY"] ?? 0), 24, accuracy: 2, "and the block below follows it")
    }
    /// `p3_row_flow`: a centred row (`row_child_fill: false`) of a #0B3D91 text and an auto-width #C0006A text button
    /// ("Skip"): the pair's ink is centred on the screen, the button is drawn and hittable, and tapping it advances.
    func testRowTextAndAutoTextButtonAreCentredAndTheButtonAdvances() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "batch3-walk-onboarding", "-appdnaFlow", "p3_row_flow", "-appdnaLogLevel", "debug"]
        app.launch()
        points = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = el(app, "Row walk").waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the row flow presented")
        Thread.sleep(forTimeInterval: 1.5)
        let s = shot("row-01")
        let text = s.box(0x0B3D91, tol: 40, in: CGRect(x: 0, y: 120, width: points, height: 300))
        let skip = s.box(0xC0006A, tol: 40, in: CGRect(x: 0, y: 120, width: points, height: 300))
        let left = text?.minX ?? 0, right = skip?.maxX ?? 0
        let mid = (left + right) / 2
        NSLog("B3ONB [row] text \(r(text)) skip \(r(skip)) pair mid=\(mid) screen mid=\(points / 2)")
        XCTAssertNotNil(skip, "the Skip button is drawn")
        XCTAssertEqual(mid, points / 2, accuracy: 8, "the text + Skip pair is centred")
        XCTAssertLessThan((skip?.minX ?? 999) - (text?.maxX ?? 0), 20, "Skip sits right after the text")
        let b = app.buttons.matching(NSPredicate(format: "label == %@", "Skip")).firstMatch
        XCTAssertTrue(b.exists && b.isHittable, "Skip is hittable")
        b.tap()
        XCTAssertTrue(el(app, "Row walk finished").waitForExistence(timeout: 8), "Skip advances")
        shot("row-02-after-skip")
        app.terminate()
    }
    /// `p3_agree_flow`: two agreements on one step, one with `checkbox_size` 32 (#FF00FF outline) and one unset (#00C0FF,
    /// the 22pt control). Both boxes are measured, ticked by tapping, and the stored answers read back. Passes on an SDK that
    /// draws `checkbox_size` (fails on SDK release 2, which draws every box at 22).
    func testAgreementCheckboxSizeIsDrawnAndTicks() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "batch3-walk-onboarding", "-appdnaFlow", "p3_agree_flow", "-appdnaLogLevel", "debug"]
        app.launch()
        points = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = el(app, "Checkbox walk").waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the checkbox flow presented")
        Thread.sleep(forTimeInterval: 1.5)
        let s = shot("agree-01")
        let big = s.box(0xFF00FF, tol: 60), small = s.box(0x00C0FF, tol: 60)
        NSLog("B3ONB [agree] big \(r(big)) small \(r(small))")
        XCTAssertEqual(big?.width ?? 0, 32, accuracy: 1.5, "checkbox_size 32 draws a 32pt box")
        XCTAssertEqual(small?.width ?? 0, 22, accuracy: 1.5, "control: the unset box is 22pt")
        if let big { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: big.midX, dy: big.midY)).tap() }
        if let small { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: small.midX, dy: small.midY)).tap() }
        Thread.sleep(forTimeInterval: 0.8)
        let t = shot("agree-02-ticked")
        let bigFill = big.map { t.count(0x111111, tol: 20, in: $0.insetBy(dx: 4, dy: 4)) } ?? 0
        let smallFill = small.map { t.count(0x111111, tol: 20, in: $0.insetBy(dx: 4, dy: 4)) } ?? 0
        NSLog("B3ONB [agree] ticked fill big=\(bigFill) small=\(smallFill)")
        XCTAssertGreaterThan(bigFill, 50, "the big box ticks"); XCTAssertGreaterThan(smallFill, 20, "the small box ticks")
        app.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(el(app, "Checkbox walk finished").waitForExistence(timeout: 8))
        app.buttons["Finish"].firstMatch.tap()
        let raw = app.staticTexts["host.responsesRaw"]
        if raw.waitForExistence(timeout: 10) {
            NSLog("B3ONB [agree] responses=\(raw.label)")
            let x = raw.label.replacingOccurrences(of: " ", with: "")
            XCTAssertTrue(x.contains("ag_big") && x.contains("ag_small"), "both consents are stored")
        }
        app.terminate()
    }
    // MARK: timeline — an item's marker image in its disc (card layout)

    func testTimelineItemMarkerImageIsDrawnInItsDisc() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "batch3-walk-onboarding", "-appdnaFlow", "p3_tl_flow", "-appdnaLogLevel", "debug"]
        app.launch()
        points = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = el(app, "Timeline walk").waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the timeline flow presented")
        // the image is fetched over the network: give it time, then measure each item's disc (left of its title)
        var s = shot("tl-01")
        for _ in 0..<10 where s.box(0xFF00FF, tol: 40) == nil { Thread.sleep(forTimeInterval: 1.0); s = shot("tl-01") }
        func disc(_ title: String) -> CGRect {
            // the row's band, from the screen's left edge to a third of the way across: the disc sits at the card's
            // leading edge (the element carrying the title can be the whole card, so its minX is not the text's)
            let t = el(app, title).frame
            return CGRect(x: 0, y: t.midY - 22, width: points / 3, height: 44)
        }
        let rows = ["Timeline done item", "Timeline current item", "Timeline upcoming item", "Timeline icon item"].map(disc)
        let magenta = rows.map { s.box(0xFF00FF, tol: 40, in: $0) }
        let counts = rows.map { s.count(0xFF00FF, tol: 40, in: $0) }
        for (i, m) in magenta.enumerated() { NSLog("B3ONB [tl] item\(i + 1) region \(r(rows[i])) magenta \(r(m)) count \(counts[i])") }
        XCTAssertNil(magenta[0], "a completed item keeps its check, not the image")
        XCTAssertEqual(magenta[1]?.width ?? 0, 28, accuracy: 1.5, "the current item's image fills its 28pt disc")
        XCTAssertEqual(magenta[1]?.height ?? 0, 28, accuracy: 1.5)
        XCTAssertEqual(magenta[2]?.width ?? 0, 28, accuracy: 1.5, "the upcoming item's image wins over its icon")
        XCTAssertNil(magenta[3], "control: the icon-only item draws no image")
        // clipped to the circle: the disc's bounding-box corners are not magenta
        if let m = magenta[1] {
            let corner = CGRect(x: m.minX, y: m.minY, width: 4, height: 4)
            XCTAssertEqual(s.count(0xFF00FF, tol: 40, in: corner), 0, "the image is clipped to the circle")
        }
        XCTAssertTrue(app.staticTexts["\u{1F3C6}"].exists || el(app, "\u{1F3C6}").exists, "control: the icon-only item draws its icon")
        app.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(el(app, "Timeline walk finished").waitForExistence(timeout: 8))
        app.buttons["Finish"].firstMatch.tap()
        app.terminate()
    }
}

