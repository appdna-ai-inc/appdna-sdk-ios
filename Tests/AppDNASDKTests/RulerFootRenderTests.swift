import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 The measurement ruler as the console's `MRuler` draws it. The band (`ruler_fill_color`, green) is
 max(56, major tick (+16 with numbers), needle) tall; the ticks (magenta) stand on its foot; the needle (blue) hangs from
 its top; the selected column's centre is under the needle, so no tick line stands beside it. Rendered in a live window
 (the tape scrolls to its value on appear) and read as pixels. The authored shape is the walked one: tick 1 x 30 / 50,
 pitch 9, needle 2 x 70, no numbers.
*/
@MainActor
final class RulerFootRenderTests: G10RenderCase {
    private let frameSize = CGSize(width: 393, height: 400)

    private func live(_ fc: [String: Any]) throws -> Pixels {
        let raw: [[String: Any]] = [["id": "w", "type": "wheel_picker", "field_id": "weight", "highlight_color": "#0000FF", "field_config": fc]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        let host = UIHostingController(rootView: ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .frame(width: frameSize.width, height: frameSize.height).background(Color.white)
            .environment(\.colorScheme, .light))
        let window = UIWindow(frame: CGRect(origin: .zero, size: frameSize))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        defer { window.isHidden = true }
        let image = UIGraphicsImageRenderer(size: frameSize).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / frameSize.width)
    }

    private func walked(_ extra: [String: Any] = [:]) -> [String: Any] {
        var fc: [String: Any] = [
            "measurement_type": "weight", "measurement_style": "ruler", "measurement_default": 77, "unit_default": "kg",
            "units": [["id": "kg", "label": "kg", "min": 30, "max": 200, "step": 0.1, "decimals": 1, "factor": 1, "offset": 0]],
            "ruler_labels": false, "tick_color": "#FF00FF", "major_tick_color": "#FF00FF", "needle_color": "#0000FF",
            "ruler_fill_color": "#00FF00", "tick_width": 1, "tick_height": 30, "major_tick_height": 50, "major_tick_interval": 10,
            "tick_spacing": 9, "needle_width": 2, "needle_height": 70,
        ]
        extra.forEach { fc[$0.key] = $0.value }
        return fc
    }

    private let green: Match = { r, g, b in r < 40 && g > 200 && b < 40 }
    private let blue: Match = { r, g, b in r < 40 && g < 40 && b > 200 }
    /// A tick over the white half or the green half (1pt ticks antialias, so a loose magenta cast).
    private let tickInk: Match = { r, g, b in Int(r) - Int(g) > 60 && Int(b) - Int(g) > 60 }

    func testTicksStandOnTheFootAndTheNeedleHangsFromTheTop() throws {
        let r = try live(walked())
        let band = try XCTUnwrap(box(r, green), "control: the band is drawn")
        let ticks = try XCTUnwrap(box(r, within: band.insetBy(dx: 0, dy: -30), tickInk), "control: the ticks are drawn")
        // The band's rows across the whole width (the shade stops at the needle, so its own box does not hold it).
        let rows = CGRect(x: 0, y: band.minY, width: frameSize.width, height: band.height)
        let needle = try XCTUnwrap(box(r, within: rows, blue), "control: the needle is drawn")
        NSLog("[g10-ruler] band=\(band) ticks=\(ticks) needle=\(needle)")
        XCTAssertEqual(band.height, 70, accuracy: 1.5, "the band is as tall as the needle (max(56, 50, 70))")
        XCTAssertEqual(ticks.maxY, band.maxY, accuracy: 1.5, "the ticks stand on the band's foot")
        XCTAssertEqual(needle.minY, band.minY, accuracy: 1.5, "the needle hangs from the band's top")
        XCTAssertEqual(needle.height, 70, accuracy: 1.5, "the needle is its authored length")
    }

    func testNoTickStandsBesideTheNeedle() throws {
        let r = try live(walked())
        let band = try XCTUnwrap(box(r, green), "control: the band is drawn")
        let needle = try XCTUnwrap(box(r, within: CGRect(x: 0, y: band.minY, width: frameSize.width, height: band.height), blue), "control: the needle is drawn")
        // The pitch is 9: the nearest neighbour columns are 9pt either side. Inside 3pt of the needle, no tick ink.
        let near = count(r, within: CGRect(x: needle.midX - 3.5, y: band.minY, width: 7, height: band.height), tickInk)
        let neighbour = count(r, within: CGRect(x: needle.midX + 6, y: band.minY, width: 6, height: band.height), tickInk)
        NSLog("[g10-ruler-centre] needle=\(needle) near=\(near) neighbour=\(neighbour)")
        XCTAssertGreaterThan(neighbour, 10, "control: the next column's tick is seen 9pt away")
        XCTAssertLessThan(near, 4, "no tick line beside the needle")
    }
}
