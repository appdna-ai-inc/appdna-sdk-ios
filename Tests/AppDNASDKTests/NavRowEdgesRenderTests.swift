import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 Where the nav row's contents start and end, RENDERED through the real `OnboardingFlowHost` and read off pixels. The figures
 are the console's: 8 of row inset, a 44 slot at the start, 8 beside the bar, 8 after an accessory, for a flow published under
 rules 3. Before, and still for an older stamp, the track runs from 75 to 24 from the edges. THE CONTROL: a bar above the row keeps its own 16 on each side. Mirrors Android
 `NavRowEdgesRenderTest`. Synthetic data only.
*/
@MainActor
final class NavRowEdgesRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    /// The distances of the red track and the blue pill from the left and the right edge, in points.
    private func edges(_ extra: String, placement: String = "nav_row", rules: Int? = 3) throws -> (track: (CGFloat, CGFloat)?, pill: (CGFloat, CGFloat)?) {
        let stamp: String = rules.map { ",\"placement_rules\":\($0)" } ?? ""
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":true,"progress_style":"continuous_bar","progress_height":8,"progress_placement":"\##(placement)","progress_color":"#FF0000","progress_track_color":"#FF0000","allow_back":true,"dismiss_allowed":false\##(stamp)\##(extra)},"steps":[{"id":"a","type":"custom","layout":{"content_blocks":[{"id":"h","type":"text","text":"Screen"}]}},{"id":"b","type":"custom","layout":{"content_blocks":[{"id":"h","type":"text","text":"Screen"}]}}]}"##
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
            .frame(width: size.width, height: size.height).background(Color.white)
        let h = HostedStep(view.environment(\.colorScheme, .light))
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
        func span(_ hit: (UInt8, UInt8, UInt8) -> Bool) -> (CGFloat, CGFloat)? {
            var l = Int.max, r = -1
            for y in 0..<(cg.height / 4) { for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if hit(px[i], px[i + 1], px[i + 2]) { l = min(l, x); r = max(r, x) }
            } }
            return r < 0 ? nil : (CGFloat(l) / scale, CGFloat(cg.width - 1 - r) / scale)
        }
        let track = span { $0 > 220 && $1 < 70 && $2 < 70 }
        let pill = span { $2 > 220 && $0 < 70 && $1 < 70 }
        NSLog("[nav-row] \(placement) \(extra) track=\(String(describing: track)) pill=\(String(describing: pill))")
        return (track, pill)
    }

    func testTheTrackRunsFromTheSlotToTheRowsEnd() throws {
        let t = try XCTUnwrap(try edges("").track, "the track is drawn")
        XCTAssertEqual(t.0, 60, accuracy: 1.2)
        XCTAssertEqual(t.1, 16, accuracy: 1.2)
    }

    func testTheRowsInsetMovesBothEnds() throws {
        let t = try XCTUnwrap(try edges(##","dismiss_button_style":{"inset":0}"##).track)
        XCTAssertEqual(t.0, 52, accuracy: 1.2)
        XCTAssertEqual(t.1, 8, accuracy: 1.2)
    }

    private let pill = ##","nav_accessory":{"type":"pill","text":"EN","background_color":"#0000FF","text_color":"#FFFFFF"}"##

    func testAnAccessoryEnds16FromTheEdgeAndTheTrack8BeforeIt() throws {
        let e = try edges(pill)
        let p = try XCTUnwrap(e.pill), t = try XCTUnwrap(e.track)
        XCTAssertEqual(p.1, 16, accuracy: 1.2)
        XCTAssertEqual(t.0, 60, accuracy: 1.2)
        XCTAssertEqual(t.1, (393 - p.0) + 8, accuracy: 1.5)
    }

    func testControlABarAboveTheRowKeeps16OnEachSide() throws {
        let e = try edges(pill, placement: "top")
        let p = try XCTUnwrap(e.pill), t = try XCTUnwrap(e.track)
        XCTAssertEqual(t.0, 16, accuracy: 1.2)
        XCTAssertEqual(t.1, 16, accuracy: 1.2)
        XCTAssertEqual(p.1, 16, accuracy: 1.2)
    }

    /// A flow published before rules 3 keeps the row this SDK always drew (the row's code for those stamps is release 2's, line for
    /// line): beside a drawn back control the track runs from 75 to 24 from the edges (measured on the released SDK); on a step with
    /// no back control its empty 44 slot takes no stack spacing, so the track starts at 68. Control for every figure above.
    func testAFlowPublishedBeforeRules3KeepsItsRow() throws {
        let backShown = ##","back_button_style":{"show_on_first":true}"##
        for rules in [nil, 1, 2] as [Int?] {
            let t = try XCTUnwrap(try edges(backShown, rules: rules).track, "the track is drawn")
            XCTAssertEqual(t.0, 75, accuracy: 1.5, "rules \(String(describing: rules)), back drawn: left")
            XCTAssertEqual(t.1, 24, accuracy: 1.5, "rules \(String(describing: rules)), back drawn: right")
            let bare = try XCTUnwrap(try edges("", rules: rules).track, "the track is drawn")
            XCTAssertEqual(bare.0, 68, accuracy: 1.5, "rules \(String(describing: rules)), no back: left")
            XCTAssertEqual(bare.1, 24, accuracy: 1.5, "rules \(String(describing: rules)), no back: right")
        }
        let three = try XCTUnwrap(try edges(backShown, rules: 3).track)
        XCTAssertEqual(three.0, 60, accuracy: 1.2, "CONTROL: under rules 3 the drawn back control leaves the track at 60")
    }

    /// Authored ends (`progress_inset_left` / `_right`): from the screen's edges, whatever the rules, the row or its inset.
    func testTheAuthoredEndsHold() throws {
        let ends = ##","progress_inset_left":82,"progress_inset_right":60"##
        let inset = ##","dismiss_button_style":{"inset":0}"##
        for (name, extra, placement, rules) in [("rules 3", ends, "nav_row", 3), ("rules 2", ends, "nav_row", 2), ("inset 0", ends + inset, "nav_row", 3), ("above the row", ends, "top", 3)] {
            let t = try XCTUnwrap(try edges(extra, placement: placement, rules: rules).track, "the track is drawn")
            XCTAssertEqual(t.0, 82, accuracy: 1.2, "\(name): left")
            XCTAssertEqual(t.1, 60, accuracy: 1.2, "\(name): right")
        }
        let one = try XCTUnwrap(try edges(##","progress_inset_right":82"##).track)
        XCTAssertEqual(one.0, 82, accuracy: 1.2, "one alone centres the bar")
        let out = try XCTUnwrap(try edges(##","progress_inset_left":200"##).track)
        XCTAssertEqual(out.0, 60, accuracy: 1.2, "CONTROL: out of range is unset")
    }
}
