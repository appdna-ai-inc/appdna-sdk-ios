import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 The native names-only segmented picker (a `segmented_toggle` plans section with no colour keys and no
 `segment_contents`) takes the PAGE's appearance, not the phone's. RENDERED through the real `PaywallRenderer` in a key
 window (`HostedStep`) with the phone in DARK appearance on an authored WHITE page; the pixels inside the control's own
 frame (its segments' accessibility frames) are read back: readable names leave dark ink there.
 RED before: the picker followed the phone, drawing white names on its pale track (1.34:1 measured on the simulator), so
 the control held almost no dark ink.
 CONTROL (same harness): the phone in LIGHT appearance on the same page draws the same dark names, so the harness can
 see them. The rule itself (`PaywallSegmentedPickerSchemeRule`) is checked on a light, a dark and a non-flat page.
 Synthetic content only.
*/
@MainActor
final class PaywallSegmentedPickerSchemeRenderTests: XCTestCase {
    private func hosted(scheme: ColorScheme) throws -> HostedStep {
        let json = """
        { "id": "pw_seg_scheme", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plan_display_style": "segmented_toggle", "plans": [
              { "id": "w", "product_id": "app.synthetic.week", "label": "Weekly", "price_display": "$2.99", "period": "week", "use_store_price": false },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99", "period": "month", "use_store_price": false },
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99", "period": "year", "use_store_price": false, "is_default": true } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, scheme))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Weekly") } }
        return h
    }

    /// The control's track found by its pixels: the longest run of rows in which most pixels are a pale grey (not the
    /// page's white, not ink). Accessibility frames are zero in this scene-less test host (first hold), so the rows are
    /// read off the same render the ink is counted in. Returns (rows, dark-ink pixels inside them).
    private func trackInk(in h: HostedStep) -> (rows: Int, ink: Int) {
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return (0, -1) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, -1) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        func lum(_ i: Int) -> Double { 0.2126 * Double(buf[i]) + 0.7152 * Double(buf[i + 1]) + 0.0722 * Double(buf[i + 2]) }
        var best = (start: 0, len: 0), cur = (start: 0, len: 0)
        for y in 0..<hgt {
            var pale = 0
            for x in stride(from: 0, to: w, by: 2) { let l = lum((y * w + x) * 4); if l > 190 && l < 248 { pale += 1 } }
            if Double(pale) > Double(w / 2) * 0.45 { if cur.len == 0 { cur.start = y }; cur.len += 1; if cur.len > best.len { best = cur } }
            else { cur = (0, 0) }
        }
        var ink = 0
        if best.len > 0 { for y in best.start..<(best.start + best.len) { for x in 0..<w where lum((y * w + x) * 4) < 77 { ink += 1 } } }
        return (best.len, ink)
    }

    func testOnAWhitePageInDarkAppearanceTheNamesAreDarkInk() throws {
        let h = try hosted(scheme: .dark)
        defer { h.close() }
        let t = trackInk(in: h)
        print("[segmented-scheme] dark appearance, white page: track rows \(t.rows), dark ink px \(t.ink)")
        XCTAssertGreaterThan(t.rows, 40, "the control's pale track is found: \(h.labels())")
        XCTAssertGreaterThan(t.ink, 200, "the segment names are drawn in dark ink on the white page's control")
    }

    func testControlLightAppearanceDrawsTheSameDarkNames() throws {
        let h = try hosted(scheme: .light)
        defer { h.close() }
        let t = trackInk(in: h)
        print("[segmented-scheme] light appearance, white page: track rows \(t.rows), dark ink px \(t.ink)")
        XCTAssertGreaterThan(t.rows, 40, "control: the harness finds the track: \(h.labels())")
        XCTAssertGreaterThan(t.ink, 200, "control: the harness sees the names' ink")
    }

    func testTheRuleFollowsTheFlatPageAndLeavesOtherPagesToTheSystem() {
        XCTAssertEqual(PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: "#FFFFFF"), .light)
        XCTAssertEqual(PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: "#0B0B12"), .dark)
        XCTAssertNil(PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: nil))
        XCTAssertNil(PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: "not-a-colour"))
    }
}
