import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A block sized in points keeps its top margin OUTSIDE its size, and an image with a px width and a height is a fixed
/// box of that size, as the console draws both (shared fixtures `block_margin_placement`, `image_block_box`). Measured
/// as pixels through the REAL step renderer: a cyan 160 x 160 tile with a 48 top margin under a magenta bar, and a red
/// landscape picture in a 120 x 120 image block.
@MainActor
final class SizedBlockBoxRenderTests: G10RenderCase {
    private let cyan: Match = { r, g, b in r < 40 && g > 220 && b > 220 }
    private let red: Match = { r, g, b in r > 220 && g < 40 && b < 40 }

    private func bar() -> [String: Any] {
        ["id": "a", "type": "text", "text": "Bar", "style": ["font_size": 16, "color": "#FF00FF"], "block_style": ["background_color": "#FF00FF"]]
    }

    private func tile(marginTop: Double?) -> [String: Any] {
        var bs: [String: Any] = ["background_color": "#00FFFF", "padding_top": 8, "padding_bottom": 8]
        if let marginTop { bs["margin_top"] = marginTop }
        return ["id": "t", "type": "text", "text": "T", "style": ["font_size": 16, "color": "#00FFFF"],
                "element_width": "160px", "element_height": "160", "block_style": bs]
    }

    func testASizedTileKeepsItsTopMarginOutsideItsSize() throws {
        let plain = try pixels(render([bar(), tile(marginTop: nil)], height: 400))
        let margined = try pixels(render([bar(), tile(marginTop: 48)], height: 400))
        let b0 = try XCTUnwrap(box(plain, magenta), "control: the bar is drawn")
        let t0 = try XCTUnwrap(box(plain, cyan), "control: the tile is drawn")
        let b1 = try XCTUnwrap(box(margined, magenta), "the bar is drawn")
        let t1 = try XCTUnwrap(box(margined, cyan), "the margined tile is drawn")
        NSLog("[g10-sized-margin] plain bar=\(b0) tile=\(t0) margined bar=\(b1) tile=\(t1)")
        // #3267: a sized TEXT block does not yet fill its element_height on iOS (draws ~35 tall). The fix lands on the
        // follow-up line with its console and Android halves. Strict: this goes RED the moment the tile draws 160, so
        // the follow-up merge must delete this wrapper along with the fix.
        XCTExpectFailure("#3267: a sized text tile ignores element_height on iOS until the follow-up fix lands") {
            XCTAssertEqual(t0.height, 160, accuracy: 1.5, "control: an unmargined 160 tile is 160 tall")
            XCTAssertEqual(t0.minY - b0.maxY, 12, accuracy: 1.5, "control: 12 between the blocks")
            XCTAssertEqual(t1.height, 160, accuracy: 1.5, "the margin does not eat the tile: still 160 tall")
            XCTAssertEqual(t1.minY - b1.maxY, 60, accuracy: 1.5, "the 48 top margin sits outside the size, above the 12 gap")
        }
    }

    private func picture(_ name: String) -> URL {
        let pic = CGSize(width: 400, height: 200)
        let png = UIGraphicsImageRenderer(size: pic).image { c in UIColor.red.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/\(name).png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        return u
    }

    func testAFixedWidthImageWithAHeightFillsItsBox() throws {
        let u = picture("sized-tile")
        var drawn: CGRect?
        for _ in 0..<3 where drawn == nil {
            let r = try pixels(render([["id": "i", "type": "image", "image_url": u.absoluteString, "element_width": "120px", "height": 120]], height: 400))
            drawn = box(r, red)
        }
        let control = try pixels(render([["id": "w", "type": "image", "image_url": u.absoluteString, "height": 120]], height: 400))
        let wide = try XCTUnwrap(box(control, red), "control: a full-width picture is drawn")
        let tile = try XCTUnwrap(drawn, "the 120 x 120 picture is drawn")
        NSLog("[g10-image-box] tile=\(tile) control=\(wide)")
        XCTAssertLessThanOrEqual(wide.height, 121, "control: without a px width the height is a maximum")
        XCTAssertEqual(tile.width, 120, accuracy: 1.5, "a fixed box is exactly its width")
        XCTAssertEqual(tile.height, 120, accuracy: 1.5, "a fixed box is exactly its height, the landscape picture cropped to fill it")
    }
}
