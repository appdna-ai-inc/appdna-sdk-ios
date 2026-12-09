import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// An onboarding image block whose picture has not arrived draws a subtle fill AT THE BLOCK'S SIZE (the shimmer's base),
/// not a spinner or a box of its own size. Uses only the block JSON, so it runs against the old renderer too (red:
/// a small spinner, no fill across the block). Read on a red page: the fill is a grey tint of red.
@MainActor
final class ImageLoadingBlockRenderTests: G10RenderCase {
    // 8% neutral grey over #FF0000 is about (245, 10, 10); the band adds more grey.
    let tintedRed: Match = { r, g, b in r > 225 && r < 252 && g >= 5 && g < 45 && b >= 5 && b < 45 && abs(Int(g) - Int(b)) < 6 }
    let pureRed: Match = { r, g, b in r > 250 && g < 3 && b < 3 }

    func testALoadingImageBlockIsFilledAtItsOwnSize() throws {
        // A URL nothing answers, so the block stays in its loading phase while the frame is drawn.
        let blocks: [[String: Any]] = [["id": "img", "type": "image", "image_url": "https://127.0.0.1:9/never.png", "height": 140]]
        let r = try pixels(render(blocks, background: Color(red: 1, green: 0, blue: 0)))
        let fill = box(r, tintedRed)
        NSLog("[g10-image-loading] fill box=\(String(describing: fill)) tinted=\(count(r, tintedRed)) red=\(count(r, pureRed))")
        XCTAssertGreaterThan(count(r, pureRed), 1000, "control: the red page is drawn and read")
        let b = try XCTUnwrap(fill, "a loading image block draws a fill")
        XCTAssertEqual(b.height, 140, accuracy: 2, "the fill is the block's authored height")
        XCTAssertEqual(b.width, size.width - 48, accuracy: 2, "the fill spans the block's width")
    }
}
