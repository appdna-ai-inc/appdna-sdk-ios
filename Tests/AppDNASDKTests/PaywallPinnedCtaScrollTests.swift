import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/**
 on an image or video page, a paywall body that is taller than the room above its pinned group must scroll, and
 its LAST section must end whole above the pinned group once scrolled to the end. Synthetic content only.

 The REAL `PaywallRenderer` is the root of a phone-sized key window (402 x 874) with a phone's safe area (59 / 34), so
 the pinned group's `.safeAreaInset` and the home indicator inset are both in play. Read back:
 - the body's `UIScrollView`: its frame, `contentSize`, `adjustedContentInset`, and the clamp a drag cannot pass;
 - a touch in the body lands on that scroll view;
 - pixels, at rest and with the offset walked to the clamp: the pinned group's top (its yellow guarantee row), and the
   last body section's bottom (a magenta box, or the green chip text).

 Colours: plan cards red, chip text cyan #00E5FF, the last box magenta #FF00FF, the guarantee row's green shield, the page a
 blue image (or black under a video).
 */
@MainActor
final class PaywallPinnedCtaScrollTests: XCTestCase {
    static let size = CGSize(width: 402, height: 874)
    static let insets = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)

    static func imageURL() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("paywall-2662-bg.png")
        if !FileManager.default.fileExists(atPath: url.path) {
            // Landscape on purpose: scaled to fill a portrait phone it is far wider than the screen.
            let img = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 800)).image { ctx in
                UIColor(red: 0x20 / 255, green: 0x40 / 255, blue: 0xA0 / 255, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 800))
            }
            try XCTUnwrap(img.pngData()).write(to: url)
        }
        return url
    }

    enum Last { case chips, box }

    private func paywall(background: String, last: Last, spacer: Int = 120) throws -> PaywallConfig {
        let lastSection: String
        switch last {
        case .chips:
            lastSection = ##"""
            { "id": "inc", "type": "features", "config": { "title": "Included", "layout_type": "chips",
                "items": [ { "text": "Chart reading" }, { "text": "Round-the-clock chat" },
                           { "text": "Personal programme" }, { "text": "Night readings" } ],
                "item_text_color": "#00E5FF", "item_font_size": 14,
                "title_style": { "color": "#A3A2AA", "font_size": 17 } } }
            """##
        case .box:
            lastSection = ##"""
            { "id": "endbox", "type": "header", "config": { "title": "The last body section" },
              "style": { "container": { "background": { "type": "color", "color": "#FF00FF" } } } }
            """##
        }
        let json = ##"""
        { "id": "pw_2662", "layout": { "type": "stack", "background": BACKGROUND,
            "sections": [
              { "id": "sp", "type": "spacer", "config": { "height": SPACER } },
              { "id": "hdr", "type": "header", "config": { "title": "A synthetic headline\nacross two lines",
                  "subtitle": "A synthetic subtitle sentence that is long enough to wrap onto a second line",
                  "title_style": { "font_size": 32, "font_weight": 700, "color": "#FFFFFF", "alignment": "left" },
                  "subtitle_style": { "font_size": 14, "font_weight": 600, "color": "#FFFFFF", "alignment": "left" } } },
              { "id": "pl", "type": "plans", "config": { "plan_display_style": "grouped_list", "show_radio": true,
                  "selected_bg_color": "#FF0000", "unselected_bg_color": "#FF0000",
                  "selected_border_color": "#FF0000", "unselected_border_color": "#FF0000",
                  "selected_text_color": "#FFFFFF", "card_corner_radius": 14 } },
              LAST,
              { "id": "gt", "type": "guarantee", "zone": "bottom", "config": { "text": "No commitment. Cancel any time.",
                  "icon": "shield-check", "icon_color": "#FFFF00", "text_color": "#FFFF00" } },
              { "id": "cta", "type": "cta", "zone": "bottom", "config": { "show_restore": true, "restore_text": "Restore" } }
            ] },
          "plans": [
            { "id": "w", "product_id": "app.synthetic.week", "label": "Weekly", "price_display": "$4.99",
              "period": "per week", "use_store_price": false, "sort_order": 0 },
            { "id": "y", "product_id": "app.synthetic.year", "label": "Annually", "price_display": "$28.99",
              "period": "per year", "badge": "BEST", "use_store_price": false, "is_default": true, "sort_order": 1 },
            { "id": "l", "product_id": "app.synthetic.life", "label": "Lifetime", "price_display": "$59.99",
              "period": "one-time", "use_store_price": false, "sort_order": 2 } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF", "corner_radius": 30 } },
          "dismiss": { "allowed": true, "style": "text_link", "position": "top_right" } }
        """##
            .replacingOccurrences(of: "BACKGROUND", with: background)
            .replacingOccurrences(of: "LAST", with: lastSection)
            .replacingOccurrences(of: "SPACER", with: "\(spacer)")
        return try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    final class Hosted {
        let window: UIWindow
        let host: UIHostingController<AnyView>
        init(_ config: PaywallConfig) {
            let size = PaywallPinnedCtaScrollTests.size
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: CGRect(origin: .zero, size: size))
            window.frame = CGRect(origin: .zero, size: size)
            // Exactly what PaywallManager hosts for a full-screen paywall.
            let presentation = ResolvedSurfacePresentation.resolve(config.layout?.presentation, dismissible: true)
            let view = PresentedSurface(presentation: presentation, greedy: true, fill: .clear, onDismiss: {}) {
                PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            }
            let host = UIHostingController(rootView: AnyView(view.environment(\.colorScheme, .light)))
            window.rootViewController = host
            window.makeKeyAndVisible()
            let have = window.safeAreaInsets
            host.additionalSafeAreaInsets = UIEdgeInsets(top: max(0, PaywallPinnedCtaScrollTests.insets.top - have.top), left: 0,
                                                         bottom: max(0, PaywallPinnedCtaScrollTests.insets.bottom - have.bottom), right: 0)
            host.view.frame = window.bounds
            host.view.layoutIfNeeded()
            self.window = window
            self.host = host
            spin(1.2)
        }
        func spin(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
        func close() { window.isHidden = true }
        /// The body: the tallest vertical scroll view on the page.
        func body() -> UIScrollView? {
            func all(_ v: UIView) -> [UIScrollView] { ((v as? UIScrollView).map { [$0] } ?? []) + v.subviews.flatMap(all) }
            return all(host.view).filter { $0.bounds.width > 200 }.max { $0.bounds.height < $1.bounds.height }
        }
        func dump(_ v: UIView? = nil, _ depth: Int = 0) -> String {
            let v = v ?? host.view!
            let line = String(repeating: "  ", count: depth) + "\(type(of: v)) \(v.frame)"
                + ((v as? UIScrollView).map { " content=\($0.contentSize) inset=\($0.adjustedContentInset) offset=\($0.contentOffset)" } ?? "")
            return ([line] + v.subviews.prefix(12).map { dump($0, depth + 1) }).joined(separator: "\n")
        }
    }

    struct Frame: CustomStringConvertible {
        var groupTop: CGFloat?
        var bodyUnderGroup = 0
        var redAbove = 0
        var lastBottom: CGFloat?
        var lastPixels = 0
        var description: String {
            "groupTop=\(groupTop.map { "\($0)" } ?? "nil") bodyUnderGroup=\(bodyUnderGroup) redAbove=\(redAbove) "
                + "lastPixels=\(lastPixels) lastBottom=\(lastBottom.map { "\($0)" } ?? "nil")"
        }
    }

    private func read(_ h: Hosted, _ last: Last, _ name: String) -> Frame {
        let img = SettledRender.image(of: h.host.view, size: Self.size, minimum: 0.4, timeout: 6)
        if let dir = ProcessInfo.processInfo.environment["APPDNA_SNAPSHOT_DIR"], let png = img.pngData() {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? png.write(to: URL(fileURLWithPath: "\(dir)/pw2662_\(name).png"))
        }
        guard let cg = img.cgImage else { return Frame() }
        let w = cg.width, hgt = cg.height, pt = Self.size.height / CGFloat(hgt)
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return Frame() }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        func px(_ row: Int, _ col: Int) -> (Int, Int, Int) {
            let i = (row * w + col) * 4
            return (Int(buf[i]), Int(buf[i + 1]), Int(buf[i + 2]))
        }
        var groupRow = hgt
        outer: for row in 0..<hgt {
            for col in 0..<w {
                let (r, g, b) = px(row, col)
                // the guarantee row's default green shield (#22C55E), the top of the pinned group
                if abs(r - 0x22) < 20 && abs(g - 0xC5) < 20 && abs(b - 0x5E) < 20 { groupRow = row; break outer }
            }
        }
        var f = Frame()
        f.groupTop = groupRow < hgt ? CGFloat(groupRow) * pt : nil
        var lastRow = -1
        for row in 0..<hgt {
            for col in 0..<w {
                let (r, g, b) = px(row, col)
                let red = r > 230 && g < 30 && b < 30
                let green = r < 30 && g > 200 && b > 230
                let magenta = r > 230 && g < 30 && b > 230
                let isLast = last == .chips ? green : magenta
                guard red || isLast else { continue }
                if row >= groupRow { f.bodyUnderGroup += 1; continue }
                if red { f.redAbove += 1 }
                if isLast { f.lastPixels += 1; lastRow = row }
            }
        }
        f.lastBottom = lastRow >= 0 ? CGFloat(lastRow + 1) * pt : nil
        return f
    }

    /// The whole check; returns a one-line summary for the log.
    private func check(background: String, last: Last, name: String, spacer: Int = 120,
                       file: StaticString = #filePath, line: UInt = #line) throws {
        let h = Hosted(try paywall(background: background, last: last, spacer: spacer))
        defer { h.close() }
        guard let body = h.body() else {
            print("[pw2662] \(name) no scroll view; tree:\n\(h.dump())")
            return XCTFail("CONTROL: the body's scroll view is found", file: file, line: line)
        }
        let first = read(h, last, "\(name)_rest")
        let bodyFrame = body.convert(body.bounds, to: h.host.view)
        let minY = -body.adjustedContentInset.top
        let maxY = body.contentSize.height + body.adjustedContentInset.bottom - body.bounds.height
        print("[pw2662] \(name) rest: \(first) scrollFrame=\(bodyFrame) content=\(body.contentSize) inset=\(body.adjustedContentInset) "
              + "safe=\(body.safeAreaInsets) offset=\(body.contentOffset) clamp=\(minY)...\(maxY) enabled=\(body.isScrollEnabled) "
              + "pan=\(body.panGestureRecognizer.isEnabled)")
        print("[pw2662] \(name) tree:\n\(h.dump())")

        let groupTop = try XCTUnwrap(first.groupTop, "CONTROL: the pinned guarantee row is drawn: \(first)", file: file, line: line)

        // A touch in the body reaches the body's scroll view.
        for y in [bodyFrame.minY + 120, min(bodyFrame.maxY, groupTop) - 40] {
            let p = CGPoint(x: bodyFrame.midX, y: y)
            let hit = h.host.view.hitTest(p, with: nil)
            XCTAssertTrue(hit.map { $0 === body || $0.isDescendant(of: body) } ?? false,
                          "\(name): a touch at \(p) lands on the body's scroll view, not on \(String(describing: hit))", file: file, line: line)
        }

        // Walk the offset to the clamp, as a drag would, and let SwiftUI answer each step.
        if maxY > minY {
            for i in 1...12 {
                let part: CGFloat = CGFloat(i) / 12
                let y: CGFloat = minY + (maxY - minY) * part
                body.setContentOffset(CGPoint(x: 0, y: y), animated: false)
                h.spin(0.03)
            }
            h.spin(0.6)
        }
        let end = read(h, last, "\(name)_end")
        print("[pw2662] \(name) end: \(end) content=\(body.contentSize) offset=\(body.contentOffset) clamp=\(minY)...\(maxY)")

        XCTAssertGreaterThan(end.redAbove + first.redAbove, 5_000, "CONTROL: the plans are drawn above the pinned group: \(first) / \(end)", file: file, line: line)
        // CONTROL (the instrument can see the failure): the body overflows, so at rest its last section is NOT yet whole
        // above the group (clipped at the group's edge, or below it).
        XCTAssertGreaterThan(maxY - minY, 30, "CONTROL: the body overflows the room above the group (clamp \(minY)...\(maxY))", file: file, line: line)
        XCTAssertTrue(first.lastBottom == nil || first.lastBottom! > groupTop - 4 || (last == .box && first.lastPixels < 40_000),
                      "CONTROL: at rest the last section is not yet whole above the group: \(first)", file: file, line: line)
        // 🔴 The symptom: at rest, the body drawn under the pinned group.
        XCTAssertLessThan(first.bodyUnderGroup, 50, "\(name): 🔴 at rest nothing of the body is drawn under the pinned group: \(first)", file: file, line: line)
        XCTAssertLessThan(end.bodyUnderGroup, 50, "\(name): at the end nothing of the body is under the pinned group: \(end)", file: file, line: line)
        let lastBottom = try XCTUnwrap(end.lastBottom, "\(name): at the end the last body section is drawn: \(end)", file: file, line: line)
        let endGroupTop = end.groupTop ?? groupTop
        XCTAssertLessThanOrEqual(lastBottom, endGroupTop - 4,
                                 "\(name): 🔴 the last body section ends whole above the pinned group once scrolled to the end: \(end)",
                                 file: file, line: line)
        // A whole box is box-shaped: its pixel count is its full width x height. Cut at the group's edge, far fewer.
        if last == .box {
            XCTAssertGreaterThan(end.lastPixels, 40_000, "\(name): the whole last box is visible at the end: \(end)", file: file, line: line)
        }
    }

    // MARK: - image page

    func testImagePageChipsLast() throws {
        try check(background: #"{ "type": "image", "value": "\#(try Self.imageURL().absoluteString)" }"#, last: .chips, name: "image_chips")
    }
    func testImagePageBoxLast() throws {
        try check(background: #"{ "type": "image", "value": "\#(try Self.imageURL().absoluteString)" }"#, last: .box, name: "image_box", spacer: 320)
    }
    func testImagePageBoxLastTall() throws {
        try check(background: #"{ "type": "image", "value": "\#(try Self.imageURL().absoluteString)" }"#, last: .box, name: "image_box_tall", spacer: 500)
    }

    // MARK: - video page

    func testVideoPageChipsLast() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("paywall-2662-bg.mp4").absoluteString
        try check(background: #"{ "type": "video", "video_url": "\#(url)" }"#, last: .chips, name: "video_chips")
    }
    func testVideoPageBoxLast() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("paywall-2662-bg.mp4").absoluteString
        try check(background: #"{ "type": "video", "video_url": "\#(url)" }"#, last: .box, name: "video_box", spacer: 320)
    }

    // MARK: - control: a colour page

    func testControlColourPageChipsLast() throws {
        try check(background: ##"{ "type": "color", "value": "#2040A0" }"##, last: .chips, name: "colour_chips")
    }
    func testControlColourPageBoxLast() throws {
        try check(background: ##"{ "type": "color", "value": "#2040A0" }"##, last: .box, name: "colour_box", spacer: 320)
    }
}
