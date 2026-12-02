import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/**
 The paywall's overflow scroll cue, operated in a real key window: the REAL `PaywallRenderer` hosts a body taller than
 the screen, the test scrolls its `UIScrollView` to the end and back, and reads the pixels where the cue is drawn.

 Why a render test: on the simulator bridge the device-walk tool's scroll, swipe, pan and fling never moved this
 body, so a walk could show the cue on the first screen but could not prove it goes away at the end. This drives
 the same scroll view directly. Synthetic content only.
 */
final class PaywallScrollCueRenderTests: XCTestCase {
    private let size = CGSize(width: 402, height: 874)
    private let page = "#0B1026"

    private func config(rows: Int, scrollCue: String = "") throws -> PaywallConfig {
        // Short titles: a row's text ends left of the centre, so the only light mark in the centred band is the chevron (with
        // the cue off nothing covers the body there, and a long title crossing the centre read as a chevron).
        let items = (1...rows).map { "{ \"icon\": \"star\", \"title\": \"Item \($0)\" }" }.joined(separator: ",")
        let json = """
        {
          "id": "scroll_cue_\(rows)", "name": "Scroll cue",
          "layout": {
            "type": "stack", \(scrollCue)
            "background": { "type": "color", "value": "\(page)" },
            "sections": [
              { "id": "h", "type": "header", "config": { "title": "A synthetic headline" } },
              { "id": "f", "type": "features", "config": { "items": [\(items)] } },
              { "id": "p", "type": "plans", "config": {} },
              { "id": "c", "type": "cta", "zone": "bottom", "config": {} }
            ]
          },
          "plans": [
            { "id": "a", "product_id": "a", "label": "Yearly", "price_display": "$10/year", "is_default": true, "sort_order": 0 },
            { "id": "b", "product_id": "b", "label": "Monthly", "price_display": "$2/month", "sort_order": 1 }
          ],
          "cta": { "text": "Continue" },
          "dismiss": { "allowed": true, "style": "x_button" }
        }
        """
        return try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    private struct Hosted { let window: UIWindow; let host: UIViewController }

    private func host(_ config: PaywallConfig) -> Hosted {
        let view = PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .frame(width: size.width, height: size.height)
        let host = UIHostingController(rootView: view)
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        settle(0.8)
        return Hosted(window: window, host: host)
    }

    private func settle(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    /// The paywall body: the tallest vertical scroll view in the hierarchy.
    private func bodyScrollView(in view: UIView) -> UIScrollView? {
        var found: [UIScrollView] = []
        func walk(_ v: UIView) { if let s = v as? UIScrollView, s.bounds.height > 200 { found.append(s) }; v.subviews.forEach(walk) }
        walk(view)
        return found.max { $0.bounds.height < $1.bounds.height }
    }

    private func maxOffset(_ s: UIScrollView) -> CGFloat {
        s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height
    }

    private func snapshot(_ host: UIViewController, _ name: String? = nil) -> UIImage {
        let image = UIGraphicsImageRenderer(size: size).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        // Written for a reader to look at when APPDNA_SNAPSHOT_DIR is set, as SurfaceSnapshotTests does.
        if let name, let dir = ProcessInfo.processInfo.environment["APPDNA_SNAPSHOT_DIR"], let png = image.pngData() {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? png.write(to: URL(fileURLWithPath: "\(dir)/scroll_cue_\(name).png"))
        }
        return image
    }

    /// Rows (in points) in the lower half where a centred, light, cue-coloured mark is drawn on the dark page: the
    /// chevron is the page's readable ink (white) at 0.6, so its pixels are far brighter than the page.
    private func cueRows(_ image: UIImage, scrollBottom: CGFloat) -> [Int] {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return [] }
        let scale = CGFloat(cg.width) / size.width, bpr = cg.bytesPerRow, bpp = cg.bitsPerPixel / 8
        let cx = Int(size.width / 2 * scale)
        var rows: [Int] = []
        // The 16 points just above where the visible body ends: the chevron sits there, inside the 20pt layout padding a
        // body ends on, so at the end only the page colour is left in it.
        let top = Int((scrollBottom - 16) * scale), bottom = Int(scrollBottom * scale)
        for y in max(0, top)..<min(cg.height, bottom) {
            for x in (cx - Int(8 * scale))...(cx + Int(8 * scale)) {
                let o = y * bpr + x * bpp
                let lum = (Int(bytes[o]) + Int(bytes[o + 1]) + Int(bytes[o + 2])) / 3
                if lum > 110 { rows.append(Int(CGFloat(y) / scale)); break }
            }
        }
        return rows
    }

    /**
     The cue rows once the renderer has caught up with a scroll: polled every 0.1s until `drawn` matches what is
     expected, or 4s pass (then the last frame is returned and the assertion fails on it). A fixed 0.8s settle was
     enough on a warm simulator and too short on a cold one: the first run after a build took 7.9s for this test and
     the cue had not come back yet when the frame was read.
     */
    private func cueRows(_ host: UIViewController, _ name: String, scrollBottom: CGFloat, expectDrawn: Bool) -> [Int] {
        let deadline = Date().addingTimeInterval(4)
        var rows = cueRows(snapshot(host), scrollBottom: scrollBottom)
        while rows.isEmpty == expectDrawn && Date() < deadline {
            settle(0.1)
            rows = cueRows(snapshot(host), scrollBottom: scrollBottom)
        }
        _ = snapshot(host, name)
        return rows
    }

    func testTheCueShowsWhileTheBodyContinuesAndGoesAtTheEnd() throws {
        let h = host(try config(rows: 30))
        let s = try XCTUnwrap(bodyScrollView(in: h.host.view), "no paywall scroll view in the hosted hierarchy")
        let limit = maxOffset(s)
        XCTAssertGreaterThan(limit, 40, "the body must overflow for this test to mean anything (max offset \(limit))")
        // Where the visible body ends: the scroll view's bottom less the pinned group's inset.
        let visibleBottom = s.convert(CGPoint(x: 0, y: s.bounds.maxY - s.adjustedContentInset.bottom), to: h.host.view).y

        let atTop = cueRows(h.host, "top", scrollBottom: visibleBottom, expectDrawn: true)
        XCTAssertFalse(atTop.isEmpty, "🔴 at the top, with \(Int(limit))pt below, the chevron is drawn above the pinned group")

        s.setContentOffset(CGPoint(x: 0, y: limit), animated: false)
        let atEnd = cueRows(h.host, "end", scrollBottom: visibleBottom, expectDrawn: false)
        XCTAssertTrue(atEnd.isEmpty, "🔴 scrolled to the end the cue is gone, but light pixels remain at rows \(atEnd)")

        s.setContentOffset(CGPoint(x: 0, y: max(0, limit - 120)), animated: false)
        XCTAssertFalse(cueRows(h.host, "back", scrollBottom: visibleBottom, expectDrawn: true).isEmpty, "scrolled back up, the cue returns")
        print("[scroll-cue] max offset \(limit), visible bottom \(visibleBottom), cue rows at top \(atTop.prefix(4))…")
    }

    func testABodyThatFitsDrawsNoCue() throws {
        let h = host(try config(rows: 2))
        let s = try XCTUnwrap(bodyScrollView(in: h.host.view))
        XCTAssertLessThanOrEqual(maxOffset(s), 8, "control: two rows fit the screen")
        let visibleBottom = s.convert(CGPoint(x: 0, y: s.bounds.maxY - s.adjustedContentInset.bottom), to: h.host.view).y
        XCTAssertTrue(cueRows(snapshot(h.host, "fits"), scrollBottom: visibleBottom).isEmpty, "a body that fits draws no cue")
    }

    /// `layout.scroll_cue: false`: the same overflowing body draws no chevron at the top (red on a renderer that ignores it).
    func testScrollCueFalseDrawsNoCueOnAnOverflowingBody() throws {
        let h = host(try config(rows: 30, scrollCue: "\"scroll_cue\": false,"))
        let s = try XCTUnwrap(bodyScrollView(in: h.host.view), "no paywall scroll view in the hosted hierarchy")
        XCTAssertGreaterThan(maxOffset(s), 40, "the body must overflow for this test to mean anything")
        let visibleBottom = s.convert(CGPoint(x: 0, y: s.bounds.maxY - s.adjustedContentInset.bottom), to: h.host.view).y
        XCTAssertTrue(cueRows(h.host, "off", scrollBottom: visibleBottom, expectDrawn: false).isEmpty, "no chevron with scroll_cue false")
        XCTAssertFalse(PaywallScrollCue.enabled(false))
        XCTAssertTrue(PaywallScrollCue.enabled(nil))
    }
}
