import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 a segmented `progress_bar`'s proportional fill and capsule track, RENDERED through the real
 `ContentBlockRendererView` and read back as pixels: a magenta fill on a pale track. Each test keeps its CONTROL in the
 same test — the same bar with the key unset draws whole segments with square (radius 0) ends — so a harness that could
 not see the bar, or a decode that dropped the key, fails rather than passes. Synthetic data only. Mirrors Android
 `SegmentedBarRenderTest`.
*/
@MainActor
final class SegmentedBarRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 120)
    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels(_ fc: [String: Any], _ extra: [String: Any] = [:]) throws -> Pixels {
        var b: [String: Any] = [
            "id": "pb", "type": "progress_bar", "progress_variant": "segmented", "total_segments": 6, "filled_segments": 2,
            "bar_height": 12, "corner_radius": 0, "segment_gap": 8, "bar_color": "#FF00FF", "track_color": "#DDDDDD",
            "show_label": false, "field_config": fc,
        ]
        extra.forEach { b[$0.key] = $0.value }
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [b]))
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
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    private func isMagenta(_ r: Pixels, _ x: Int, _ y: Int) -> Bool {
        let i = (y * r.w + x) * 4
        return r.px[i] > 200 && r.px[i + 1] < 90 && r.px[i + 2] > 200
    }
    private func isTrack(_ r: Pixels, _ x: Int, _ y: Int) -> Bool {
        let i = (y * r.w + x) * 4
        return (200...235).contains(Int(r.px[i])) && (200...235).contains(Int(r.px[i + 1]))
    }
    /// [left, top, right, bottom] in pixels of what `m` matches.
    private func box(_ r: Pixels, _ m: (Int, Int) -> Bool) -> [Int]? {
        var l = Int.max, t = Int.max, rr = -1, b = -1
        for y in 0..<r.h { for x in 0..<r.w where m(x, y) { l = min(l, x); t = min(t, y); rr = max(rr, x); b = max(b, y) } }
        return rr < 0 ? nil : [l, t, rr, b]
    }

    func testAProportionalFillEndsPartWayThroughASegment() throws {
        let whole = try pixels([:], ["progress_value": 0.45])
        let c = try XCTUnwrap(box(whole) { isMagenta(whole, $0, $1) }, "harness: the magenta fill is visible")
        let bar = try XCTUnwrap(box(whole) { isMagenta(whole, $0, $1) || isTrack(whole, $0, $1) })
        let gap = 8 * whole.scale
        let seg = (CGFloat(bar[2] - bar[0] + 1) - 5 * gap) / 6
        XCTAssertEqual(CGFloat(c[2] - bar[0] + 1), 2 * seg + gap, accuracy: 3, "control: two whole segments")
        let pr = try pixels(["segment_fill": "proportional"], ["progress_value": 0.45])
        let p = try XCTUnwrap(box(pr) { isMagenta(pr, $0, $1) })
        XCTAssertEqual(CGFloat(p[2] - bar[0] + 1), 2 * (seg + gap) + 0.7 * seg, accuracy: 3, "the fill ends 70% into the third segment")
    }

    func testACapsuleTrackRoundsOnlyItsOuterEnds() throws {
        let square = try pixels([:], ["filled_segments": 6])
        let s = try XCTUnwrap(box(square) { isMagenta(square, $0, $1) })
        XCTAssertTrue(isMagenta(square, s[0], s[1]), "control: radius 0 draws a square outer corner")
        let cap = try pixels(["segment_track_shape": "capsule"], ["filled_segments": 6])
        let b = try XCTUnwrap(box(cap) { isMagenta(cap, $0, $1) })
        XCTAssertFalse(isMagenta(cap, b[0], b[1]), "the outer top-left corner is rounded away")
        XCTAssertFalse(isMagenta(cap, b[2], b[1]), "the outer top-right corner is rounded away")
        let mid = (b[1] + b[3]) / 2
        XCTAssertTrue(isMagenta(cap, b[0] + 1, mid), "the left end is still drawn at mid-height")
        var x = b[0]
        while isMagenta(cap, x, mid) { x += 1 }
        while !isMagenta(cap, x, mid) { x += 1 }
        XCTAssertTrue(isMagenta(cap, x, b[1]), "an inner segment end is square")
    }

    /// Lengths of the magenta runs along the bar's centre row.
    private func runs(_ r: Pixels) throws -> [Int] {
        let b = try XCTUnwrap(box(r) { isMagenta(r, $0, $1) }, "harness: the magenta fill is not visible")
        let y = (b[1] + b[3]) / 2
        var out: [Int] = [], n = 0
        for x in b[0]...(b[2] + 1) { if x <= b[2] && isMagenta(r, x, y) { n += 1 } else if n > 0 { out.append(n); n = 0 } }
        return out
    }

    /// `segment_weights`: six segments in a 25/25/25/10/10/5 track, all filled; the magenta runs have the weighted widths
    /// (red before: six equal segments). Control: unset draws six equal runs.
    func testWeightedSegmentsShareTheTrackByWeight() throws {
        let equal = try runs(try pixels([:], ["filled_segments": 6]))
        XCTAssertEqual(equal.count, 6, "control: six runs \(equal)")
        XCTAssertLessThanOrEqual((equal.max() ?? 0) - (equal.min() ?? 0), 2, "control: equal runs \(equal)")
        let w = try runs(try pixels(["segment_weights": [25, 25, 25, 10, 10, 5]], ["filled_segments": 6]))
        XCTAssertEqual(w.count, 6, "six runs \(w)")
        let unit = Double(w.reduce(0, +)) / 100
        for (i, k) in [25, 25, 25, 10, 10, 5].enumerated() where i < w.count {
            XCTAssertLessThan(abs(Double(w[i]) - Double(k) * unit), 3, "run \(i) is \(k)% of the track: \(w[i])")
        }
    }
}
