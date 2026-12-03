import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2808 — `field_config.button_shadow_*` draws a drop shadow on a button's own shape, through the REAL
 `ContentBlockRendererView`: a red shadow on a white page under a blue pill shows as red pixels below the pill. THE
 CONTROL, in the same test: the same pill unset draws no red at all, so a harness that cannot see a shadow fails rather
 than passes. A `text` button never draws one. Mirrors Android `ButtonShadowRenderTest`. Synthetic data only.
*/
@MainActor
final class ButtonShadowRenderTests: XCTestCase {
    private let size = CGSize(width: 360, height: 140)

    private func blocks(_ variant: String, _ fc: [String: Any]) throws -> [ContentBlock] {
        let raw: [String: Any] = ["id": "b", "type": "button", "variant": variant, "text": "Go on", "action": "next",
                                  "bg_color": "#2040FF", "text_color": variant == "text" ? "#2040FF" : "#FFFFFF",
                                  "button_corner_radius": 26, "button_height": 52, "element_width": "auto", "field_config": fc]
        return try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
    }

    /// Red pixels in the frame.
    private func redPixels(_ blocks: [ContentBlock]) throws -> Int {
        let view = ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(24).frame(width: size.width, height: size.height).background(Color.white)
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
        var red = 0, blue = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            if px[i] > 200 && px[i + 1] < 235 && px[i + 2] < 235 && Int(px[i]) - Int(px[i + 1]) > 15 { red += 1 }
            if px[i + 2] > 180 && px[i] < 120 { blue += 1 }
        }
        XCTAssertGreaterThan(blue, 100, "harness: the blue face (or label) is visible")
        return red
    }

    private let shadow: [String: Any] = ["button_shadow_color": "#FF0000", "button_shadow_blur": 8, "button_shadow_y": 8]

    func testAShadowedPillDrawsItsShadow() throws {
        let control = try redPixels(blocks("primary", [:]))
        let shadowed = try redPixels(blocks("primary", shadow))
        NSLog("[button-shadow] primary control=\(control) shadowed=\(shadowed)")
        XCTAssertEqual(control, 0, "CONTROL: unset draws no shadow")
        XCTAssertGreaterThan(shadowed, 200, "the pill casts its shadow")
    }

    func testATextButtonNeverDrawsOne() throws {
        XCTAssertEqual(try redPixels(blocks("text", shadow)), 0)
        XCTAssertNil(ButtonShadowLook.resolve(nil))
        XCTAssertEqual(ButtonShadowLook.resolve(["button_shadow_color": "#00000026"])?.y, 2)
    }
}
