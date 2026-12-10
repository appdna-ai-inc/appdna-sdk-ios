import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 A `social_login` provider's own `icon_spacing`, RENDERED through the real `ContentBlockRendererView` and read back as
 ink: a magenta email provider with its envelope on spans a wider run of magenta (envelope left edge to label right edge)
 with a 30pt space than with the default 10 (red before: the HStack spacing was a fixed 10). The CONTROL in the same
 test: the harness sees the envelope and the label, and the decode keeps the key. Synthetic data only. Mirrors Android
 `SocialIconSpacingRenderTest`.
*/
@MainActor
final class SocialIconSpacingRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 200)

    /// The magenta ink's horizontal span in pixels, and its pixel count.
    private func span(_ spacing: Any?) throws -> (width: Int, count: Int) {
        var p: [String: Any] = ["type": "email", "label": "Continue with Email", "enabled": true, "text_color": "#FF00FF", "show_icon": true]
        if let spacing { p["icon_spacing"] = spacing }
        let raw: [[String: Any]] = [["id": "sl", "type": "social_login", "button_style": "outlined", "providers": [p]]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        XCTAssertEqual(SocialIconSpacingLook.resolve(blocks.first?.providers?.first?.icon_spacing?.value),
                       SocialIconSpacingLook.resolve(spacing), "the decode keeps the key")
        let view = VStack {
            Spacer()
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(24)
            Spacer()
        }
        .frame(width: size.width, height: size.height)
        .background(Color.white)
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var lo = Int.max, hi = Int.min, n = 0
        for y in 0..<cg.height {
            for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if px[i] > 200 && px[i + 1] < 90 && px[i + 2] > 200 { n += 1; lo = min(lo, x); hi = max(hi, x) }
            }
        }
        return (n > 0 ? hi - lo : 0, n)
    }

    func testTheGlyphAndLabelAreSpacedByTheProvidersOwnSpacing() throws {
        let unset = try span(nil)
        XCTAssertGreaterThan(unset.count, 200, "harness: the magenta label and envelope are visible")
        let wide = try span("30")
        NSLog("[social-icon-spacing] unset=\(unset) wide=\(wide)")
        // 20pt more space at the snapshot's scale (1x or more): at least 18 more pixels of span.
        XCTAssertGreaterThanOrEqual(wide.width - unset.width, 18, "a 30pt space (a numeric string) widens the glyph-to-label run")
    }

    /// CONTROL, standalone: an unreadable or negative `icon_spacing` draws exactly the default run, and the harness sees it.
    func testControlUnreadableIconSpacingKeepsTheDefaultRun() throws {
        let unset = try span(nil)
        XCTAssertGreaterThan(unset.count, 200, "harness: the magenta label and envelope are visible")
        XCTAssertEqual(try span("roomy").width, unset.width, "an unreadable icon_spacing is the unset look")
        XCTAssertEqual(try span(-5).width, unset.width, "a negative icon_spacing is the unset look")
    }
}
