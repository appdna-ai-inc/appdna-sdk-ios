import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 a `social_login` provider's own `icon_size`, RENDERED through the real `ContentBlockRendererView` and read back as
 ink: a magenta email provider with its envelope on (`show_icon: true`) lays down more magenta with a 40pt envelope than
 with the default one (red before the fix: the envelope was fixed at `.body`). The CONTROL in the same test: the harness
 sees the label + envelope, and a decode that dropped the key draws exactly what unset draws. Synthetic data only.
 Mirrors Android `SocialIconSizeRenderTest`.
*/
@MainActor
final class SocialIconSizeRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 200)

    private func ink(_ iconSize: Any?) throws -> Int {
        var p: [String: Any] = ["type": "email", "label": "Continue with Email", "enabled": true, "text_color": "#FF00FF", "show_icon": true]
        if let iconSize { p["icon_size"] = iconSize }
        let raw: [[String: Any]] = [["id": "sl", "type": "social_login", "button_style": "outlined", "providers": [p]]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        XCTAssertEqual(SocialIconSizeLook.resolve(blocks.first?.providers?.first?.icon_size?.value),
                       SocialIconSizeLook.resolve(iconSize), "the decode keeps the key")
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

    func testTheGlyphIsDrawnAtTheProvidersOwnSize() throws {
        let unset = try ink(nil)
        XCTAssertGreaterThan(unset, 200, "harness: the magenta label and envelope are visible")
        let big = try ink("40")
        NSLog("[social-icon-size] unset=\(unset) big=\(big)")
        XCTAssertGreaterThan(Double(big), Double(unset) * 1.15, "a 40pt envelope (a numeric string) lays down more ink than the default")
    }

    /// CONTROL, standalone: an unreadable `icon_size` draws exactly the default envelope, and the harness sees it.
    func testControlUnreadableIconSizeDrawsTheDefaultGlyph() throws {
        let unset = try ink(nil)
        XCTAssertGreaterThan(unset, 200, "harness: the magenta label and envelope are visible")
        XCTAssertEqual(try ink("large"), unset, "an unreadable icon_size is the unset look")
    }
}
