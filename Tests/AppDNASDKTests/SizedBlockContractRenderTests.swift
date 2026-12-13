import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// The shared sized-block contract (`render-contract/sized_block.contract.json`): a sized block whose block_style paints
/// a box draws that box over the whole sized box (border box, padding inside, margins outside). Every case is rendered
/// through the real step renderer under a magenta bar and its painted box is measured: by its fill, else its border.
@MainActor
final class SizedBlockContractRenderTests: G10RenderCase {
    private func hexMatch(_ hex: String, tol: Int = 24) -> Match {
        let h = hex.dropFirst()
        let r = Int(h.prefix(2), radix: 16) ?? 0, g = Int(h.dropFirst(2).prefix(2), radix: 16) ?? 0, b = Int(h.dropFirst(4).prefix(2), radix: 16) ?? 0
        return { pr, pg, pb in abs(Int(pr) - r) <= tol && abs(Int(pg) - g) <= tol && abs(Int(pb) - b) <= tol }
    }

    func testEveryContractCase() throws {
        let root = try XCTUnwrap(SharedFixtureTests.fixturesRootURL())
        let data = try Data(contentsOf: root.appendingPathComponent("render-contract/sized_block.contract.json"))
        let contract = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let cases = try XCTUnwrap(contract["cases"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(cases.count, 3)
        let bar: [String: Any] = ["id": "a", "type": "text", "text": "Bar", "style": ["font_size": 16, "color": "#FF00FF"],
                                  "block_style": ["background_color": "#FF00FF"]]
        for c in cases {
            let id = c["id"] as? String ?? "?"
            let block = try XCTUnwrap(c["block"] as? [String: Any], id)
            let expect = try XCTUnwrap(c["expect"] as? [String: Any], id)
            let bs = block["block_style"] as? [String: Any] ?? [:]
            let fill = bs["background_color"] as? String ?? "#000000"
            // a near-white fill is measured by its border instead
            let paint = (fill.uppercased() == "#FFF7E6") ? (bs["border_color"] as? String ?? fill) : fill
            let r = try pixels(render([bar, block], height: 400), height: 400)
            let b0 = try XCTUnwrap(box(r, magenta), "\(id): CONTROL the bar is drawn")
            let painted = try XCTUnwrap(box(r, hexMatch(paint)), "\(id): the painted box is drawn")
            NSLog("[g10-sized-contract] \(id) bar=\(b0) box=\(painted)")
            XCTAssertEqual(Double(painted.width), (expect["width"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1.5, "\(id) width")
            XCTAssertEqual(Double(painted.height), (expect["height"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1.5, "\(id) height")
            XCTAssertEqual(Double(painted.minY - b0.maxY), (expect["gap_above"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1.5, "\(id) gap above")
            if let xIn = (expect["x_in"] as? NSNumber)?.doubleValue, let ew = (block["element_width"] as? String).flatMap({ Double($0.replacingOccurrences(of: "px", with: "")) }) {
                // the sized box is centred in the column (the bar's span), so its left edge is the column's centre - width / 2
                let sizedLeft = Double(b0.midX) - ew / 2
                XCTAssertEqual(Double(painted.minX) - sizedLeft, xIn, accuracy: 1.5, "\(id) x_in")
            }
        }
    }
}
