import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 `center_zone_fill`: a title at the top, a blue group in the centre zone and a green pinned button, RENDERED through the real
 `OnboardingFlowHost` and read off pixels. On, the space above the group (to the red title) equals the space under it (to the
 button) at a short and a tall height; a group taller than that space starts where it does unset and does not cover the button.
 THE CONTROL: unset, the group sits 32 under the title at both heights. RED before: the key did nothing. Mirrors Android
 `CenterZoneFillRenderTest`. Synthetic data only.
*/
@MainActor
final class CenterZoneFillRenderTests: XCTestCase {
    /// The red title's, the blue group's and the green button's first and last drawn rows, in points.
    private func bands(height: CGFloat, rows: Int, extra: String) throws -> (title: (CGFloat, CGFloat), group: (CGFloat, CGFloat), button: (CGFloat, CGFloat)) {
        let size = CGSize(width: 393, height: height)
        let group = (0..<rows).map { ##"{"id":"r\##($0)","type":"text","text":"HHHH","vertical_align":"center","style":{"font_size":28,"color":"#0000FF"}}"## }.joined(separator: ",")
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":false,"dismiss_allowed":false,"allow_back":false},"steps":[{"id":"s","type":"custom","layout":{"content_blocks":[{"id":"t","type":"text","text":"HHHH","style":{"font_size":28,"color":"#FF0000"}},"## + group
            + ##",{"id":"go","type":"button","text":"","action":"next","zone":"bottom","bg_color":"#00AA00","button_corner_radius":0}]"## + extra + "}}]}"
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
            .frame(width: size.width, height: size.height).background(Color.white)
        let h = HostedStep(view.environment(\.colorScheme, .light), size: size)
        defer { h.close() }
        h.spin(0.8)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = CGFloat(cg.width) / size.width
        func band(_ hit: (UInt8, UInt8, UInt8) -> Bool) -> (CGFloat, CGFloat)? {
            var top = -1, bottom = -1
            for y in 0..<cg.height { for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if hit(px[i], px[i + 1], px[i + 2]) { if top < 0 { top = y }; bottom = y; break }
            } }
            return top < 0 ? nil : (CGFloat(top) / scale, CGFloat(bottom + 1) / scale)
        }
        let title = try XCTUnwrap(band { $0 > 220 && $1 < 60 && $2 < 60 }, "the title is drawn")
        let blue = try XCTUnwrap(band { $2 > 220 && $0 < 60 && $1 < 60 }, "the group is drawn")
        let button = try XCTUnwrap(band { $0 < 40 && $1 > 150 && $2 < 40 }, "the button is drawn")
        NSLog("[center-fill] h=\(height) rows=\(rows) \(extra) title=\(title) group=\(blue) button=\(button)")
        return (title, blue, button)
    }

    /// The letters' own line box adds the same room above and below on every row, so equal gaps read as equal ink gaps within it.
    func testTheGroupIsCentredBetweenTheTitleAndTheButtonOnBothHeights() throws {
        for height in [CGFloat(667), 852] {
            let on = try bands(height: height, rows: 3, extra: ##","center_zone_fill":true"##)
            let above = on.group.0 - on.title.1, below = on.button.0 - on.group.1
            XCTAssertGreaterThan(above, 60, "the space is real at \(height)")
            XCTAssertEqual(above, below, accuracy: 16, "centred at \(height)")
            let off = try bands(height: height, rows: 3, extra: "")
            let unset = off.group.0 - off.title.1
            XCTAssertGreaterThan(unset, 28, "CONTROL: unset, 32 under the title plus the letters' line box")
            XCTAssertLessThan(unset, 60, "CONTROL: unset, 32 under the title plus the letters' line box")
            XCTAssertGreaterThan(above, unset + 30, "the key moved the group at \(height)")
        }
    }

    func testAGroupTallerThanTheSpaceStartsWhereItDoesUnset() throws {
        let on = try bands(height: 667, rows: 24, extra: ##","center_zone_fill":true"##)
        let off = try bands(height: 667, rows: 24, extra: "")
        XCTAssertEqual(on.group.0, off.group.0, accuracy: 1, "the same start")
        XCTAssertEqual(on.button.0, off.button.0, accuracy: 1, "the button did not move")
    }
}
