import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 Small paywall sizes an author sets, RENDERED through the real `PaywallRenderer` in a key window and read back as pixels.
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
}
