import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 RENDERED, through the real `ContentBlockRendererView`, in a light and a dark trait: a text area whose field fill is
 authored magenta draws magenta inside its box. A `TextEditor` keeps its own system background (white / black) on
 top of anything behind it unless that layer is hidden, so the fill never showed. THE CONTROL: a single-line text field
 with the same fill, which the harness must also see as magenta. A harness that could not see the fill fails the
 control, not the assertion.
*/
@MainActor
final class TextAreaFillRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 260)

    private func magentaCount(_ type: String, _ style: UIUserInterfaceStyle) throws -> Int {
        let raw: [String: Any] = [
            "id": "f", "type": type, "field_id": "f", "field_label": "Field",
            "field_style": ["background_color": "#FF00FF", "border_color": "#00FF00", "corner_radius": 8],
        ]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
        let view = VStack {
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(24)
            Spacer()
        }
        .frame(width: size.width, height: size.height)
        .background(Color(white: 0.5))
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: style))
            .snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = CGFloat(cg.width) / size.width
        var n = 0
        for i in stride(from: 0, to: px.count, by: 4) where px[i] > 240 && px[i + 1] < 15 && px[i + 2] > 240 { n += 1 }
        return Int(CGFloat(n) / (scale * scale)) // in points²
    }

    func testATextAreaDrawsItsAuthoredFillInLightAndDark() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let control = try magentaCount("input_text", style)
            XCTAssertGreaterThan(control, 3_000, "control (\(style.rawValue)): the harness sees a text field's authored fill")
            let area = try magentaCount("input_textarea", style)
            // A three-line area (≥ 66 pt tall) across the width is far larger than the single-line control.
            XCTAssertGreaterThan(area, 10_000, "a text area draws its authored fill (\(style.rawValue)); got \(area) pt² of magenta")
        }
    }
}
