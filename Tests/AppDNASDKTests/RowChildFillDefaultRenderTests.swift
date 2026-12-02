import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2703 — RENDERED, through the real `ContentBlockRendererView`: a row of a 24 pt icon and a red label with
 `row_child_fill` UNSET draws the label right after the icon. On the old default (every child an equal share) the
 label started in the right half of the row, ~140 pt from the icon. THE CONTROL: the same row authored
 `row_child_fill: true` still draws the label in the right half — the measurement can see the old layout.
 Synthetic data.
*/
@MainActor
final class RowChildFillDefaultRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 120)

    /// The leftmost x (points) of a red label pixel.
    private func labelMinX(_ fill: Bool?) throws -> CGFloat {
        var raw: [String: Any] = ["id": "r", "type": "row", "children": [
            ["id": "i", "type": "icon", "icon_ref": ["library": "lucide", "name": "star", "color": "#0000FF"], "icon_size": 24],
            ["id": "t", "type": "text", "text": "LABEL", "style": ["font_size": 20, "font_weight": 700, "color": "#FF0000"]],
        ]]
        if let fill { raw["row_child_fill"] = fill }
        let data = try JSONSerialization.data(withJSONObject: [raw])
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: data)
        let view = ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16).frame(width: size.width, height: size.height).background(Color.white)
            .environment(\.googleAttributionBackdrop, .plain(hex: "#FFFFFF"))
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
        var minX = Int.max
        for y in 0..<cg.height { for x in 0..<cg.width {
            let i = (y * cg.width + x) * 4
            if px[i] > 200 && px[i + 1] < 60 && px[i + 2] < 60 { minX = min(minX, x) }
        } }
        XCTAssertNotEqual(minX, Int.max, "no label pixels drawn")
        return CGFloat(minX) * size.width / CGFloat(cg.width)
    }

    func testAnIconAndLabelRowWithFillUnsetDrawsTheLabelBesideTheIcon() throws {
        let unset = try labelMinX(nil)
        let filling = try labelMinX(true)
        NSLog("[row-child-fill] label x unset=\(unset) authored-true=\(filling)")
        XCTAssertGreaterThan(filling, size.width * 0.45, "control: an authored filling row keeps the label in the right half")
        XCTAssertLessThan(unset, size.width * 0.3, "an unset icon + label row split into halves (label at \(unset) pt)")
    }
}
