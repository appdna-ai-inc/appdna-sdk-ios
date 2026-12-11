import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A paywall section container that names `border.radius` and no `corner_radius` is drawn rounded, as the console preview
 draws it, ONLY when the document carries `render_revision` 1 or later. Without one (every paywall published before the
 console wrote it) it stays square, exactly as before.

 RENDERED through the real `PaywallConfig.decodeWithDarkVariant` (what RemoteConfigManager decodes with) and the real
 `PaywallRenderer` in a key window, read back as PIXELS: the red container's bounding box, and whether its top-left
 corner pixel is red. A rounded corner leaves that pixel to the white page; a square one paints it red.
 THE CONTROL, in the same test: revision 1 with `corner_radius: 0` authored draws a square red corner, so the harness
 can see one. Android `PaywallContainerBorderRadiusRenderTest`; shared fixture `paywall_container_border_radius`.
 Synthetic content only.
*/
@MainActor
final class PaywallContainerBorderRadiusRenderTests: XCTestCase {

    struct Pixels {
        let w: Int, h: Int, buf: [UInt8]
        func red(_ x: Int, _ y: Int) -> Bool {
            let i = (y * w + x) * 4
            return buf[i] > 200 && buf[i + 1] < 70 && buf[i + 2] < 70
        }
        /// (top-left pixel of the red box is red, box width) or nil when nothing red was drawn.
        func redCorner() -> (Bool, Int)? {
            var minX = Int.max, minY = Int.max, maxX = -1
            for y in 0..<h { for x in 0..<w where red(x, y) { minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x) } }
            guard maxX >= 0 else { return nil }
            return (red(minX, minY), maxX - minX + 1)
        }
    }

    private func pixels(revision: String?, container: String) throws -> Pixels {
        let rev = revision.map { "\"render_revision\": \($0)," } ?? ""
        let json = """
        { "id": "pw", "name": "Container radius", \(rev) "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
          { "id": "h", "type": "header", "config": { "title": "Corners" } },
          { "id": "f", "type": "features", "config": { "features": ["One feature", "Another feature", "A third feature"] },
            "style": { "container": \(container) } } ] } }
        """
        let dict = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let config = try PaywallConfig.decodeWithDarkVariant(dict, sanitize: { try JSONSerialization.data(withJSONObject: $0) }, decoder: JSONDecoder())
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.6)
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return Pixels(w: 0, h: 0, buf: []) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        if let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        }
        return Pixels(w: w, h: hgt, buf: buf)
    }

    func testBorderRadiusRoundsASectionContainerOnlyUnderRenderRevisionOne() throws {
        let red = ##"{ "background": { "type": "color", "color": "#FF0000" }, "border": { "radius": 24 } }"##
        let redZero = ##"{ "background": { "type": "color", "color": "#FF0000" }, "border": { "radius": 24 }, "corner_radius": 0 }"##
        let control = try XCTUnwrap(try pixels(revision: "1", container: redZero).redCorner(), "the red container is drawn")
        let unrevised = try XCTUnwrap(try pixels(revision: nil, container: red).redCorner(), "the red container is drawn")
        let stringRev = try XCTUnwrap(try pixels(revision: "\"1\"", container: red).redCorner(), "the red container is drawn")
        let revised = try XCTUnwrap(try pixels(revision: "1", container: red).redCorner(), "the red container is drawn")
        print("[paywall-container-radius] width=\(revised.1)px unrevisedSquare=\(unrevised.0) revisedSquare=\(revised.0) explicitZeroSquare=\(control.0) stringRevisionSquare=\(stringRev.0)")
        XCTAssertTrue(control.0, "CONTROL: corner_radius 0 authored draws a square red corner (the harness can see one)")
        XCTAssertTrue(unrevised.0, "a document with no render_revision draws the container square, as before")
        XCTAssertTrue(stringRev.0, "a render_revision that is not a number is none: square, as before")
        XCTAssertFalse(revised.0, "render_revision 1 rounds the container to its border.radius, as the preview draws it")
    }
}
