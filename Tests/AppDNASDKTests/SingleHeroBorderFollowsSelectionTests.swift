import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 OPERATES the real `PaywallRenderer`: a `single_hero` plans
 section (pinned in the bottom zone, where this harness can read and tap it), the selected border authored #FF6A00 and
 the unselected border #1E90FF, colours that appear nowhere else. The hero (the default plan, Yearly) is selected on
 appear; "More options" is tapped, then Monthly. The hero card's frame is read from the accessibility tree and its edge
 band is counted on the rendered window.

 Before: the hero kept the orange accent border after Monthly was chosen (two orange cards). Now it takes the blue
 unselected edge and only Monthly is orange. Red control: with the stroke back to the constant accent, the after-pick
 assertions fail; the before-pick control (hero orange while selected) passes either way. Synthetic products.
*/
@MainActor
final class SingleHeroBorderFollowsSelectionTests: XCTestCase {
    private func host() throws -> HostedStep {
        let json = """
        { "id": "pw", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
          { "id": "h", "type": "header", "config": { "title": "Synthetic" } },
          { "id": "p", "type": "plans", "zone": "bottom", "config": { "plan_display_style": "single_hero",
            "selected_border_color": "#FF6A00", "unselected_border_color": "#1E90FF", "plans": [
            { "id": "month", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99", "use_store_price": false },
            { "id": "year", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$49.99", "use_store_price": false, "is_default": true } ] } } ] } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }))
        h.spin(1)
        return h
    }

    private struct Edge { var orange = 0, blue = 0 }

    /// The frame (window points) of the first button whose label contains `text`.
    private func frame(_ h: HostedStep, _ text: String) -> CGRect? {
        h.elements().first { ($0.accessibilityLabel ?? "").contains(text) && $0.accessibilityTraits.contains(.button) }
            .map { h.window.convert($0.accessibilityFrame, from: nil) }
    }

    /// Orange / blue pixels in the 6-point band along the card's left and right edges (the circle sits top trailing,
    /// inside the card, so the band below it is clear of it).
    private func edge(_ h: HostedStep, _ card: CGRect) throws -> Edge {
        // `SettledRender`, as every page render test reads a hosted view: a bare `drawHierarchy` gives an all-dark frame.
        let size = h.window.bounds.size
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        let k = CGFloat(cg.width) / size.width
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var out = Edge()
        let y0 = max(0, Int((card.minY + card.height * 0.4) * k)), y1 = min(cg.height - 1, Int((card.maxY - 4) * k))
        let d = Int(3 * k)
        for band in [(Int(card.minX * k) - d, Int(card.minX * k) + d), (Int(card.maxX * k) - d, Int(card.maxX * k) + d)] {
            for y in y0...max(y0, y1) {
                for x in max(0, band.0)...min(cg.width - 1, band.1) {
                    let i = (y * cg.width + x) * 4
                    let (r, g, b) = (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
                    if r > 220 && abs(g - 106) < 45 && b < 80 { out.orange += 1 }
                    if r < 90 && abs(g - 144) < 45 && b > 200 { out.blue += 1 }
                    // the unselected edge is drawn at 1 pt in full colour: a faint blend still reads blue-ish
                    else if b > r + 60 && b > g + 20 && b > 180 { out.blue += 1 }
                }
            }
        }
        return out
    }

    /// Orange pixels INSIDE the card (6 pt in from every edge, so the border is not counted): the hero's price.
    private func interiorOrange(_ h: HostedStep, _ card: CGRect) throws -> Int {
        let size = h.window.bounds.size
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        let k = CGFloat(cg.width) / size.width
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        // The circle sits top trailing: leave out the trailing 52 pt as well.
        let r = card.insetBy(dx: 6, dy: 6)
        var n = 0
        for y in Int(r.minY * k)..<min(cg.height, Int(r.maxY * k)) {
            for x in Int(r.minX * k)..<min(cg.width, Int((r.maxX - 52) * k)) {
                let i = (y * cg.width + x) * 4
                if px[i] > 220 && abs(Int(px[i + 1]) - 106) < 45 && px[i + 2] < 80 { n += 1 }
            }
        }
        return n
    }

    /// The unstyled hero price is the accent while the hero is selected and the page ink once another plan is chosen.
    func testTheHeroPriceTakesThePageInkWhenAnotherPlanIsChosen() throws {
        let h = try host(); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.frame(h, "Yearly") != nil }, "the hero: \(h.labels())")
        let before = try interiorOrange(h, try XCTUnwrap(frame(h, "Yearly")))
        XCTAssertTrue(h.tap("More options") { $0 == "More options" })
        XCTAssertTrue(h.wait(3) { self.frame(h, "Monthly") != nil })
        XCTAssertTrue(h.tap("Monthly") { $0.contains("Monthly") && !$0.contains("Yearly") })
        h.spin(0.8)
        let after = try interiorOrange(h, try XCTUnwrap(frame(h, "Yearly")))
        NSLog("HERO-PRICE interior orange before=\(before) after=\(after)")
        // Control: while selected the price is the accent, so this harness sees orange inside the card.
        XCTAssertGreaterThan(before, 200, "control: the selected hero's accent price is not seen")
        XCTAssertLessThan(after, 20, "the hero price kept the accent after Monthly was chosen")
    }

    func testTheHeroLosesTheAccentBorderWhenAnotherPlanIsChosen() throws {
        let h = try host(); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.frame(h, "Yearly") != nil }, "the hero: \(h.labels())")
        let heroBefore = try XCTUnwrap(frame(h, "Yearly"))
        let before = try edge(h, heroBefore)
        NSLog("HERO-BORDER before frame=\(heroBefore) \(before)")
        // Control: while the hero IS the selection it draws the accent, so this harness can see an orange edge.
        XCTAssertGreaterThan(before.orange, 20, "control: the selected hero's accent border is not seen")

        XCTAssertTrue(h.tap("More options") { $0 == "More options" })
        XCTAssertTrue(h.wait(3) { self.frame(h, "Monthly") != nil }, "the other plan: \(h.labels())")
        XCTAssertTrue(h.tap("Monthly") { $0.contains("Monthly") && !$0.contains("Yearly") })
        h.spin(0.8)

        let hero = try XCTUnwrap(frame(h, "Yearly")), monthly = try XCTUnwrap(frame(h, "Monthly"))
        let heroAfter = try edge(h, hero), monthlyAfter = try edge(h, monthly)
        NSLog("HERO-BORDER after hero=\(hero) \(heroAfter) monthly=\(monthly) \(monthlyAfter)")
        XCTAssertLessThan(heroAfter.orange, 5, "the hero kept the accent border after Monthly was chosen")
        XCTAssertGreaterThan(heroAfter.blue, 10, "the hero does not draw the unselected edge (#1E90FF)")
        XCTAssertGreaterThan(monthlyAfter.orange, 20, "the chosen plan does not draw the accent border")
    }

    func testThePolicy() {
        XCTAssertTrue(PaywallSingleHero.heroBorderSelected(heroId: "year", selectedId: "year"))
        XCTAssertFalse(PaywallSingleHero.heroBorderSelected(heroId: "year", selectedId: "month"))
        XCTAssertFalse(PaywallSingleHero.heroBorderSelected(heroId: "year", selectedId: nil))
        XCTAssertEqual(PaywallSingleHero.heroPriceHex(selected: true, styleColor: nil, accentHex: "#FF6A00", pageBackgroundHex: "#FFFFFF"), "#FF6A00")
        XCTAssertEqual(PaywallSingleHero.heroPriceHex(selected: false, styleColor: nil, accentHex: "#FF6A00", pageBackgroundHex: "#FFFFFF"), "#111827")
        XCTAssertEqual(PaywallSingleHero.heroPriceHex(selected: false, styleColor: "#0EA5E9", accentHex: "#FF6A00", pageBackgroundHex: "#FFFFFF"), "#0EA5E9")
    }
}
