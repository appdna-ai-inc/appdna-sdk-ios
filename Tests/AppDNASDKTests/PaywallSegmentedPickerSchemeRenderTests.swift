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

    /// The union of the segments' frames (window points), found by their names.
    private func controlFrame(_ h: HostedStep) -> CGRect? {
        let frames = h.elements().filter { o in ["Weekly", "Monthly", "Annual"].contains { ($0 == (o.accessibilityLabel ?? "")) } }
            .map { $0.accessibilityFrame }.filter { $0.width > 0 && $0.height > 0 }
        guard var u = frames.first else { return nil }
        for f in frames.dropFirst() { u = u.union(f) }
        return u
    }

    /// Pixels inside `frame` darker than 30% luminance: the ink of readable names on a pale track.
    private func darkInk(in h: HostedStep, frame: CGRect) -> Int {
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return -1 }
        let scale = CGFloat(cg.width) / 393
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return -1 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        let origin = h.host.view.window.map { h.host.view.convert(CGPoint.zero, to: $0) } ?? .zero
        let x0 = max(0, Int((frame.minX - origin.x) * scale)), x1 = min(w, Int((frame.maxX - origin.x) * scale))
        let y0 = max(0, Int((frame.minY - origin.y) * scale)), y1 = min(hgt, Int((frame.maxY - origin.y) * scale))
        var n = 0
        if x0 < x1, y0 < y1 {
            for y in y0..<y1 { for x in x0..<x1 {
                let i = (y * w + x) * 4
                let l = 0.2126 * Double(buf[i]) + 0.7152 * Double(buf[i + 1]) + 0.0722 * Double(buf[i + 2])
                if l < 77 { n += 1 }
            } }
        }
        return n
    }

    func testOnAWhitePageInDarkAppearanceTheNamesAreDarkInk() throws {
        let h = try hosted(scheme: .dark)
        defer { h.close() }
        let frame = try XCTUnwrap(controlFrame(h), "the native control's segments are found by name: \(h.labels())")
        let ink = darkInk(in: h, frame: frame)
        print("[segmented-scheme] dark appearance, white page: control \(frame), dark ink px \(ink)")
        XCTAssertGreaterThan(ink, 200, "the segment names are drawn in dark ink on the white page's control")
    }

    func testControlLightAppearanceDrawsTheSameDarkNames() throws {
        let h = try hosted(scheme: .light)
        defer { h.close() }
        let frame = try XCTUnwrap(controlFrame(h), "\(h.labels())")
        let ink = darkInk(in: h, frame: frame)
        print("[segmented-scheme] light appearance, white page: control \(frame), dark ink px \(ink)")
        XCTAssertGreaterThan(ink, 200, "control: the harness sees the names' ink")
    }

    func testTheRuleFollowsTheFlatPageAndLeavesOtherPagesToTheSystem() {
        XCTAssertEqual(PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: "#FFFFFF"), .light)
        XCTAssertEqual(PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: "#0B0B12"), .dark)
        XCTAssertNil(PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: nil))
        XCTAssertNil(PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: "not-a-colour"))
    }
}
