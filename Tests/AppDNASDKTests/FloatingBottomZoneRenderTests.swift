import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 `bottom_zone_floats` floats the bottom zone (a narrow right-aligned CTA) over the scrolling content, RENDERED
 through the real `OnboardingFlowHost` and read back as pixels: blue rows are drawn in the band beside the CTA, and
 `bottom_zone_fade` tints the edge just above the CTA towards its colour. RED before: there was no fade at all. THE
 CONTROL: a fade authored on a step that does not float draws nothing. The unset band is PRINTED, not asserted: the zone
 is a `safeAreaInset`, under which a SwiftUI scroll view may already draw (Rule 34 — what iOS draws there today is the
 open question recorded in the issue). Mirrors Android `FloatingBottomZoneRenderTest`.
*/
@MainActor
final class FloatingBottomZoneRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    private func pixels(layoutExtra: String) throws -> (px: [UInt8], w: Int, h: Int, scale: CGFloat) {
        let rows = (0..<30).map { ##"{"id":"r\##($0)","type":"text","text":"Row \##($0)","style":{"font_size":28,"color":"#0000FF"}}"## }.joined(separator: ",")
        let button = ##"{"id":"go","type":"button","text":"Go","action":"next","zone":"bottom","element_width":"auto","horizontal_align":"right","bg_color":"#00AA00"}"##
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":false,"dismiss_allowed":false,"allow_back":false},"steps":[{"id":"s","type":"custom","layout":{"content_blocks":["## + rows + "," + button + "]" + layoutExtra + "}}]}"
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
            .frame(width: size.width, height: size.height).background(Color.white)
        // Hosted in a real window and read once the step has SETTLED: a single synchronous snapshot raced the flow
        // host's first frames, and on a slower simulator (CI's iPhone 16) the step content was not drawn yet while the
        // chrome already was.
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
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    /// The CTA's band: the rows (in px) where the green button is drawn, and its left edge.
    private func ctaBand(_ p: (px: [UInt8], w: Int, h: Int, scale: CGFloat)) -> (top: Int, bottom: Int, left: Int)? {
        var top = -1, bottom = -1, left = p.w
        for y in 0..<p.h { for x in 0..<p.w {
            let i = (y * p.w + x) * 4
            if p.px[i] < 40 && p.px[i + 1] > 150 && p.px[i + 2] < 40 { if top < 0 { top = y }; bottom = y; left = min(left, x) }
        } }
        return top < 0 ? nil : (top, bottom, left)
    }

    private func blueBeside(_ p: (px: [UInt8], w: Int, h: Int, scale: CGFloat), _ band: (top: Int, bottom: Int, left: Int)) -> Int {
        var n = 0
        for y in band.top...band.bottom { for x in 0..<max(0, band.left - 30) {
            let i = (y * p.w + x) * 4
            if p.px[i + 2] > 180 && p.px[i] < 120 && p.px[i + 1] < 120 { n += 1 }
        } }
        return n
    }

    func testTheContentRunsUnderAFloatingCtaWithItsFade() throws {
        // The rows under the CTA are counted on a floating zone WITHOUT a fade: the fade is drawn over the content it
        // runs under (that is what it is for), so with it the rows beside the CTA are tinted towards the fade colour and
        // no longer read as blue. Settled frames on iPhone 16, 10 Dec: rows drawn to the screen's foot beside the CTA,
        // magenta-tinted under the fade.
        let bare = try pixels(layoutExtra: ##","bottom_zone_floats":true"##)
        let bareBand = try XCTUnwrap(ctaBand(bare), "the CTA is drawn")
        XCTAssertGreaterThan(blueBeside(bare, bareBand), 50, "rows are drawn in the CTA's band")
        let floating = try pixels(layoutExtra: ##","bottom_zone_floats":true,"bottom_zone_fade":{"color":"#FF00FF","height":80}"##)
        let band = try XCTUnwrap(ctaBand(floating), "the CTA is drawn")
        let y = band.top - Int(6 * floating.scale)
        let i = (y * floating.w + 2) * 4
        XCTAssertTrue(floating.px[i] > 200 && floating.px[i + 2] > 200 && floating.px[i + 1] < 200, "the fade tints the edge above the CTA")

        let unset = try pixels(layoutExtra: ##","bottom_zone_fade":{"color":"#FF00FF","height":80}"##)
        let uband = try XCTUnwrap(ctaBand(unset))
        let uy = uband.top - Int(6 * unset.scale)
        let ui = (uy * unset.w + 2) * 4
        XCTAssertFalse(unset.px[ui] > 200 && unset.px[ui + 2] > 200 && unset.px[ui + 1] < 200, "CONTROL: a fade on a step that does not float draws nothing")
        print("[floating-zone] unset: blue px beside the CTA = \(blueBeside(unset, uband)) (Rule 34: what iOS draws under an unfloated zone)")
    }
}
