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
        ["id": id, "type": "stack", "height": 100, "element_width": "100%", "block_style": ["background_color": hex], "children": [[String: Any]]()]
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

    // MARK: #2740 timeline cards

    private func timeline(_ fc: [String: Any]) -> [String: Any] {
        ["id": "tl", "type": "timeline", "completed_color": "#00FFFF", "line_color": "#000000", "field_config": fc,
         "timeline_items": [
            ["id": "a", "title": "First", "status": "completed"],
            ["id": "b", "title": "Second", "status": "current", "icon": "★"],
            ["id": "c", "title": "Third", "status": "upcoming"],
         ]]
    }

    func testATimelineWithItemCardsDrawsCardsJoinedByAConnector() throws {
        let before = try pixels(render([timeline([:])]))
        XCTAssertNil(box(before, magenta), "control: no card is drawn")

        let after = try pixels(render([timeline(["item_card_color": "#FF00FF", "current_card_border_color": "#000000", "line_width": 6])]))
        let cards = try XCTUnwrap(box(after, magenta), "the cards are drawn")
        // The only cyan below the first card is the connector under its completed disc (the disc itself sits on the card).
        let below = try XCTUnwrap(box(after) { r, g, b in r < 50 && g > 200 && b > 200 }, "a completed-colour connector")
        XCTAssertGreaterThan(cards.height, 150, "three cards and two gaps")
        XCTAssertEqual(below.minX, cards.minX + 14, accuracy: 2, "the disc column starts 14pt into the card")
        // The disc (28) + the card's bottom padding (14) + the 20pt gap the connector fills: a disc alone would be 28.
        XCTAssertEqual(below.height, 62, accuracy: 4, "the connector runs from the completed disc through the gap")
    }

    // MARK: #2741 stack_align

    private func card(_ place: String?) -> [String: Any] {
        ["id": "card", "type": "stack", "height": 150, "alignment": "top_left",
         "children": [[
            "id": "cap", "type": "text", "text": "M",
            "block_style": ["background_color": "#FF00FF", "padding_top": 10, "padding_bottom": 10, "padding_left": 10, "padding_right": 10],
            "field_config": place.map { ["stack_align": $0] } ?? [String: Any](),
         ]]]
    }

    func testAStackChildWithStackAlignSitsWhereItSaysNotWhereTheStackAligns() throws {
        let top = try XCTUnwrap(box(try pixels(render([card(nil)])), magenta), "control: the layer is drawn")
        let br = try XCTUnwrap(box(try pixels(render([card("bottom_right")])), magenta))
        XCTAssertEqual(br.minY - top.minY, 150 - top.height, accuracy: 3, "bottom_right: at the stack's bottom")
        let c = try XCTUnwrap(box(try pixels(render([card("center")])), magenta))
        XCTAssertEqual(c.minY - top.minY, (150 - top.height) / 2, accuracy: 3, "center: half way down")
    }

    // MARK: #2742 rotation + stack offsets

    private let spacer: [String: Any] = ["id": "sp", "type": "spacer", "spacer_height": 120]

    private func tile(_ fc: [String: Any]) -> [String: Any] {
        ["id": "tile", "type": "stack", "height": 100, "element_width": "200px",
         "block_style": ["background_color": "#FF00FF"], "field_config": fc, "children": [[String: Any]]()]
    }

    func testARotatedBlockIsDrawnTurnedWithoutMovingItsNeighbours() throws {
        let upright = try XCTUnwrap(box(try pixels(render([spacer, tile([:])])), magenta), "control: the tile is drawn")
        XCTAssertEqual(upright.height, 100, accuracy: 3, "control: upright, 100pt tall")
        let turned = try XCTUnwrap(box(try pixels(render([spacer, tile(["rotation": 20])])), magenta))
        XCTAssertGreaterThan(turned.height, 140, "turned 20°, its drawn box is taller than 100pt")
        XCTAssertEqual(turned.midY, upright.midY, accuracy: 3, "…about its centre")
    }

    private func layered(_ fc: [String: Any]) -> [[String: Any]] {
        [spacer, ["id": "st", "type": "stack", "height": 100, "alignment": "top_left",
                  "children": [[
                    "id": "face", "type": "text", "text": "M", "field_config": fc,
                    "block_style": ["background_color": "#FF00FF", "padding_top": 10, "padding_bottom": 10, "padding_left": 10, "padding_right": 10],
                  ]]]]
    }

    func testAStackLayerWithAnOffsetReachesPastTheStacksEdge() throws {
        let placed = try XCTUnwrap(box(try pixels(render(layered([:]))), magenta), "control: the layer is drawn")
        let nudged = try XCTUnwrap(box(try pixels(render(layered(["stack_offset_x": 30, "stack_offset_y": -40]))), magenta))
        XCTAssertEqual(nudged.minY - placed.minY, -40, accuracy: 3, "40pt up, above the stack's top edge and unclipped")
        XCTAssertEqual(nudged.height, placed.height, accuracy: 3, "…the whole layer drawn")
        XCTAssertEqual(nudged.minX - placed.minX, 30, accuracy: 3, "30pt right")
    }
}
