import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// #2795 (owner, 17 Dec: "draw the check ourselves"): a paywall features item whose icon is `check` is drawn at the
/// section's `icon_weight` (thin / regular / bold) as a stroked path, so the check's ink grows with the weight.
/// RENDERED through the real `PaywallRenderer`: the check painted green by `icon_color`, the row's words black, and the
/// green pixels counted. NEGATIVE CONTROL: two renders with NO weight paint the same ink, so a difference between the
/// weights is the weight and not the harness. Before the fix every weight drew the same glyph (the key was not read).
/// Also: an award's `laurel_size` draws the laurels that tall. All content is synthetic.
@MainActor
final class PaywallCheckWeightRenderTests: XCTestCase {
    private func pixels(_ json: String) throws -> (buf: [UInt8], w: Int, h: Int, scale: CGFloat) {
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        let size = CGSize(width: 393, height: 852)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        return (buf, w, hgt, CGFloat(w) / size.width)
    }

    /// The green ink (the check) of a features section with one `check` item at `weight` (nil = unset).
    private func checkInk(_ weight: String?) throws -> Int {
        let wkey = weight.map { ##", "icon_weight": "\##($0)""## } ?? ""
        let json = """
        { "id": "pw_check_weight", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "f", "type": "features", "config": { "items": [{ "title": "Synthetic row", "icon": "check" }], "icon_color": "#00C000", "item_text_color": "#000000"\(wkey) } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#0000FF", "text_color": "#FFFFFF" } } }
        """
        let p = try pixels(json)
        var n = 0
        for i in stride(from: 0, to: p.buf.count, by: 4) where p.buf[i] < 110 && p.buf[i + 1] > 120 && p.buf[i + 2] < 110 { n += 1 }
        return n
    }

    func testTheCheckIsDrawnAtTheAuthoredWeight() throws {
        let unsetA = try checkInk(nil), unsetB = try checkInk(nil)
        let thin = try checkInk("thin"), regular = try checkInk("regular"), bold = try checkInk("bold")
        NSLog("[check-glyph] unsetA=\(unsetA) unsetB=\(unsetB) thin=\(thin) regular=\(regular) bold=\(bold)")
        XCTAssertGreaterThan(unsetA, 20, "CONTROL: the harness sees the check's green")
        XCTAssertEqual(Double(unsetA), Double(unsetB), accuracy: Double(unsetA) * 0.03, "CONTROL: the same document paints the same ink")
        XCTAssertGreaterThan(Double(regular), Double(thin) * 1.25, "regular is heavier than thin (\(regular) vs \(thin))")
        XCTAssertGreaterThan(Double(bold), Double(regular) * 1.25, "bold is heavier than regular (\(bold) vs \(regular))")
    }

    /// The laurel's height, read off its accent colour.
    private func laurelHeight(_ size: Int?) throws -> CGFloat? {
        let skey = size.map { ##", "laurel_size": \##($0)"## } ?? ""
        let json = """
        { "id": "pw_laurel", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "sp", "type": "social_proof", "config": { "sub_type": "award", "proof_items": [{ "title": "Synthetic award", "subtitle": "Line" }], "accent_color": "#00C000", "text_color": "#000000"\(skey) } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#0000FF", "text_color": "#FFFFFF" } } }
        """
        let p = try pixels(json)
        var y0 = Int.max, y1 = -1
        for y in 0..<p.h { for x in 0..<p.w {
            let i = (y * p.w + x) * 4
            if p.buf[i] < 110, p.buf[i + 1] > 120, p.buf[i + 2] < 110 { y0 = min(y0, y); y1 = max(y1, y) }
        } }
        return y1 >= 0 ? CGFloat(y1 - y0 + 1) / p.scale : nil
    }

    func testAnAwardsLaurelsAreDrawnAtLaurelSize() throws {
        let unset = try XCTUnwrap(try laurelHeight(nil), "CONTROL: the laurels are drawn")
        let big = try XCTUnwrap(try laurelHeight(80), "the sized laurels are drawn")
        NSLog("[check-glyph] laurel unset=\(unset) size80=\(big)")
        XCTAssertGreaterThan(unset, 30, "CONTROL: unset is the 44pt laurel box (\(unset))")
        XCTAssertLessThanOrEqual(unset, 46, "CONTROL: unset is the 44pt laurel box (\(unset))")
        XCTAssertEqual(big / unset, 80.0 / 44.0, accuracy: 0.12, "laurel_size 80 draws the laurel 80/44 as tall (\(big) vs \(unset))")
    }
}
