import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// #2975: a trailing_flush option picture is cropped to its row and never runs into the next one.
@MainActor
final class TrailingFlushImageClipRenderTests: G10RenderCase {
    // MARK: 8 — a trailing flush picture is clipped to its row (#2975)

    static let tallURL = "https://g10-fidelity.invalid/tall.png"
    static let wideURL = "https://g10-fidelity.invalid/wide.png"

    private func seedImages() {
        for (url, sz) in [(Self.tallURL, CGSize(width: 40, height: 400)), (Self.wideURL, CGSize(width: 400, height: 40))] {
            let png = UIGraphicsImageRenderer(size: sz).image { ctx in
                UIColor(red: 1, green: 0, blue: 1, alpha: 1).setFill()
                ctx.fill(CGRect(origin: .zero, size: sz))
            }.pngData()!
            let u = URL(string: url)!
            let response = HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!
            URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: png), for: URLRequest(url: u))
        }
    }

    private func flushRows(_ url: String) -> [[String: Any]] {
        [[
            "id": "s", "type": "input_select", "field_id": "pick",
            "field_config": ["display_style": "stacked", "option_image_position": "trailing_flush", "option_spacing": 12],
            "field_options": [
                ["id": "a", "label": "Alpha", "value": "a", "image_url": url],
                ["id": "b", "label": "Beta", "value": "b", "image_url": url],
            ],
        ]]
    }

    func testATallTrailingFlushPictureStaysInsideItsRow() throws {
        seedImages()
        // CONTROL: a wide picture fills its row by height, so the harness sees two row-tall magenta pictures.
        let wide = try pixels(render(flushRows(Self.wideURL)))
        let wideBox = try XCTUnwrap(box(wide, magenta), "control: the pictures are drawn")
        let tall = try pixels(render(flushRows(Self.tallURL)))
        let tallBox = try XCTUnwrap(box(tall, magenta), "the tall pictures are drawn")
        // Between the two rows (the 12pt gap), no picture: count a band at the middle of the pair.
        let midY = wideBox.midY
        let gapInk = count(tall, within: CGRect(x: wideBox.minX, y: midY - 2, width: wideBox.width, height: 4), magenta)
        let wideGapInk = count(wide, within: CGRect(x: wideBox.minX, y: midY - 2, width: wideBox.width, height: 4), magenta)
        NSLog("[g10-flush] wide=\(wideBox) tall=\(tallBox) gapInk=\(gapInk) wideGapInk=\(wideGapInk)")
        XCTAssertEqual(tallBox.height, wideBox.height, accuracy: 2, "a tall picture is cropped to its row, as a wide one is")
        XCTAssertEqual(gapInk, wideGapInk, "nothing of the picture runs into the gap between the rows")
    }
}
