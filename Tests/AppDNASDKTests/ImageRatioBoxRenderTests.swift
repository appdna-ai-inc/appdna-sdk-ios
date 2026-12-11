import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// An image block with both an aspect ratio and a height draws a box of exactly that ratio with the height as a
/// maximum, centred in the column (shared contract `render-contract/image_box.contract.json`): 1:1 with height 200 and a round corner is a
/// 200 circle, never a column-wide ellipse; 1:1 with height 120 is a 120 square. Measured as pixels through the REAL
/// step renderer, with a red landscape picture.
@MainActor
final class ImageRatioBoxRenderTests: G10RenderCase {
    private let red: Match = { r, g, b in r > 220 && g < 40 && b < 40 }

    private func picture(_ name: String) -> URL {
        let pic = CGSize(width: 600, height: 400)
        let png = UIGraphicsImageRenderer(size: pic).image { c in UIColor.red.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/\(name).png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        return u
    }

    private func drawn(_ block: [String: Any]) throws -> CGRect? {
        var found: CGRect?
        for _ in 0..<3 where found == nil {
            found = box(try pixels(render([block], height: 500)), red)
        }
        return found
    }

    private func image(_ u: URL, height: Double?, ratio: String?, radius: Double? = nil, width: String? = nil) -> [String: Any] {
        var b: [String: Any] = ["id": "i", "type": "image", "image_url": u.absoluteString]
        if let width { b["element_width"] = width }
        if let height { b["height"] = height }
        if let ratio { b["field_config"] = ["aspect_ratio": ratio] }
        if let radius { b["corner_radius"] = radius }
        return b
    }

    func testTheRatioWinsAndTheHeightIsAMaximum() throws {
        let u = picture("ratio-box")
        // CONTROL: without a ratio the picture spans the column (the column's width and centre are read from it).
        let column = try XCTUnwrap(try drawn(image(u, height: 120, ratio: nil)), "control: a full-width picture is drawn")
        XCTAssertGreaterThan(column.width, 300, "control: the column is wider than every box below")
        XCTAssertEqual(column.height, 120, accuracy: 1.5, "control: without a ratio the height is drawn")

        let circle = try XCTUnwrap(try drawn(image(u, height: 200, ratio: "1:1", radius: 9999)), "the circular 1:1 image is drawn")
        let square = try XCTUnwrap(try drawn(image(u, height: 120, ratio: "1:1", radius: 16)), "the 1:1 image with height 120 is drawn")
        let wide = try XCTUnwrap(try drawn(image(u, height: 100, ratio: "16:9")), "the 16:9 image with height 100 is drawn")
        let unset = try XCTUnwrap(try drawn(image(u, height: nil, ratio: "1:1")), "the 1:1 image with no height is drawn")
        NSLog("[g10-ratio-box] column=\(column) circle=\(circle) square=\(square) wide=\(wide) unset=\(unset)")

        XCTAssertEqual(circle.width, 200, accuracy: 1.5, "1:1 + height 200 + round: a 200 circle, not a column-wide ellipse")
        XCTAssertEqual(circle.height, 200, accuracy: 1.5)
        XCTAssertEqual(square.width, 120, accuracy: 1.5, "1:1 + height 120: a 120 square, the ratio is not dropped")
        XCTAssertEqual(square.height, 120, accuracy: 1.5)
        XCTAssertEqual(wide.width, 177.8, accuracy: 1.5, "16:9 + height 100: the height binds, 177.8 wide")
        XCTAssertEqual(wide.height, 100, accuracy: 1.5)
        XCTAssertEqual(unset.width, 200, accuracy: 1.5, "1:1 with no height: the default 200 is the maximum")
        XCTAssertEqual(unset.height, 200, accuracy: 1.5)
        // The ratio wins with a set element_width too: 16:9 + 200px + height 150 is min(200, 150 x 16/9) = 200 wide, 112.5 tall.
        let sized = try XCTUnwrap(try drawn(image(u, height: 150, ratio: "16:9", width: "200px")), "the sized 16:9 image is drawn")
        NSLog("[g10-ratio-box] sized=\(sized)")
        XCTAssertEqual(sized.width, 200, accuracy: 1.5, "a set element_width caps the width")
        XCTAssertEqual(sized.height, 112.5, accuracy: 1.5, "a set element_width keeps the ratio: 200 / (16/9)")
        // A set element_width wider than the column is capped by the column: 1:1 + 500px + height 400 is column-wide.
        let wideSized = try XCTUnwrap(try drawn(image(u, height: 400, ratio: "1:1", width: "500px")), "the 500px 1:1 image is drawn")
        NSLog("[g10-ratio-box] wideSized=\(wideSized)")
        XCTAssertEqual(wideSized.width, column.width, accuracy: 1.5, "a width wider than the column is capped by the column")
        XCTAssertEqual(wideSized.height, column.width, accuracy: 1.5, "and the ratio holds")
        XCTAssertGreaterThanOrEqual(wideSized.minX, column.minX - 1, "it does not overflow the column")
        for (name, r) in [("sized", sized), ("circle", circle), ("square", square), ("wide", wide), ("unset", unset)] {
            XCTAssertEqual(r.midX, column.midX, accuracy: 1.5, "\(name): the box is centred in the column")
        }
    }
}
