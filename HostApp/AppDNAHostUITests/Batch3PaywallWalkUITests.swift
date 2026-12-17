// Batch3PaywallWalkUITests.swift — paywall looks walked on the simulator, each OPERATED, each measured against a CONTROL
// render of the same document with only the look's keys removed. Fixture: `WalkFlows/batch3-walk-paywalls.json`.
//
//   p3_a_walk / p3_a_none / p3_a_ctrl — a spacer authored with the console's `config.height` 120 (control: unset → 24),
//     a minimal testimonial with the content tab's `quote_style` (#E01010, 22) and `author_style` (#1010E0, 18), and the
//     close control's look: a ring + three dots (`glyph_background: ring`, `glyph: ellipsis`), a bare cross (`none`),
//     or the shipped disc (control). Both plans tapped, then the close tapped and the dismissal read back.
//   p3_b_walk / p3_b_ctrl — an icon grid whose icons are shared icon NAMES (zap, check, dollar-sign) plus one unknown
//     name (the in-test negative: it must draw nothing), tinted #00A000; and a radio_list plan row with the authored
//     `trial_text_color` #E07000 / `savings_text_color` #8000C0 (control: the defaults, the accent on a white tile). Both plans tapped.
//   p3_c_walk — `carousel_cards` plans: the card dragged sideways twice, each page read, a paged card tapped.
//   p3_gen (optional, seeded only when an untracked local file is present) — a generated stack paywall whose feature
//     rows must sit above its pinned plan cards.
// Pixels are read from the simulator's own screenshots. Screens: /tmp/batch3-shots.
import XCTest

final class Batch3PaywallWalkUITests: XCTestCase {
    static let shotDir = "/tmp/batch3-shots"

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
    }

    private var points: CGFloat = 393

    /// The pixels of one colour inside `region`, sampled on a 24 x 24 grid, so two glyphs of different size compare.
    private func mask(_ s: Shot, _ hex: UInt32, tol: Int, in region: CGRect) -> [Bool] {
        var out: [Bool] = []
        for j in 0..<24 { for i in 0..<24 {
            let cell = CGRect(x: region.minX + region.width * CGFloat(i) / 24, y: region.minY + region.height * CGFloat(j) / 24,
                              width: max(1 / s.scale, region.width / 24), height: max(1 / s.scale, region.height / 24))
            out.append(s.count(hex, tol: tol, in: cell) > 0)
        } }
        return out
    }
    private func iou(_ a: [Bool], _ b: [Bool]) -> CGFloat {
        guard a.count == b.count, !a.isEmpty else { return 1 }
        var i = 0, u = 0
        for k in 0..<a.count { if a[k] && b[k] { i += 1 }; if a[k] || b[k] { u += 1 } }
        return u == 0 ? 1 : CGFloat(i) / CGFloat(u)
    }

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

    private func el(_ app: XCUIApplication, contains s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
    }

    private func open(_ id: String, title: String, seed: String = "batch3-walk-paywalls") -> XCUIApplication? {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedPaywalls", seed, "-appdnaPaywall", id, "-appdnaLogLevel", "debug"]
        app.launch()
        points = app.frame.width
        guard app.staticTexts["host.title"].waitForExistence(timeout: 30) else { XCTFail("host did not launch"); return nil }
        var shown = false
        for _ in 0..<12 where !shown {
            if app.buttons["host.paywall"].exists && app.buttons["host.paywall"].isHittable { app.buttons["host.paywall"].tap() }
            shown = el(app, contains: title).waitForExistence(timeout: 5)
        }
        XCTAssertTrue(shown, "[\(id)] the seeded paywall never presented")
        Thread.sleep(forTimeInterval: 2)
        return shown ? app : nil
    }

    private func events(_ app: XCUIApplication) -> String {
        let e = app.staticTexts["host.lastEvents"]; return e.exists ? e.label : ""
    }

    // MARK: A — spacer, testimonial style, close look

    private func walkA(_ id: String) -> [String: CGFloat] {
        var m: [String: CGFloat] = [:]
        guard let app = open(id, title: "Spacer walk") else { return m }
        let s = shot("\(id)-01")
        let head = el(app, contains: "Spacer walk").frame
        let quote = el(app, contains: "Quiet mornings work").frame
        let author = el(app, contains: "A. Reader").frame
        m["gap"] = quote.minY - head.maxY
        m["quote.h"] = quote.height
        m["quote.red"] = CGFloat(s.count(0xE01010, tol: 40, in: quote.insetBy(dx: -2, dy: -2)))
        m["author.blue"] = CGFloat(s.count(0x1010E0, tol: 40, in: author.insetBy(dx: -2, dy: -2)))
        NSLog("B3WALK [\(id)] head \(r(head)) quote \(r(quote)) author \(r(author)) gap=\(m["gap"]!) red=\(m["quote.red"]!) blue=\(m["author.blue"]!)")
        let glyph = app.descendants(matching: .any)["paywall.dismiss.glyph"]
        let g = glyph.exists ? glyph.frame : .zero
        let area = g.insetBy(dx: -3, dy: -3)
        let mag = s.box(0xFF00FF, tol: 60, in: area)
        let inner = s.box(0xFF00FF, tol: 60, in: g.insetBy(dx: g.width * 0.22, dy: g.height * 0.22))
        m["glyph.w"] = g.width
        m["mag.w"] = mag?.width ?? 0; m["mag.h"] = mag?.height ?? 0
        m["inner.h"] = inner?.height ?? 0; m["inner.w"] = inner?.width ?? 0
        m["grey"] = CGFloat(s.count(0xB3B3B3, tol: 14, in: g))
        NSLog("B3WALK [\(id)] close glyph \(r(g)) magenta \(r(mag)) inner \(r(inner)) grey=\(m["grey"]!)")
        // operate: both plans, then the close
        let monthly = el(app, contains: "Monthly"), yearly = el(app, contains: "Yearly")
        monthly.tap(); Thread.sleep(forTimeInterval: 1); shot("\(id)-02-monthly")
        yearly.tap(); Thread.sleep(forTimeInterval: 1); shot("\(id)-03-yearly")
        XCTAssertTrue(glyph.exists, "[\(id)] the close control exists")
        if glyph.exists { glyph.tap() }
        let gone = el(app, contains: "Spacer walk").waitForNonExistence(timeout: 8)
        let ev = events(app)
        m["dismissed"] = (gone && ev.contains("paywall_close")) ? 1 : 0
        m["plan_changed"] = CGFloat(ev.components(separatedBy: "plan_changed").count - 1)
        NSLog("B3WALK [\(id)] after close: gone=\(gone) events=\(ev.suffix(300))")
        shot("\(id)-04-closed")
        app.terminate()
        return m
    }

    func testA_SpacerTestimonialCloseLook() {
        let a = walkA("p3_a_walk"), n = walkA("p3_a_none"), c = walkA("p3_a_ctrl")
        NSLog("B3WALK RESULT A walk=\(a.sorted { $0.key < $1.key })")
        NSLog("B3WALK RESULT A none=\(n.sorted { $0.key < $1.key })")
        NSLog("B3WALK RESULT A ctrl=\(c.sorted { $0.key < $1.key })")
        // spacer: config.height 120 vs the unset 24
        XCTAssertEqual((a["gap"] ?? 0) - (c["gap"] ?? 0), 96, accuracy: 4, "config.height 120 draws 96 more than the default 24")
        // testimonial: the content-tab colours, and the 22pt quote is taller than the default
        XCTAssertGreaterThan(a["quote.red"] ?? 0, 40, "quote_style colour drawn")
        XCTAssertGreaterThan(a["author.blue"] ?? 0, 20, "author_style colour drawn")
        XCTAssertEqual(c["quote.red"] ?? -1, 0, "CONTROL: no red quote")
        XCTAssertEqual(c["author.blue"] ?? -1, 0, "CONTROL: no blue author")
        XCTAssertGreaterThan(a["quote.h"] ?? 0, c["quote.h"] ?? 0, "22pt quote taller than the default")
        // close look: control = grey disc; none = no disc, bare cross; ring + ellipsis = magenta outline, flat dots inside
        XCTAssertGreaterThan(c["grey"] ?? 0, 100, "CONTROL: the harness sees the disc")
        XCTAssertLessThan(n["grey"] ?? 999, 10, "none: no disc")
        XCTAssertLessThan(a["grey"] ?? 999, 10, "ring: no disc")
        XCTAssertGreaterThan(a["mag.w"] ?? 0, (n["mag.w"] ?? 0) + 8, "ring: a magenta outline wider than the bare cross")
        XCTAssertLessThan(a["inner.h"] ?? 99, 6, "ellipsis: the glyph inside the ring is a flat row of dots")
        XCTAssertGreaterThan(n["inner.h"] ?? 0, 6, "none: the cross is as tall as it is wide")
        for (k, v) in [("walk", a), ("none", n), ("ctrl", c)] {
            XCTAssertEqual(v["dismissed"], 1, "[\(k)] the close dismisses")
            XCTAssertEqual(v["plan_changed"] ?? 0, 2, "[\(k)] both plan taps changed the selection")
        }
    }

    // MARK: B — icon grid names, radio_list offer colours

    private func walkB(_ id: String) -> [String: CGFloat] {
        var m: [String: CGFloat] = [:]
        guard let app = open(id, title: "Grid walk") else { return m }
        let s = shot("\(id)-01")
        var masks: [String: [Bool]] = [:]
        for name in ["Fast", "Sure", "Fair", "Blank"] {
            let f = el(app, contains: name).frame
            let cell = CGRect(x: f.midX - 30, y: f.minY - 50, width: 60, height: 48)
            m["icon.\(name)"] = CGFloat(s.count(0x00A000, tol: 50, in: cell))
            masks[name] = mask(s, 0x00A000, tol: 50, in: s.box(0x00A000, tol: 50, in: cell) ?? cell)
            NSLog("B3WALK [\(id)] grid \(name) label \(r(f)) green=\(m["icon.\(name)"]!) glyph \(r(s.box(0x00A000, tol: 50, in: cell)))")
        }
        for name in ["Fast", "Sure", "Fair"] { m["iou.\(name)"] = iou(masks[name] ?? [], masks["Blank"] ?? []) }
        m["printed.zap"] = el(app, contains: "zap").exists ? 1 : 0
        let row = el(app, contains: "7-day free trial").frame
        let trial = CGRect(x: row.minX + 36, y: row.maxY - 34, width: 140, height: 24)
        let save = CGRect(x: row.maxX - 90, y: row.maxY - 30, width: 84, height: 24)
        m["trial.orange"] = CGFloat(s.count(0xE07000, tol: 40, in: trial))
        m["trial.ink"] = CGFloat(s.count(0x000000, tol: 60, in: trial))
        m["save.purple"] = CGFloat(s.count(0x8000C0, tol: 40, in: save))
        m["save.ink"] = CGFloat(s.count(0x000000, tol: 60, in: save))
        NSLog("B3WALK [\(id)] row \(r(row)) trial \(r(trial)) orange=\(m["trial.orange"]!) ink=\(m["trial.ink"]!) save \(r(save)) purple=\(m["save.purple"]!) ink=\(m["save.ink"]!)")
        let yearly = el(app, contains: "Yearly"), monthly = el(app, contains: "Monthly")
        yearly.tap(); Thread.sleep(forTimeInterval: 1); shot("\(id)-02-yearly")
        monthly.tap(); Thread.sleep(forTimeInterval: 1); shot("\(id)-03-monthly")
        let nn = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Not now")).firstMatch
        if nn.exists { nn.tap() }
        m["dismissed"] = el(app, contains: "Grid walk").waitForNonExistence(timeout: 8) && events(app).contains("paywall_close") ? 1 : 0
        m["plan_changed"] = CGFloat(events(app).components(separatedBy: "plan_changed").count - 1)
        shot("\(id)-04-closed")
        app.terminate()
        return m
    }

    func testB_IconGridNamesAndOfferColours() {
        let a = walkB("p3_b_walk"), c = walkB("p3_b_ctrl")
        NSLog("B3WALK RESULT B walk=\(a.sorted { $0.key < $1.key })")
        NSLog("B3WALK RESULT B ctrl=\(c.sorted { $0.key < $1.key })")
        for v in [a, c] {
            for name in ["Fast", "Sure", "Fair"] { XCTAssertGreaterThan(v["icon.\(name)"] ?? 0, 30, "\(name): its named icon is drawn, tinted") }
            for name in ["Fast", "Sure", "Fair"] { XCTAssertLessThan(v["iou.\(name)"] ?? 1, 0.6, "\(name): its own glyph, not the unknown-name fallback") }
            XCTAssertEqual(v["printed.zap"], 0, "the icon name is never printed")
            XCTAssertEqual(v["plan_changed"] ?? 0, 2, "both plan taps changed the selection")
            XCTAssertEqual(v["dismissed"], 1, "Not now dismisses")
        }
        XCTAssertGreaterThan(a["trial.orange"] ?? 0, 20, "trial_text_color drawn")
        XCTAssertGreaterThan(a["save.purple"] ?? 0, 20, "savings_text_color drawn")
        XCTAssertEqual(c["trial.orange"] ?? -1, 0, "CONTROL: no orange")
        XCTAssertEqual(c["save.purple"] ?? -1, 0, "CONTROL: no purple")
        XCTAssertGreaterThan(c["save.ink"] ?? 0, 20, "CONTROL: the harness sees the savings line (accent ink on a white tile)")
        XCTAssertGreaterThan(c["trial.ink"] ?? 0, 20, "CONTROL: the harness sees the trial line (accent ink)")
    }

    // MARK: C — carousel_cards pages from a drag

    func testC_CarouselCardsPageFromADrag() {
        guard let app = open("p3_c_walk", title: "Card pager walk") else { return }
        shot("p3_c-01")
        func card(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label + ",")).firstMatch
        }
        func centred(_ label: String) -> Bool {
            let e = card(label); guard e.exists else { return false }
            return abs(e.frame.midX - points / 2) < 40
        }
        func ctaLabel() -> String { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Continue")).firstMatch.label }
        let weekly = card("Weekly")
        NSLog("B3WALK [card] open: weekly \(r(weekly.frame)) centred=\(centred("Weekly")) cta=\(ctaLabel())")
        XCTAssertTrue(centred("Weekly"), "opens on the default plan")
        let y = weekly.frame.midY
        var seen: [String] = [], ctas: [String] = []
        for i in 1...2 {
            let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: points * 0.85, dy: y))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -points * 0.7, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 1.5)
            shot("p3_c-0\(i + 1)-drag\(i)")
            let cur = ["Weekly", "Monthly", "Yearly"].first { centred($0) } ?? "none"
            seen.append(cur); ctas.append(ctaLabel())
            NSLog("B3WALK [card] after drag \(i): centred=\(cur) cta=\(ctaLabel()) monthly \(r(card("Monthly").frame)) yearly \(r(card("Yearly").frame))")
        }
        XCTAssertEqual(seen, ["Monthly", "Yearly"], "each drag pages one card")
        card("Yearly").tap(); Thread.sleep(forTimeInterval: 1)
        shot("p3_c-04-yearly-tapped")
        NSLog("B3WALK [card] after tapping Yearly: cta=\(ctaLabel()) selected=\(card("Yearly").isSelected)")
        XCTAssertTrue(ctaLabel().contains("Yearly"), "the paged card is the plan the CTA buys")
        let nn = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Not now")).firstMatch
        if nn.exists { nn.tap() }
        _ = el(app, contains: "Card pager walk").waitForNonExistence(timeout: 8)
        let ev = events(app)
        NSLog("B3WALK [card] events=\(ev.suffix(400))")
        XCTAssertTrue(ev.contains("plan_changed"), "paging / tapping changed the plan")
        app.terminate()
    }

    // MARK: D — a generated stack paywall: features above the pinned plans (local seed only)

    func testD_GeneratedStackFeaturesAbovePlans() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedPaywalls", "zz-local-batch3-gen", "-appdnaPaywall", "p3_gen", "-appdnaLogLevel", "debug"]
        app.launch(); points = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30))
        var shown = false
        for _ in 0..<12 where !shown {
            if app.buttons["host.paywall"].exists && app.buttons["host.paywall"].isHittable { app.buttons["host.paywall"].tap() }
            shown = el(app, contains: "Moon phase rituals").waitForExistence(timeout: 5)
        }
        try XCTSkipUnless(shown, "the local generated paywall is not seeded in this build")
        Thread.sleep(forTimeInterval: 2)
        shot("p3_gen-01")
        let rows = ["Full birth chart reading", "Daily personalised horoscope", "Moon phase rituals"].map { el(app, contains: $0) }
        let plans = app.buttons.allElementsBoundByIndex.filter { $0.label.contains("/year") || $0.label.contains("/month") || $0.label.contains("/week") }
        let planTop = plans.map { $0.frame.minY }.min() ?? 9999
        for (i, row) in rows.enumerated() {
            NSLog("B3WALK [gen] row \(i) \(r(row.frame)) hittable=\(row.isHittable) planTop=\(planTop)")
            XCTAssertLessThanOrEqual(row.frame.maxY, planTop + 0.5, "feature row \(i) ends above the plan cards")
        }
        for p in plans { NSLog("B3WALK [gen] plan \(r(p.frame)) \(p.label)") }
        XCTAssertFalse(plans.isEmpty, "the plan cards are found (the control of this measure)")
        // operate: scroll the body up to the plan the pinned group hides, select it, then dismiss
        let body = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: points / 2, dy: 470))
        body.press(forDuration: 0.05, thenDragTo: body.withOffset(CGVector(dx: 0, dy: -260)), withVelocity: .slow, thenHoldForDuration: 0.2)
        Thread.sleep(forTimeInterval: 1.2)
        shot("p3_gen-02-scrolled")
        let monthly = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Monthly")).firstMatch
        NSLog("B3WALK [gen] after scroll: monthly \(r(monthly.frame)) hittable=\(monthly.isHittable)")
        if monthly.isHittable { monthly.tap(); Thread.sleep(forTimeInterval: 1.2) }
        shot("p3_gen-03-monthly")
        NSLog("B3WALK [gen] monthly selected=\(monthly.isSelected)")
        XCTAssertTrue(monthly.isSelected, "the plan below the fold is reached by scrolling and selected")
        let close = app.buttons.matching(NSPredicate(format: "identifier == %@", "paywall.dismiss.glyph")).firstMatch
        if close.exists { close.tap() } else { app.descendants(matching: .any)["paywall.dismiss.glyph"].tap() }
        let gone = el(app, contains: "Moon phase rituals").waitForNonExistence(timeout: 8)
        NSLog("B3WALK [gen] closed=\(gone) events=\(events(app).suffix(300))")
        XCTAssertTrue(gone, "the close dismisses")
        app.terminate()
    }
    // MARK: E — a legal markdown link to appdna://restore

    /// `p3_d_legal`: the legal line "Already subscribed? [Restore](appdna://restore)". Tapping the link runs the
    /// paywall's restore (the host's event log names it) and opens no browser; the paywall stays up. Passes on an SDK
    /// that routes an `appdna://restore` legal link to the restore (fails on SDK release 2, which opens it as a link).
    func testE_LegalRestoreLinkRestores() {
        guard let app = open("p3_d_legal", title: "Legal walk") else { return }
        shot("p3_d-01")
        let link = app.links["Restore"].exists ? app.links["Restore"] : el(app, contains: "Restore")
        NSLog("B3WALK [legal] link exists=\(link.exists) frame=\(r(link.exists ? link.frame : nil)) type=\(link.elementType.rawValue)")
        XCTAssertTrue(link.exists, "the Restore link is drawn")
        link.tap()
        Thread.sleep(forTimeInterval: 3)
        shot("p3_d-02-after-restore-tap")
        let browser = app.otherElements["TopBrowserBar"].exists || app.buttons["Done"].exists || app.webViews.count > 0
        let stillUp = el(app, contains: "Legal walk").exists
        NSLog("B3WALK [legal] after tap: browser=\(browser) paywall still up=\(stillUp) alerts=\(app.alerts.count)")
        if app.alerts.count > 0 { NSLog("B3WALK [legal] alert: \(app.alerts.firstMatch.label)"); app.alerts.firstMatch.buttons.firstMatch.tap() }
        let close = app.descendants(matching: .any)["paywall.dismiss.glyph"]
        if close.exists { close.tap() }
        _ = el(app, contains: "Legal walk").waitForNonExistence(timeout: 8)
        let ev = events(app)
        NSLog("B3WALK [legal] events=\(ev.suffix(500))")
        XCTAssertFalse(browser, "no browser opened for appdna://restore")
        XCTAssertTrue(ev.lowercased().contains("restore"), "the restore ran (an event names it)")
        app.terminate()
    }
    // MARK: F — a tier badge at the top right of a centred, styled header

    /// `p3_e_badge`: on a #0B1026 page, a centred header (title and subtitle styles, `alignment: center`) with an italic
    /// gradient `badge_text` at `top_right` and `badge_gap` 80. The badge sits at the right edge of the header's column
    /// (inside the close control's footprint), not centred; the plans are tapped and the paywall closed.
    func testF_HeaderBadgeTopRightOnACentredStyledHeader() {
        guard let app = open("p3_e_badge", title: "PLUS") else { return }
        let s = shot("p3_e-01")
        let title = el(app, contains: "Go further with").frame
        // the pill's gradient (saturated pixels) between the close row and the title; the white ✕ and text are excluded
        let region = CGRect(x: 0, y: 70, width: points, height: max(0, title.minY - 74))
        var badge: CGRect? = nil
        for hex: UInt32 in [0x2BE07A, 0x3D8BFF, 0xE85CF0, 0x8D74F8, 0x34B6BC] {
            if let b = s.box(hex, tol: 60, in: region, minPerRow: 2) { badge = badge.map { $0.union(b) } ?? b }
        }
        // The header's column is inset by the ✕'s 48pt footprint on each side (iOS, Android and the console alike), so a
        // top_right badge ends at points - 20 (page padding) - 48.
        NSLog("B3WALK [badge] title \(r(title)) badge \(r(badge)) screen=\(points)")
        XCTAssertNotNil(badge, "the badge is drawn above the title")
        XCTAssertGreaterThan(badge?.minX ?? 0, points / 2 + 40, "the badge is at the right, not centred")
        XCTAssertEqual(badge?.maxX ?? 0, points - 20 - 48, accuracy: 4, "its right edge is the header column's")
        el(app, contains: "Monthly").tap(); Thread.sleep(forTimeInterval: 1)
        el(app, contains: "Yearly").tap(); Thread.sleep(forTimeInterval: 1)
        let close = app.descendants(matching: .any)["paywall.dismiss.glyph"]
        if close.exists { close.tap() }
        let gone = el(app, contains: "PLUS").waitForNonExistence(timeout: 8)
        NSLog("B3WALK [badge] closed=\(gone) events=\(events(app).suffix(300))")
        XCTAssertTrue(gone, "the close dismisses")
        app.terminate()
    }
    // MARK: G — a stored generated paywall at the phone's own text metrics (local seed only)

    /// A generated paywall seeded from an untracked local file (`zz-local-batch3-gen2`): its headline's and subtitle's drawn
    /// heights, and where its second plan sits at open against the CTA, as the phone draws them. Skipped when not seeded.
    func testG_GeneratedPaywallTextMetricsAndPlanPosition() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedPaywalls", "zz-local-batch3-gen2", "-appdnaPaywall", "p3_gen2", "-appdnaLogLevel", "debug"]
        app.launch(); points = app.frame.width
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30))
        var shown = false
        for _ in 0..<12 where !shown {
            if app.buttons["host.paywall"].exists && app.buttons["host.paywall"].isHittable { app.buttons["host.paywall"].tap() }
            shown = el(app, contains: "written in the stars").waitForExistence(timeout: 5)
        }
        try XCTSkipUnless(shown, "the local generated paywall is not seeded in this build")
        Thread.sleep(forTimeInterval: 2)
        shot("p3_gen2-01")
        let title = el(app, contains: "written in the stars").frame
        let plans = app.buttons.allElementsBoundByIndex.filter { $0.label.contains("/year") || $0.label.contains("/month") }
        let cta = app.buttons.allElementsBoundByIndex.filter { !$0.label.isEmpty && ($0.label.contains("trial") || $0.label.contains("Continue") || $0.label.contains("Start")) && !$0.label.contains("/") }.first
        NSLog("B3WALK [gen2] screen=\(app.frame.height) title \(r(title)) cta \(r(cta?.frame)) \(cta?.label ?? "")")
        for p in plans { NSLog("B3WALK [gen2] plan \(r(p.frame)) hittable=\(p.isHittable) \(p.label.prefix(60))") }
        app.terminate()
    }
}

