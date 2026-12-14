import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 Small paywall sizes an author sets, RENDERED through the real `PaywallRenderer` in a key window and read back as pixels.
   - `selected_border_width` / `unselected_border_width`: both plan cards' borders at their authored width, the card grown
     around its padding. THE CONTROL: unset, 2 and 1.
   - `dismiss.inset_top` / `inset_side` / `tile_size`: the close control's background is drawn at its authored size and
     distance. THE CONTROL: unset, it sits 16 in from the side at twice the glyph.
 Positions are compared between two renders with one key changed, so the status bar's height does not matter. Mirrors
 Android `PaywallClosePlacementTest`. Synthetic content only.
*/
@MainActor
final class PaywallFineSizesRenderTests: XCTestCase {
    struct Shot {
        let px: [UInt8]; let w: Int; let h: Int; let scale: CGFloat
        /// The box of every pixel near the colour, in points: x, y, width, height.
        func box(_ rgb: (Int, Int, Int), tol: Int = 30, rows: ClosedRange<CGFloat> = 0...852) -> CGRect? {
            var l = Int.max, t = Int.max, r = -1, b = -1
            for y in Int(rows.lowerBound * scale)..<min(h, Int(rows.upperBound * scale)) { for x in 0..<w {
                let i = (y * w + x) * 4
                if abs(Int(px[i]) - rgb.0) < tol && abs(Int(px[i + 1]) - rgb.1) < tol && abs(Int(px[i + 2]) - rgb.2) < tol {
                    l = min(l, x); t = min(t, y); r = max(r, x); b = max(b, y)
                }
            } }
            guard r >= 0 else { return nil }
            return CGRect(x: CGFloat(l) / scale, y: CGFloat(t) / scale, width: CGFloat(r - l + 1) / scale, height: CGFloat(b - t + 1) / scale)
        }
    }

    static func shot(_ json: String) throws -> Shot {
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let size = CGSize(width: 393, height: 852)
        let view = PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
        let host = HostedStep(view.environment(\.colorScheme, .light))
        defer { host.close() }
        host.spin(0.8)
        let cg = try XCTUnwrap(SettledRender.image(of: host.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return Shot(px: px, w: cg.width, h: cg.height, scale: CGFloat(cg.width) / size.width)
    }

    private let magenta = (255, 0, 255)

    private func close(_ keys: String) throws -> CGRect {
        let json = ##"{"id":"p","name":"p","background":{"type":"color","value":"#FFFFFF"},"layout":{"type":"stack","background":{"type":"color","value":"#FFFFFF"},"sections":[{"id":"h","type":"header","config":{"title":"T"}}]},"dismiss":{"allowed":true,"style":"x_button","color":"#FF00FF","glyph_background":"rounded_square","glyph_corner_radius":0,"glyph_bg_color":"#FF00FF""## + keys + "}}"
        return try XCTUnwrap(try Self.shot(json).box(magenta, rows: 0...200), "the close control is drawn")
    }

    func testTheCloseControlsBackgroundIsDrawnAtItsAuthoredSizeAndPlace() throws {
        let unset = try close("")
        let set = try close(##","inset_top":2,"inset_side":20,"tile_size":34"##)
        NSLog("[close-place] unset=\(unset) set=\(set)")
        XCTAssertEqual(unset.width, 32, accuracy: 1, "CONTROL: twice the glyph")
        XCTAssertEqual(393 - unset.maxX, 16, accuracy: 1, "CONTROL: 16 in from the side")
        XCTAssertEqual(set.width, 34, accuracy: 1)
        XCTAssertEqual(set.height, 34, accuracy: 1)
        XCTAssertEqual(393 - set.maxX, 20, accuracy: 1)
        XCTAssertEqual(unset.minY - set.minY, 14, accuracy: 1, "2 from the status bar instead of 16")
    }

    /// The thickness of each card's top border in points, read down the page 40 points in from the card's leading edge.
    private func planBorders(_ keys: String, style: String) throws -> [CGFloat] {
        let plans = ##"[{"id":"a","product_id":"app.synthetic.a","label":"Alpha","price_display":"$5","use_store_price":false,"is_default":true},{"id":"b","product_id":"app.synthetic.b","label":"Bravo","price_display":"$5","use_store_price":false}]"##
        let json = ##"{"id":"p","name":"p","layout":{"type":"stack","padding":20,"background":{"type":"color","value":"#FFFFFF"},"sections":[{"id":"s","type":"spacer","config":{"spacer_height":80}},{"id":"pl","type":"plans","config":{"plan_display_style":""## + style + ##"","card_padding":24,"card_corner_radius":0,"selected_bg_color":"#FFFFFF","unselected_bg_color":"#FFFFFF","selected_border_color":"#FF00FF","unselected_border_color":"#FF00FF","plans":"## + plans + keys + "}}]}}"
        let shot = try Self.shot(json)
        let x = Int(60 * shot.scale)
        // Every run of magenta down that column: a card gives two (its top and its bottom edge).
        var runs: [CGFloat] = []
        var length = 0
        for y in 0..<shot.h {
            let i = (y * shot.w + x) * 4
            let hit = shot.px[i] > 220 && shot.px[i + 1] < 60 && shot.px[i + 2] > 220
            if hit { length += 1 } else if length > 0 { runs.append(CGFloat(length) / shot.scale); length = 0 }
        }
        NSLog("[plan-border] \(style) \(keys) runs=\(runs)")
        return runs
    }

    func testThePlanCardsBordersTakeTheirAuthoredWidths() throws {
        for style in ["vertical_stack", "radio_list"] {
            let unset = try planBorders("", style: style)
            let set = try planBorders(##","selected_border_width":5,"unselected_border_width":3"##, style: style)
            guard unset.count >= 4, set.count >= 4 else { XCTFail("harness: both cards are drawn (\(unset) \(set))"); continue }
            // The selected card's top edge is the first run and the other card's the second-to-last: in a `radio_list` the column
            // also crosses the selected row's radio ring and dot, which sit between the two.
            XCTAssertEqual(unset[0], 2, accuracy: 0.5, "CONTROL \(style): the selected card")
            XCTAssertEqual(unset[unset.count - 2], 1, accuracy: 0.5, "CONTROL \(style): the other card")
            XCTAssertEqual(set[0], 5, accuracy: 0.5, style)
            XCTAssertEqual(set[set.count - 2], 3, accuracy: 0.5, style)
        }
    }

    /// The nine release-3 numbers read a wrong type as unset, as the shared fixtures and Android do, and keep the rest of the paywall.
    /// RED before (and under the mutation that drops one field's lenience): the plans section or the dismiss failed to decode.
    func testTheNewNumbersReadAWrongTypeAsUnset() throws {
        let json = ##"{"id":"p","name":"p","dismiss":{"allowed":true,"inset_top":"low","inset_side":true,"tile_size":"34","back":{"inset_top":"low","inset_side":"x","tile_size":false}},"layout":{"type":"stack","sections":[{"id":"pl","type":"plans","config":{"selected_border_width":"thick","unselected_border_width":true,"cta_point_corner_radius":"8","plans":[{"id":"a","product_id":"app.synthetic.a","label":"A","price_display":"$5","use_store_price":false}]}}]}}"##
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let d = try XCTUnwrap(config.sections.first?.data, "the plans section is kept")
        XCTAssertEqual(d.plans?.count, 1, "its plans are kept")
        XCTAssertNil(d.selectedBorderWidth); XCTAssertNil(d.unselectedBorderWidth); XCTAssertNil(d.ctaPointCornerRadius)
        let dismiss = try XCTUnwrap(config.dismiss, "the dismiss is kept")
        XCTAssertEqual(dismiss.allowed, true)
        XCTAssertNil(dismiss.insetTop); XCTAssertNil(dismiss.insetSide); XCTAssertNil(dismiss.tileSize)
        let back = try XCTUnwrap(dismiss.back, "the Back control is kept")
        XCTAssertNil(back.insetTop); XCTAssertNil(back.insetSide); XCTAssertNil(back.tileSize)
        let good = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.replacingOccurrences(of: "\"thick\"", with: "5").utf8))
        XCTAssertEqual(good.sections.first?.data?.selectedBorderWidth, 5, "CONTROL: a number is read")
    }
}
