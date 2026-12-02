import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2780 — `field_config.button_underline` underlines a button's label, through the REAL `ContentBlockRendererView`: an
 underline is one long horizontal run of the label's colour, as wide as the label. THE CONTROL, in the same test: the
 same button unset has no such run (a label of round glyphs has no long horizontal stroke), so a harness that cannot
 see an underline fails rather than passes. Mirrors Android `ButtonUnderlineRenderTest`. Synthetic data only.
*/
@MainActor
final class ButtonUnderlineRenderTests: XCTestCase {
    private let size = CGSize(width: 360, height: 120)

    private func blocks(_ variant: String, _ fc: [String: Any]) throws -> [ContentBlock] {
        let raw: [String: Any] = ["id": "b", "type": "button", "variant": variant, "text": "oo oo oo oo", "action": "next",
                                  "text_color": "#FF0000", "bg_color": "#FFFFFF", "font_size": 22, "field_config": fc]
        return try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
    }

    /// The longest horizontal run (pixels) of red in any one row.
    private func longestRedRun(_ blocks: [ContentBlock]) throws -> Int {
        let view = ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16).frame(width: size.width, height: size.height).background(Color.white)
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
        var best = 0, total = 0
        for y in 0..<cg.height {
            var run = 0
            for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if px[i] > 180 && px[i + 1] < 110 && px[i + 2] < 110 { run += 1; total += 1; best = max(best, run) } else { run = 0 }
            }
        }
        XCTAssertGreaterThan(total, 50, "harness: the red label is visible")
        return best
    }

    func testAnUnderlinedTextButtonDrawsALineUnderItsLabel() throws {
        let control = try longestRedRun(blocks("text", [:]))
        let underlined = try longestRedRun(blocks("text", ["button_underline": true]))
        NSLog("[button-underline] text control=\(control) underlined=\(underlined)")
        XCTAssertGreaterThan(underlined, control * 3, "underlined: one run spans the label (CONTROL: round glyphs have none)")
    }

    func testAnUnderlinedFilledButtonUnderlinesItsLabelToo() throws {
        let control = try longestRedRun(blocks("primary", [:]))
        let underlined = try longestRedRun(blocks("primary", ["button_underline": true]))
        XCTAssertGreaterThan(underlined, control * 3)
        XCTAssertFalse(ButtonUnderline.resolve(nil))
        XCTAssertTrue(ButtonUnderline.resolve(["button_underline": "true"]))
    }
}
