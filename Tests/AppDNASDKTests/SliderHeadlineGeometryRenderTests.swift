import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 a headline slider's `slider_track_inset`, RENDERED through the real `ContentBlockRendererView` and read back as
 ink: a pure-red track (fill and rest) inset 60pt each side lays down well under the red of the full-width track (red
 before the fix: the track always spanned the block). `stop_icon_size` reaches the parsed size. CONTROL in the same test:
 the harness sees the red track. Synthetic data only. Mirrors Android `SliderHeadlineRenderTest`.
*/
@MainActor
final class SliderHeadlineGeometryRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 200)

    private func ink(_ extra: [String: Any]) throws -> Int {
        var fc: [String: Any] = ["slider_style": "headline", "min_value": 0, "max_value": 10, "step": 1, "default_value": 5]
        for (k, v) in extra { fc[k] = v }
        let raw: [[String: Any]] = [["id": "sl", "type": "input_slider", "field_id": "pace", "field_config": fc,
                                     "field_style": ["track_color": "#FF0000", "fill_color": "#FF0000", "thumb_color": "#FFFFFF"]]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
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
        var n = 0
        for i in stride(from: 0, to: px.count, by: 4) where px[i] > 200 && px[i + 1] < 60 && px[i + 2] < 60 { n += 1 }
        return n
    }

    func testTheTrackIsInsetAndTheStopSizeParses() throws {
        let full = try ink([:])
        XCTAssertGreaterThan(full, 200, "harness: the red track is visible")
        let inset = try ink(["slider_track_inset": 60])
        NSLog("[slider-geometry] full=\(full) inset=\(inset)")
        XCTAssertLessThan(Double(inset), Double(full) * 0.8, "a 60pt inset each side draws a shorter track")
        XCTAssertEqual(SliderHeadline.stopSize(["stop_icon_size": "56"]), 56)
        XCTAssertEqual(SliderHeadline.stopSize([:]), 32)
    }

    /// CONTROL, standalone: the full-width track is visible, and a zero or unreadable inset draws exactly that track.
    func testControlZeroOrUnreadableInsetDrawsTheFullTrack() throws {
        let full = try ink([:])
        XCTAssertGreaterThan(full, 200, "harness: the red track is visible")
        XCTAssertEqual(try ink(["slider_track_inset": 0]), full, "a zero inset is the unset look")
        XCTAssertEqual(try ink(["slider_track_inset": "edge"]), full, "an unreadable inset is the unset look")
    }
}
