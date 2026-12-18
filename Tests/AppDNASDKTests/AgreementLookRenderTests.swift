import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 an agreement's `checkbox_size`, `checkbox_corner_radius` and `agreement_font_size`, RENDERED through the real
 `ContentBlockRendererView` and read back as pixels. The box is outlined magenta (`checkbox_border_color`) and the copy
 drawn blue (`text_color`) on white: a square corner puts magenta in the box's very corner, a rounded one leaves it white,
 and the copy's ink is as tall as its font. RED before: every box had a 6pt corner and every consent the footnote style
 whatever was authored. THE CONTROL (same file): unset keeps the rounded corner, which proves the reader can see a corner
 that is NOT square. Mirrors Android `AgreementLookRenderTest`.
*/
@MainActor
final class AgreementLookRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 120)
    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels(_ fc: [String: Any]) throws -> Pixels {
        let raw: [[String: Any]] = [[
            "id": "ag", "type": "agreement", "field_id": "consent",
            "field_config": ([
                "consents": [["id": "news", "text": "HHHH", "required": false]],
                "checkbox_border_color": "#FF00FF", "text_color": "#0000FF",
            ] as [String: Any]).merging(fc) { _, new in new },
        ]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        let view = VStack {
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(24)
            Spacer()
        }
        .frame(width: size.width, height: size.height).background(Color.white)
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
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    private func isMagenta(_ r: Pixels, _ x: Int, _ y: Int) -> Bool {
        let i = (y * r.w + x) * 4
        return r.px[i] > 180 && r.px[i + 1] < 90 && r.px[i + 2] > 180
    }

    /// The magenta box's side (its outline's horizontal extent), in points.
    private func boxSide(_ r: Pixels) -> CGFloat {
        var minX = Int.max, maxX = -1
        for y in 0..<r.h { for x in 0..<r.w where isMagenta(r, x, y) { minX = min(minX, x); maxX = max(maxX, x) } }
        return maxX < 0 ? 0 : CGFloat(maxX - minX + 1) / r.scale
    }

    /// The magenta box's bounding rectangle, in pixels.
    private func box(_ r: Pixels) -> (minX: Int, minY: Int)? {
        var minX = Int.max, minY = Int.max
        for y in 0..<r.h { for x in 0..<r.w where isMagenta(r, x, y) { minX = min(minX, x); minY = min(minY, y) } }
        return minX == Int.max ? nil : (minX, minY)
    }

    /// The blue copy's ink height, in points.
    private func copyInkHeight(_ r: Pixels) -> CGFloat {
        var top = Int.max, bottom = -1
        for y in 0..<r.h { for x in 0..<r.w {
            let i = (y * r.w + x) * 4
            if r.px[i] < 80 && r.px[i + 1] < 80 && r.px[i + 2] > 200 { top = min(top, y); bottom = max(bottom, y) }
        } }
        return bottom < 0 ? 0 : CGFloat(bottom - top + 1) / r.scale
    }

    /// Whether the corner of the box's bounding rectangle is itself outline (a square corner).
    private func cornerIsOutlined(_ r: Pixels) throws -> Bool {
        let b = try XCTUnwrap(box(r), "the box is drawn")
        return isMagenta(r, b.minX + 1, b.minY + 1)
    }

    func testASquareCornerIsDrawnSquare() throws {
        XCTAssertTrue(try cornerIsOutlined(try pixels(["checkbox_corner_radius": 0])))
    }

    /// `checkbox_size` 32 draws a 32pt box; the control (unset) is the 22pt box every agreement drew.
    func testAnAuthoredCheckboxSizeDrawsTheBoxAtThatSide() throws {
        XCTAssertEqual(boxSide(try pixels([:])), 22, accuracy: 1.5, "control: the 22pt box")
        XCTAssertEqual(boxSide(try pixels(["checkbox_size": 32])), 32, accuracy: 1.5, "an authored 32pt box")
    }

    func testTheControlUnsetKeepsTheRoundedCorner() throws {
        XCTAssertFalse(try cornerIsOutlined(try pixels([:])))
    }

    func testAnAuthoredTextSizeDrawsTheCopyAtThatSize() throws {
        // "HHHH" is all cap height: its ink scales with the font (the footnote style is 13pt at the default size).
        let unset = copyInkHeight(try pixels([:]))
        let big = copyInkHeight(try pixels(["agreement_font_size": 20]))
        XCTAssertGreaterThan(unset, 0, "the copy is drawn")
        XCTAssertEqual(big / unset, 20 / 13, accuracy: 0.15)
    }
}
