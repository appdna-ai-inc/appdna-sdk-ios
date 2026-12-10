import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 A headline slider's `slider_thumb_size` and `slider_thumb_shadow_*`, RENDERED through the real
 `ContentBlockRendererView` and read back as ink: a magenta thumb 40pt across lays down far more magenta than the
 default 24pt one, and an opaque blue shadow lays down blue under it (red before: the thumb was a fixed 24pt with a faint
 black shadow). CONTROL in the same test: the harness sees the default magenta thumb and no blue. Synthetic data only.
 Mirrors Android `SliderHeadlineRenderTest`.
*/
@MainActor
final class SliderHeadlineThumbRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 200)

    /// (magenta, blue) pixel counts.
    private func ink(_ extra: [String: Any]) throws -> (magenta: Int, blue: Int) {
        var fc: [String: Any] = ["slider_style": "headline", "min_value": 0, "max_value": 10, "step": 1, "default_value": 5]
        for (k, v) in extra { fc[k] = v }
        let raw: [[String: Any]] = [["id": "sl", "type": "input_slider", "field_id": "pace", "field_config": fc,
                                     "field_style": ["track_color": "#DDDDDD", "fill_color": "#DDDDDD", "thumb_color": "#FF00FF"]]]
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
        var m = 0, b = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            if px[i] > 200 && px[i + 1] < 90 && px[i + 2] > 200 { m += 1 }
            if px[i] < 120 && px[i + 1] < 120 && px[i + 2] > 180 { b += 1 }
        }
        return (m, b)
    }

    func testTheThumbTakesItsSizeAndShadow() throws {
        let plain = try ink([:])
        XCTAssertGreaterThan(plain.magenta, 200, "harness: the default magenta thumb is visible")
        XCTAssertEqual(plain.blue, 0, "control: no blue unset")
        let big = try ink(["slider_thumb_size": "40", "slider_thumb_shadow_color": "#0000FF", "slider_thumb_shadow_blur": 4, "slider_thumb_shadow_y": 6])
        NSLog("[slider-thumb] plain=\(plain) big=\(big)")
        XCTAssertGreaterThan(Double(big.magenta), Double(plain.magenta) * 2, "a 40pt thumb lays down far more magenta than 24pt")
        XCTAssertGreaterThan(big.blue, 30, "the authored blue shadow shows under the thumb")
    }

    /// CONTROL, standalone: the default magenta thumb is visible with no blue, and an unreadable size and a shadow with
    /// no colour draw exactly that thumb.
    func testControlUnreadableThumbSizeDrawsTheDefaultThumb() throws {
        let plain = try ink([:])
        XCTAssertGreaterThan(plain.magenta, 200, "harness: the default magenta thumb is visible")
        XCTAssertEqual(plain.blue, 0, "no blue unset")
        let unreadable = try ink(["slider_thumb_size": "huge"])
        XCTAssertEqual(unreadable.magenta, plain.magenta, "an unreadable thumb size is the unset look")
        XCTAssertEqual(unreadable.blue, 0)
    }
}
