// RenderRoundWalkUITests.swift — eight authored looks walked on the simulator, each OPERATED, each measured against a
// CONTROL render of the same document with only the look's keys removed.
//
// Synthetic fixtures (`WalkFlows/render-round-walk.json`, `WalkFlows/render-round-walk-paywalls.json`):
//   flow `rr_walk_flow` (authored) and `rr_ctrl_flow` (control):
//     nav   — a nav-row `icon` accessory, ring #FF6600, `button_size` 22 / `border_width` 3, action next: tapped;
//     car   — a `carousel` of three pages (#FF00FF, #00FFFF, #FFFF00), `peek` 40 / `spacing` 10: swiped to the end and past;
//     tl    — a `timeline` drawn as cards (#E0D0FF) with a 6pt connector and a #0000FF current-card outline;
//     tilt  — a 220 x 120 #FF00FF card turned 8 degrees, its #00FFFF face pushed 30 up out of the top-right corner;
//     rate  — a `rating`, `horizontal_align` left, empty stars #00C0C0: the fourth star tapped and the answer stored;
//     load  — an orbiting-icons loader with `progress_line_gap` 58 (#FF00FF line, #0000FF hub), let to auto-advance.
//   paywall `rr_walk_pw` (authored) and `rr_ctrl_pw` (control): a bold #FF00FF "NO THANKS" text link, and a yearly plan
//   whose name is #7C3C70, 30pt bold; both plans tapped, then NO THANKS tapped and the dismissal read back.
// Pixels are read from the simulator's own screenshots, so they are what the phone drew. Screens: /tmp/render-round-shots.
import XCTest

final class RenderRoundWalkUITests: XCTestCase {
    static let shotDir = "/tmp/render-round-shots"

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: Self.shotDir, withIntermediateDirectories: true)
    }

    // MARK: pixels

    struct Shot {
        let px: [UInt8]; let w: Int; let h: Int; let scale: CGFloat
        /// The bounding box in points of the pixels within `tol` of the colour, inside `region` (points), or nil.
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
        /// The longest run of the colour along one row (points), e.g. a ring's stroke where the row crosses it.
        func run(_ hex: UInt32, tol: Int = 40, row yPt: CGFloat, from x0Pt: CGFloat, to x1Pt: CGFloat) -> CGFloat {
            let r = Int((hex >> 16) & 0xFF), g = Int((hex >> 8) & 0xFF), b = Int(hex & 0xFF)
            let y = min(h - 1, max(0, Int(yPt * scale)))
            var best = 0, cur = 0
            for x in max(0, Int(x0Pt * scale))..<min(w, Int(x1Pt * scale)) {
                let i = (y * w + x) * 4
                if abs(Int(px[i]) - r) <= tol, abs(Int(px[i + 1]) - g) <= tol, abs(Int(px[i + 2]) - b) <= tol { cur += 1; best = max(best, cur) } else { cur = 0 }
            }
            return CGFloat(best) / scale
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

    private func tapAt(_ app: XCUIApplication, _ x: CGFloat, _ y: CGFloat) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
    }

    private func swipeLeft(_ app: XCUIApplication, y: CGFloat) {
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: points * 0.8, dy: y))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -points * 0.6, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func text(_ app: XCUIApplication, _ s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", s)).firstMatch
    }

    // MARK: onboarding

    /// One pass through a flow. Returns the measurements, keyed by name.
    private func walkFlow(_ flowId: String, tag: String) -> [String: CGFloat] {
        var m: [String: CGFloat] = [:]
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "render-round-walk", "-appdnaFlow", flowId, "-appdnaLogLevel", "debug"]
        app.launch()
        points = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = text(app, "Nav icon walk").waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "[\(tag)] the seeded flow never presented")
        Thread.sleep(forTimeInterval: 1.5)

        // ── nav icon accessory ──
        let s1 = shot("\(tag)-01-nav")
        let ring = s1.box(0xFF6600, tol: 40, in: CGRect(x: 0, y: 0, width: points, height: 140))
        let stroke = ring.map { s1.run(0xFF6600, row: $0.midY, from: $0.minX - 2, to: $0.midX) } ?? 0
        m["nav.diameter"] = ring?.width ?? 0; m["nav.stroke"] = stroke
        NSLog("RRWALK [\(tag)] nav ring \(r(ring)) stroke=\(stroke)")
        if let ring { tapAt(app, ring.midX, ring.midY) }
        let advanced = text(app, "Carousel walk").waitForExistence(timeout: 8)
        m["nav.tap_advanced"] = advanced ? 1 : 0
        NSLog("RRWALK [\(tag)] nav tapped → carousel step shown=\(advanced)")
        XCTAssertTrue(advanced, "[\(tag)] tapping the icon accessory (action next) advanced the flow")
        Thread.sleep(forTimeInterval: 1.5)

        // ── carousel peek ──
        let s2 = shot("\(tag)-02-carousel-p1")
        let p1 = s2.box(0xFF00FF, minPerRow: 20), p2 = s2.box(0x00FFFF, minPerRow: 20)
        m["car.p1.w"] = p1?.width ?? 0; m["car.p2.w"] = p2?.width ?? 0
        m["car.gap"] = (p1 != nil && p2 != nil) ? p2!.minX - p1!.maxX : -1
        NSLog("RRWALK [\(tag)] carousel page1 \(r(p1)) peek(page2) \(r(p2))")
        let carY = (p1?.midY ?? 300)
        var order: [String] = []
        for i in 1...3 {
            swipeLeft(app, y: carY)
            let s = shot("\(tag)-02-carousel-swipe\(i)")
            let widths: [(String, CGFloat)] = [("p1", s.box(0xFF00FF, minPerRow: 20)?.width ?? 0),
                                               ("p2", s.box(0x00FFFF, minPerRow: 20)?.width ?? 0),
                                               ("p3", s.box(0xFFFF00, minPerRow: 20)?.width ?? 0)]
            let lead = widths.max { $0.1 < $1.1 }!.0
            order.append(lead)
            NSLog("RRWALK [\(tag)] carousel after swipe \(i): \(widths.map { "\($0.0)=\(String(format: "%.1f", $0.1))" }.joined(separator: " ")) current=\(lead)")
        }
        m["car.order_ok"] = order == ["p2", "p3", "p3"] ? 1 : 0
        XCTAssertEqual(order, ["p2", "p3", "p3"], "[\(tag)] each swipe pages one card, and the last stays")
        app.buttons["Continue"].firstMatch.tap()

        // ── timeline cards ──
        XCTAssertTrue(text(app, "Timeline walk").waitForExistence(timeout: 8), "[\(tag)] timeline step")
        Thread.sleep(forTimeInterval: 1.2)
        let s3 = shot("\(tag)-03-timeline")
        let cards = s3.box(0xE0D0FF, tol: 6, minPerRow: 20)
        let outline = s3.box(0x0000FF, tol: 30, minPerRow: 3)
        let green = s3.box(0x00AA55, tol: 30, minPerRow: 2)
        m["tl.cards.h"] = cards?.height ?? 0; m["tl.outline"] = outline == nil ? 0 : 1; m["tl.green.h"] = green?.height ?? 0
        NSLog("RRWALK [\(tag)] timeline cards \(r(cards)) current-outline \(r(outline)) completed-green \(r(green))")
        app.buttons["Continue"].firstMatch.tap()

        // ── tilted card + popped face ──
        XCTAssertTrue(text(app, "Tilted card walk").waitForExistence(timeout: 8), "[\(tag)] tilt step")
        Thread.sleep(forTimeInterval: 1.2)
        let s4 = shot("\(tag)-04-tilt")
        let card = s4.box(0xFF00FF, minPerRow: 3), face = s4.box(0x00FFFF, minPerRow: 3)
        m["tilt.card.h"] = card?.height ?? 0; m["tilt.card.w"] = card?.width ?? 0
        m["tilt.face.above"] = (card != nil && face != nil) ? card!.minY - face!.minY : -999
        m["tilt.face.y"] = face?.minY ?? 0; m["tilt.face.h"] = face?.height ?? 0
        NSLog("RRWALK [\(tag)] tilt card \(r(card)) face \(r(face))")
        app.buttons["Continue"].firstMatch.tap()

        // ── rating alignment, operated ──
        XCTAssertTrue(text(app, "Rating walk").waitForExistence(timeout: 8), "[\(tag)] rating step")
        Thread.sleep(forTimeInterval: 1.2)
        let s5 = shot("\(tag)-05-rating")
        let stars = s5.box(0x00C0C0, tol: 20, minPerRow: 2)
        m["rate.minX"] = stars?.minX ?? -1; m["rate.midX"] = stars?.midX ?? -1
        NSLog("RRWALK [\(tag)] rating stars \(r(stars)) screen=\(points)")
        if let stars {
            // five 32pt stars 4 apart: the fourth's centre
            tapAt(app, stars.minX + 3 * 36 + 16, stars.midY)
            Thread.sleep(forTimeInterval: 1.0)
            let s5b = shot("\(tag)-05-rating-tapped")
            let filled = s5b.box(0xFFD000, tol: 25, minPerRow: 2)
            m["rate.filled.w"] = filled?.width ?? 0
            let value = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS %@", "of 5 stars")).firstMatch
            let v = (value.value as? String) ?? ""
            NSLog("RRWALK [\(tag)] rating after tapping star 4: filled \(r(filled)) a11y value=\(v)")
            XCTAssertEqual(v, "4 of 5 stars", "[\(tag)] the tapped rating is 4")
        }
        app.buttons["Continue"].firstMatch.tap()

        // ── orbiting loader line gap, left to auto-advance ──
        XCTAssertTrue(text(app, "Loader walk").waitForExistence(timeout: 8), "[\(tag)] loader step")
        Thread.sleep(forTimeInterval: 2.0)
        let s6 = shot("\(tag)-06-loader")
        let line = s6.box(0xFF00FF, tol: 30, minPerRow: 20)
        let hub = s6.box(0x0000FF, tol: 30, minPerRow: 3)
        m["load.line_to_hub"] = (line != nil && hub != nil) ? hub!.midY - line!.minY : -1
        NSLog("RRWALK [\(tag)] loader line \(r(line)) hub \(r(hub)) hub.midY-line.minY=\(m["load.line_to_hub"]!)")
        let finished = text(app, "Walk finished").waitForExistence(timeout: 20)
        m["load.auto_advanced"] = finished ? 1 : 0
        XCTAssertTrue(finished, "[\(tag)] the loader auto-advanced")
        shot("\(tag)-07-finished")
        app.buttons["Finish"].firstMatch.tap()
        let raw = app.staticTexts["host.responsesRaw"]
        if raw.waitForExistence(timeout: 10) {
            NSLog("RRWALK [\(tag)] responses=\(raw.label)")
            m["rate.stored4"] = raw.label.replacingOccurrences(of: " ", with: "").contains("\"stars\":4") ? 1 : 0
        }
        shot("\(tag)-08-host")
        app.terminate()
        return m
    }

    func testRenderRoundFlowAuthoredAgainstControl() {
        let a = walkFlow("rr_walk_flow", tag: "authored")
        let c = walkFlow("rr_ctrl_flow", tag: "control")
        NSLog("RRWALK RESULT authored=\(a.sorted { $0.key < $1.key })")
        NSLog("RRWALK RESULT control=\(c.sorted { $0.key < $1.key })")
        // nav icon: 22pt circle + 3pt ring (outer ≈ 25) vs the shipped 32 / 1.5 (outer ≈ 33.5)
        XCTAssertEqual(a["nav.diameter"] ?? 0, 25, accuracy: 2, "authored circle")
        XCTAssertEqual(a["nav.stroke"] ?? 0, 3, accuracy: 1, "authored ring")
        XCTAssertEqual(c["nav.diameter"] ?? 0, 33.5, accuracy: 2, "CONTROL circle")
        XCTAssertEqual(c["nav.stroke"] ?? 0, 1.5, accuracy: 1, "CONTROL ring")
        // carousel: the next card peeks 40pt, 10pt after the first; control shows no second card
        XCTAssertEqual(a["car.p2.w"] ?? 0, 40, accuracy: 3, "peek width")
        XCTAssertEqual(a["car.gap"] ?? 0, 10, accuracy: 3, "spacing")
        XCTAssertEqual(c["car.p2.w"] ?? 0, 0, "CONTROL: no peek")
        // timeline: cards + outline drawn; control has neither
        XCTAssertGreaterThan(a["tl.cards.h"] ?? 0, 150, "three cards")
        XCTAssertEqual(a["tl.outline"], 1, "current-card outline")
        XCTAssertEqual(c["tl.cards.h"] ?? 0, 0, "CONTROL: no cards")
        // tilt: turned 8° the 220 x 120 card's drawn box is ~149 tall; the face rises above the card
        // (the face is as wide as the card, so the control's visible magenta is the card below its face: 120 in all)
        XCTAssertGreaterThan(a["tilt.card.h"] ?? 0, 140, "card turned")
        XCTAssertGreaterThan(a["tilt.card.w"] ?? 0, 226, "card turned: wider than 220")
        XCTAssertEqual(c["tilt.card.w"] ?? 0, 220, accuracy: 2, "CONTROL: upright, 220 wide")
        XCTAssertEqual((c["tilt.card.h"] ?? 0) + (c["tilt.face.h"] ?? 0), 120, accuracy: 3, "CONTROL: card + face = 120")
        XCTAssertGreaterThan(a["tilt.face.above"] ?? -999, 0, "the face pops out above the card")
        XCTAssertLessThan(a["tilt.face.y"] ?? 0, (c["tilt.face.y"] ?? 0) - 15, "the face is pushed up")
        // rating: stars at the leading edge vs centred
        XCTAssertLessThan(a["rate.minX"] ?? 999, 40, "stars leading")
        XCTAssertEqual(c["rate.midX"] ?? 0, points / 2, accuracy: 6, "CONTROL: centred")
        XCTAssertEqual(a["rate.stored4"], 1, "the tapped rating is stored")
        // loader: line-to-hub grows by the 38pt the gap adds
        XCTAssertEqual((a["load.line_to_hub"] ?? 0) - (c["load.line_to_hub"] ?? 0), 38, accuracy: 3, "gap")
    }

    // MARK: paywall

    private func walkPaywall(_ id: String, tag: String) -> [String: CGFloat] {
        var m: [String: CGFloat] = [:]
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedPaywalls", "render-round-walk-paywalls", "-appdnaPaywall", id, "-appdnaLogLevel", "debug"]
        app.launch()
        points = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30))
        var shown = false
        for _ in 0..<12 where !shown {
            if app.buttons["host.paywall"].exists && app.buttons["host.paywall"].isHittable { app.buttons["host.paywall"].tap() }
            shown = text(app, "Plan type walk").waitForExistence(timeout: 5)
        }
        XCTAssertTrue(shown, "[\(tag)] the seeded paywall never presented")
        Thread.sleep(forTimeInterval: 2)
        let s = shot("\(tag)-pw-01")
        let purple = s.box(0x7C3C70, tol: 10, minPerRow: 3)
        let noThanks = s.box(0xFF00FF, tol: 30, minPerRow: 1)
        let ink = noThanks.map { s.count(0xFF00FF, tol: 60, in: $0.insetBy(dx: -4, dy: -4)) } ?? 0
        m["pw.name.h"] = purple?.height ?? 0; m["pw.nothanks.ink"] = CGFloat(ink)
        NSLog("RRWALK [\(tag)] yearly name purple \(r(purple)) NO THANKS \(r(noThanks)) ink=\(ink)")
        // operate: both plans, then NO THANKS
        let monthly = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Monthly")).firstMatch
        let yearly = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Yearly")).firstMatch
        monthly.tap(); Thread.sleep(forTimeInterval: 1)
        NSLog("RRWALK [\(tag)] tapped Monthly: monthly.selected=\(monthly.isSelected) yearly.selected=\(yearly.isSelected)")
        m["pw.monthly.selected"] = monthly.isSelected ? 1 : 0
        shot("\(tag)-pw-02-monthly")
        yearly.tap(); Thread.sleep(forTimeInterval: 1)
        NSLog("RRWALK [\(tag)] tapped Yearly: monthly.selected=\(monthly.isSelected) yearly.selected=\(yearly.isSelected)")
        m["pw.yearly.selected"] = yearly.isSelected ? 1 : 0
        shot("\(tag)-pw-03-yearly")
        let nt = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "NO THANKS")).firstMatch
        XCTAssertTrue(nt.exists, "[\(tag)] the NO THANKS link is a button")
        nt.tap()
        let gone = text(app, "Plan type walk").waitForNonExistence(timeout: 8)
        let events = app.staticTexts["host.lastEvents"]
        let ev = events.exists ? events.label : ""
        NSLog("RRWALK [\(tag)] after NO THANKS: paywall gone=\(gone) events=\(ev.suffix(400))")
        m["pw.dismissed"] = (gone && ev.contains("paywall_close")) ? 1 : 0
        m["pw.plan_changed"] = CGFloat(ev.components(separatedBy: "plan_changed").count - 1)
        shot("\(tag)-pw-04-dismissed")
        app.terminate()
        return m
    }

    func testRenderRoundPaywallAuthoredAgainstControl() {
        let a = walkPaywall("rr_walk_pw", tag: "authored")
        let c = walkPaywall("rr_ctrl_pw", tag: "control")
        NSLog("RRWALK RESULT pw authored=\(a.sorted { $0.key < $1.key })")
        NSLog("RRWALK RESULT pw control=\(c.sorted { $0.key < $1.key })")
        // plan name: the yearly name in its own colour, 30pt bold; the control has no #7C3C70 at all
        XCTAssertGreaterThan(a["pw.name.h"] ?? 0, 18, "a 30pt name in its own colour")
        XCTAssertEqual(c["pw.name.h"] ?? 0, 0, "CONTROL: no #7C3C70 on the page")
        // text link: bold NO THANKS has more ink than the regular one
        XCTAssertGreaterThan(c["pw.nothanks.ink"] ?? 0, 50, "CONTROL: the harness sees the regular link")
        XCTAssertGreaterThan(a["pw.nothanks.ink"] ?? 0, (c["pw.nothanks.ink"] ?? 0) * 1.15, "bold ink")
        XCTAssertEqual(a["pw.dismissed"], 1, "NO THANKS dismisses the paywall")
        XCTAssertEqual(c["pw.dismissed"], 1, "CONTROL NO THANKS dismisses")
        XCTAssertEqual(a["pw.plan_changed"], 2, "both plan taps changed the selection")
    }
}
