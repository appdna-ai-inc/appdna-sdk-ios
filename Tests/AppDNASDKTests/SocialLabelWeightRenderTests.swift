import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 a `social_login` provider's own `font_weight`, RENDERED through the real `ContentBlockRendererView` and read back
 as ink: the same magenta "Continue with Email" label at a lighter weight lays down fewer magenta pixels, at a heavier one
 more. The CONTROL in the same test: unset draws exactly what an explicit 600 draws (the semibold it always was), so a
 harness that could not see the label, or a decode that dropped the key, fails rather than passes. Synthetic data only.
 Mirrors Android `SocialLabelWeightRenderTest`.
*/
@MainActor
final class SocialLabelWeightRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 200)

    private func ink(_ weight: Any?) throws -> Int {
        var p: [String: Any] = ["type": "email", "label": "Continue with Email", "enabled": true, "text_color": "#FF00FF"]
        if let weight { p["font_weight"] = weight }
        let raw: [[String: Any]] = [["id": "sl", "type": "social_login", "button_style": "outlined", "providers": [p]]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        XCTAssertEqual(SocialLabelWeightLook.resolve(blocks.first?.providers?.first?.font_weight?.value),
                       SocialLabelWeightLook.resolve(weight), "the decode keeps the key")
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
        for i in stride(from: 0, to: px.count, by: 4) where px[i] > 200 && px[i + 1] < 90 && px[i + 2] > 200 { n += 1 }
        return n
    }

    func testTheLabelIsDrawnAtTheProvidersOwnWeight() throws {
        let unset = try ink(nil)
        XCTAssertGreaterThan(unset, 200, "harness: the magenta label is visible")
        XCTAssertEqual(try ink(600), unset, "control: unset draws the semibold an explicit 600 draws")
        let light = try ink(300)
        let heavy = try ink("800")
        NSLog("[social-label-weight] light=\(light) unset=\(unset) heavy=\(heavy)")
        XCTAssertLessThan(Double(light), Double(unset) * 0.92, "300 lays down less ink than the default")
        XCTAssertGreaterThan(Double(heavy), Double(unset) * 1.08, "800 (a numeric string) lays down more ink than the default")
    }

    /// CONTROL, standalone: unset draws the semibold an explicit 600 draws, and the harness sees the label.
    func testControlUnsetDrawsTheSemiboldAnExplicit600Draws() throws {
        let unset = try ink(nil)
        XCTAssertGreaterThan(unset, 200, "harness: the magenta label is visible")
        XCTAssertEqual(try ink(600), unset, "unset is the semibold label")
    }
}
