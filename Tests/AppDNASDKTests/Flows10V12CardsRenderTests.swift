import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 flows10 v12 card looks (#2739–#2742), RENDERED through the real `ContentBlockRendererView` and read back as pixels.
 Every test keeps a control in the same test: the same block with nothing authored draws what it always drew, so a
 harness that cannot see the look fails rather than passes. Synthetic data only. Mirrors Android
 `Flows10V12CardsRenderTest`.
*/
@MainActor
final class Flows10V12CardsRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 400)

    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels<V: View>(_ view: V) throws -> Pixels {
        var image: UIImage?
        let done = expectation(description: "snapshot")
        let strategy = Snapshotting<AnyView, UIImage>.image(
            layout: .fixed(width: size.width, height: size.height),
            traits: .init(userInterfaceStyle: .light)
        )
        strategy.snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            let ctx = CGContext(
                data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    private func render(_ raw: [[String: Any]]) throws -> some View {
        let data = try JSONSerialization.data(withJSONObject: raw)
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: data)
        return VStack {
            ContentBlockRendererView(
                blocks: blocks, onAction: { _, _ in },
                toggleValues: .constant([:]), inputValues: .constant([:])
            )
            Spacer()
        }
        .frame(width: size.width, height: size.height)
        .background(Color.white)
    }

    /// The bounding box, in points, of the pixels matching `match` (r, g, b).
    private func box(_ r: Pixels, _ match: (UInt8, UInt8, UInt8) -> Bool) -> CGRect? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<r.h {
            for x in 0..<r.w {
                let i = (y * r.w + x) * 4
                if match(r.px[i], r.px[i + 1], r.px[i + 2]) {
                    minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
                }
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: CGFloat(minX) / r.scale, y: CGFloat(minY) / r.scale,
                      width: CGFloat(maxX - minX + 1) / r.scale, height: CGFloat(maxY - minY + 1) / r.scale)
    }

    private let magenta: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r > 220 && g < 50 && b > 220 }
    private let cyan: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r < 50 && g > 200 && b > 200 }

    // MARK: #2739 carousel peek

    private func page(_ id: String, _ hex: String) -> [String: Any] {
        ["id": id, "type": "stack", "height": 100, "block_style": ["background_color": hex], "children": [[String: Any]]()]
    }

    private func carousel(_ fc: [String: Any]) -> [String: Any] {
        ["id": "car", "type": "carousel", "height": 100, "field_config": fc,
         "children": [page("p1", "#FF00FF"), page("p2", "#00FFFF"), page("p3", "#00FFFF")]]
    }

    func testACarouselWithPeekShowsTheNextCardAtTheTrailingEdge() throws {
        let before = try pixels(render([carousel([:])]))
        let full = try XCTUnwrap(box(before, magenta), "control: the first page is drawn")
        XCTAssertNil(box(before, cyan), "control: no second page in view")

        let after = try pixels(render([carousel(["peek": 40, "spacing": 10, "show_indicators": false])]))
        let first = try XCTUnwrap(box(after, magenta))
        let next = try XCTUnwrap(box(after, cyan), "the next page does not peek")
        XCTAssertEqual(first.width, full.width - 50, accuracy: 2, "the first page is 50pt narrower")
        XCTAssertEqual(next.minX - first.maxX, 10, accuracy: 2, "the next page starts 10pt after it")
        XCTAssertEqual(next.width, 40, accuracy: 2, "…and 40pt of it shows")
    }
}
