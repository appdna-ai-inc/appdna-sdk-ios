import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 a headline slider's big value is ONE line exactly its font size (the console's `leading-none`), RENDERED through the
 real `ContentBlockRendererView` and read back as ink. The layout is pinned to the top, so the track's top edge moves by
 exactly the value line's growth: from value_font_size 30 to 70 it moves 40pt (1.0 x 40). Red before the fix: the
 natural line (~1.19 x the size) moved it ~47.6pt. CONTROL in the same test: the harness sees the blue track in both
 renders. Synthetic data only. Mirrors Android `SliderHeadlineRenderTest.theValueLineIsItsFontSize` and the shared
 fixture `dto_parsing/slider_headline_value_line`.
*/
@MainActor
final class SliderHeadlineValueLineRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 320)

    /// The first row (in points from the top) holding the blue track, and how many blue pixels the render has.
    private func trackTop(valueFontSize: Int) throws -> (top: Double, blue: Int) {
        let fc: [String: Any] = ["slider_style": "headline", "min_value": 0, "max_value": 10, "step": 1, "default_value": 5,
                                 "value_font_size": valueFontSize, "value_color": "#FFFFFF"]
        let raw: [[String: Any]] = [["id": "sl", "type": "input_slider", "field_id": "pace", "field_config": fc,
                                     "field_style": ["track_color": "#0000FF", "fill_color": "#0000FF", "thumb_color": "#FFFFFF"]]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        let view = VStack(spacing: 0) {
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(24)
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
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
        var first = -1, blue = 0
        for y in 0..<cg.height {
            var rowBlue = 0
            for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if px[i] < 60 && px[i + 1] < 60 && px[i + 2] > 200 { rowBlue += 1 }
            }
            blue += rowBlue
            if first < 0 && rowBlue >= 20 { first = y }
        }
        let scale = Double(cg.height) / Double(size.height)
        return (Double(first) / scale, blue)
    }

    func testTheValueLineIsItsFontSize() throws {
        let small = try trackTop(valueFontSize: 30)
        let large = try trackTop(valueFontSize: 70)
        NSLog("[g10-slider-value-line] track top at 30: \(small.top) at 70: \(large.top) moved \(large.top - small.top) (blue \(small.blue)/\(large.blue))")
        XCTAssertGreaterThan(small.blue, 100, "harness: the blue track is visible at 30")
        XCTAssertGreaterThan(large.blue, 100, "harness: the blue track is visible at 70")
        XCTAssertGreaterThanOrEqual(small.top, 0, "harness: a blue row was found")
        XCTAssertEqual(large.top - small.top, 40, accuracy: 1.5, "the value line grows 1.0 x the size (leading-none), not ~1.19 x")
    }
}
