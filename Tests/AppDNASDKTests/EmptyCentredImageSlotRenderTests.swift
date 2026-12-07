import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 A generated step's image slot is EMPTY while it is reviewed: an `image` block with `image_url: ""`, a height of 200 and
 `horizontal_align: center`. The console preview drew it as a narrow pill (fixed there); the device must draw NO slot, so
 a step published before its slot is filled shows no grey box.

 RENDERED, through the real `ContentBlockRendererView`: the image block followed by a black marker block. The first black
 row is where the content under the slot starts. THE CONTROL: the same block with a URL keeps its authored 200 pt, so the
 marker starts at least 200 pt down (this harness can see a drawn slot).
*/
@MainActor
final class EmptyCentredImageSlotRenderTests: XCTestCase {
    private func firstBlackRow(imageURL: String) throws -> Int {
        let image: [String: Any] = [
            "id": "hero", "type": "image", "image_url": imageURL, "height": 200, "corner_radius": 24, "horizontal_align": "center",
            "block_style": ["padding_top": 24, "padding_left": 24, "padding_right": 24, "margin_bottom": 24],
        ]
        let marker: [String: Any] = ["id": "m", "type": "text", "text": "Marker", "style": ["color": "#000000"],
                                     "block_style": ["background_color": "#000000", "padding_top": 20, "padding_bottom": 20]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [image, marker]))
        let view = ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .frame(width: 393, height: 500, alignment: .top).background(Color.white)
        var out: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: 393, height: 500), traits: .init(displayScale: 1, userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { out = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(out?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = cg.height / 500
        for y in 0..<cg.height {
            var black = 0
            for x in 0..<cg.width { let i = (y * cg.width + x) * 4; if px[i] < 10 && px[i + 1] < 10 && px[i + 2] < 10 { black += 1 } }
            if black > cg.width / 2 { return y / max(scale, 1) }
        }
        return -1
    }

    func testAnEmptyCentredImageSlotDrawsNoBox() throws {
        let empty = try firstBlackRow(imageURL: "")
        let filled = try firstBlackRow(imageURL: "https://cdn.example.invalid/synthetic-hero.png")
        NSLog("[empty-image-slot] empty=\(empty) filled=\(filled)")
        XCTAssertGreaterThanOrEqual(filled, 200, "control: a slot with a picture keeps its authored 200 pt")
        XCTAssertGreaterThanOrEqual(empty, 0, "control: the marker under the slot is drawn")
        XCTAssertLessThan(empty, 100, "an empty slot must not take its 200 pt height")
    }

    /// Non-white extent per row, in pt: (minX, maxX) of the widest row in the frame.
    private func widestInk(_ blocks: [[String: Any]], ink: (UInt8, UInt8, UInt8) -> Bool) throws -> (Int, Int) {
        let decoded = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: blocks))
        let view = ContentBlockRendererView(blocks: decoded, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .frame(width: 393, height: 400, alignment: .top).background(Color.white)
        var out: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: 393, height: 400), traits: .init(displayScale: 1, userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { out = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(out?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = max(cg.width / 393, 1)
        var best = (-1, -1)
        for y in 0..<cg.height {
            var lo = -1, hi = -1
            for x in 0..<cg.width { let i = (y * cg.width + x) * 4; if ink(px[i], px[i + 1], px[i + 2]) { if lo < 0 { lo = x }; hi = x } }
            if lo >= 0 && hi - lo > best.1 - best.0 { best = (lo, hi) }
        }
        return (best.0 / scale, best.1 / scale)
    }

    /// MEASUREMENT for the console preview to match: a filled centred image with no width, and a left-aligned option list.
    func testMeasureFilledCentredImageAndLeftAlignedOptionList() throws {
        let notWhite = { (r: UInt8, g: UInt8, b: UInt8) in r < 245 || g < 245 || b < 245 }
        let img = try widestInk([["id": "hero", "type": "image", "image_url": "https://cdn.example.invalid/synthetic-hero.png",
                                  "height": 200, "horizontal_align": "center"]], ink: notWhite)
        NSLog("[empty-image-slot] MEASURE filled-centred-image ink x=\(img.0)...\(img.1)")
        let black = { (r: UInt8, g: UInt8, b: UInt8) in r < 10 && g < 10 && b < 10 }
        let opts = try widestInk([["id": "sel", "type": "input_select", "field_id": "debt", "multi_select": true,
                                   "field_options": [["id": "a", "label": "Credit card"], ["id": "b", "label": "Buy now pay later"]],
                                   "field_config": ["display_style": "stacked", "option_height": 56],
                                   "field_style": ["background_color": "#000000", "text_color": "#FFFFFF"],
                                   "horizontal_align": "left", "block_style": ["padding_left": 24, "padding_right": 24]]], ink: black)
        NSLog("[empty-image-slot] MEASURE left-aligned-option-list black x=\(opts.0)...\(opts.1)")
    }
}
