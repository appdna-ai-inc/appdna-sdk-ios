import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/**
 The paywall body against the pinned group, in a real key window: the REAL `PaywallRenderer` hosts a white page whose
 body is red blocks far taller than the screen, and a pinned CTA on a translucent blue `pinned_fade_color`. Read back
 as pixels along a row at the very bottom of the screen, inside the pinned group (its footer band, under the button):
   - unset: the body stops at the group's top edge, so the band is blue over the white PAGE;
   - `pinned_overlays_body: true`: the body runs on under the group, so the band is blue over the red BODY.
 CONTROL in both: the middle of the body is still red (the clip did not hide the body). Android
 `PaywallPinnedOverlaysBodyRenderTest` asserts the same. Synthetic content only.
 */
final class PaywallPinnedOverlaysBodyRenderTests: XCTestCase {
    private let size = CGSize(width: 402, height: 874)

    private func config(overlays: Bool) throws -> PaywallConfig {
        let blocks = (1...60).map {
            "{ \"id\": \"h\($0)\", \"type\": \"header\", \"config\": { \"title\": \"Row \($0)\" }, \"style\": { \"container\": { \"background\": { \"type\": \"color\", \"color\": \"#FF0000\" } } } }"
        }.joined(separator: ",")
        let key = overlays ? ", \"pinned_overlays_body\": true" : ""
        let json = """
        {
          "id": "under_pinned", "name": "Under the pinned group",
          "layout": {
            "type": "stack", "spacing": 0,
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              \(blocks),
              { "id": "c", "type": "cta", "config": { "pinned_fade_color": "#0000FF80", "pinned_fade_height": 16\(key) } }
            ]
          },
          "plans": [ { "id": "a", "product_id": "a", "label": "Yearly", "price_display": "$10/year", "is_default": true, "sort_order": 0 } ],
          "cta": { "text": "Continue" },
          "dismiss": { "allowed": true, "style": "x_button" }
        }
        """
        return try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    private func render(overlays: Bool, _ name: String) throws -> UIImage {
        var bought: [String] = []
        let view = PaywallRenderer(config: try config(overlays: overlays), onPlanSelected: { p, _ in bought.append(p.id) }, onRestore: {}, onDismiss: { _ in })
            .frame(width: size.width, height: size.height)
        let host = UIHostingController(rootView: view)
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        let image = UIGraphicsImageRenderer(size: size).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        if let dir = ProcessInfo.processInfo.environment["APPDNA_SNAPSHOT_DIR"], let png = image.pngData() {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? png.write(to: URL(fileURLWithPath: "\(dir)/pinned_under_\(name).png"))
        }
        window.isHidden = true
        return image
    }

    /// (blue-over-red px, blue-over-white px, red px) along the pixel row `yPt` points down, x 60...width-60.
    private func row(_ image: UIImage, yPt: CGFloat) -> (purple: Int, lightBlue: Int, red: Int) {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return (0, 0, 0) }
        let scale = CGFloat(cg.width) / size.width, bpr = cg.bytesPerRow, bpp = cg.bitsPerPixel / 8
        let y = min(cg.height - 1, Int(yPt * scale))
        var purple = 0, lightBlue = 0, red = 0
        for x in Int(60 * scale)..<Int((size.width - 60) * scale) {
            let o = y * bpr + x * bpp
            // BGRA or RGBA: read by the alpha-info's order
            let first = Int(bytes[o]), second = Int(bytes[o + 1]), third = Int(bytes[o + 2])
            let bgra = cg.bitmapInfo.contains(.byteOrder32Little)
            let r = bgra ? third : first, g = second, b = bgra ? first : third
            if r > 90 && g < 40 && b > 90 { purple += 1 }
            if r >= 90 && r <= 170 && g >= 90 && g <= 170 && b > 200 { lightBlue += 1 }
            if r > 200 && g < 60 && b < 60 { red += 1 }
        }
        return (purple, lightBlue, red)
    }

    func testThePinnedGroupOverTheBody() throws {
        let plain = try render(overlays: false, "default")
        let over = try render(overlays: true, "overlays")
        let bandY = size.height - 4
        let p = row(plain, yPt: bandY), o = row(over, yPt: bandY)
        for (n, img) in [("default", plain), ("overlays", over)] {
            let profile = stride(from: CGFloat(540), to: size.height, by: 12).map { y -> String in
                let r = row(img, yPt: y); return "\(Int(y)):\(r.purple)/\(r.lightBlue)/\(r.red)"
            }
            NSLog("[ifx pinned \(n)] y:purple/lightBlue/red \(profile.joined(separator: " "))")
        }
        print("[pinned-under] default band \(p), overlays band \(o), default mid \(row(plain, yPt: size.height / 3)), overlays mid \(row(over, yPt: size.height / 3))")
        XCTAssertGreaterThan(row(plain, yPt: size.height / 3).red, 100, "CONTROL: the body still draws (red) mid-screen by default")
        XCTAssertGreaterThan(row(over, yPt: size.height / 3).red, 100, "CONTROL: the body still draws (red) mid-screen with the key")
        XCTAssertEqual(p.purple, 0, "🔴 by default nothing of the body shows under the pinned group (\(p))")
        XCTAssertGreaterThan(p.lightBlue, 100, "by default the group's translucent blue sits on the white page (\(p))")
        XCTAssertGreaterThan(o.purple, 100, "with pinned_overlays_body the red body shows through the blue group (\(o))")
    }

    func testTheOverlayResolver() throws {
        let on = try XCTUnwrap(PaywallSectionData.decodeForTest(##"{ "pinned_overlays_body": true, "pinned_fade_color": " #17171FA6 " }"##))
        XCTAssertTrue(PaywallPurchaseElements.pinnedOverlaysBody(on))
        XCTAssertEqual(PaywallPurchaseElements.pinnedOverlayBackdrop(on, pageHex: "#0B0B12"), "#17171FA6")
        let off = try XCTUnwrap(PaywallSectionData.decodeForTest(##"{ "pinned_fade_color": "#17171FA6" }"##))
        XCTAssertFalse(PaywallPurchaseElements.pinnedOverlaysBody(off))
        XCTAssertNil(PaywallPurchaseElements.pinnedOverlayBackdrop(off, pageHex: "#0B0B12"))
        XCTAssertEqual(PaywallBodyClip.visibleHeight(contentTop: 100, pinnedTop: 700), 600)
        XCTAssertGreaterThan(PaywallBodyClip.visibleHeight(contentTop: 100, pinnedTop: 0), 10_000, "unmeasured keeps everything")
    }
}
