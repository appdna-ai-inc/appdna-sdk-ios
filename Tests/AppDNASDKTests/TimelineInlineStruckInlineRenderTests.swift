import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 two paywall keys, RENDERED through the real `PaywallRenderer` in a key window and read back:
  - `title_inline: true` on an icon-disc timeline draws each item's title and subtitle as ONE text (the accessibility
    label reads "Today: Everything opens."); CONTROL: unset reads them as two labels;
  - `strikethrough_position: before_subtitle` on a stacked plans section moves the struck price (a magenta nothing else
    on the page uses) from beside the price down onto the subtitle line, so its first row is lower; CONTROL: unset.
 Android `TimelineInlineStruckInlineRenderTest` is the same; the rules are pinned by `paywall_purchase_elements`
 (`timeline_inline`, `strike_position`). Synthetic content only.
*/
@MainActor
final class TimelineInlineStruckInlineRenderTests: XCTestCase {

    private func host(_ sections: String) throws -> HostedStep {
        let json = """
        { "id": "pw_2823", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [ \(sections),
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        return h
    }

    private func timeline(_ extra: String) -> String {
        ##"{ "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "## + extra + ##" "items": [ { "title": "Today:", "subtitle": "Everything opens.", "icon": "lock" } ] } }"##
    }

    /// The rows the title's red ink and the subtitle's blue ink start and end on. Read as PIXELS: in the package test host
    /// a paywall's scrolling body is not published to the accessibility tree (it is in an app: the hosted
    /// `PaywallBodyAccessibilityTestsHosted` reads it), so the label read this test used to make saw only the CTA.
    private func titleAndSubtitleRows(_ extra: String) throws -> (red: ClosedRange<CGFloat>, blue: ClosedRange<CGFloat>)? {
        let h = try host(timeline(##""title_text_color": "#FF0000", "subtitle_text_color": "#0000FF", "## + extra))
        defer { h.close() }
        let size = CGSize(width: 393, height: 852)
        let img = SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return nil }
        let w = cg.width, hgt = cg.height, k = CGFloat(hgt) / size.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var red: [Int] = [], blue: [Int] = []
        for y in 0..<hgt {
            var r = false, bl = false
            for x in 0..<w {
                let i = (y * w + x) * 4
                if buf[i] > 200 && buf[i + 1] < 80 && buf[i + 2] < 80 { r = true }
                if buf[i + 2] > 200 && buf[i] < 80 && buf[i + 1] < 80 { bl = true }
            }
            if r { red.append(y) }
            if bl { blue.append(y) }
        }
        guard let r0 = red.first, let r1 = red.last, let b0 = blue.first, let b1 = blue.last else { return nil }
        return (CGFloat(r0) / k...CGFloat(r1) / k, CGFloat(b0) / k...CGFloat(b1) / k)
    }

    func testTitleInlineReadsAsOneParagraph() throws {
        let control = try XCTUnwrap(try titleAndSubtitleRows(""), "harness: the title and subtitle are drawn")
        XCTAssertGreaterThan(control.blue.lowerBound, control.red.upperBound, "CONTROL: unset, the subtitle is its own line below the title")
        let inline = try XCTUnwrap(try titleAndSubtitleRows(##""title_inline": true,"##), "harness: the title and subtitle are drawn")
        NSLog("[tl-inline] control red \(control.red) blue \(control.blue); inline red \(inline.red) blue \(inline.blue)")
        XCTAssertLessThan(inline.blue.lowerBound, inline.red.upperBound, "inline: the subtitle starts on the title's line, one paragraph")
    }

    private func struckTop(_ extra: String) throws -> CGFloat {
        let plans = ##"{ "id": "p", "type": "plans", "config": { "plan_display_style": "vertical_stack", "show_plan_subtitles": true, "strikethrough_color": "#FF00FF", "## + extra + ##" "plans": [ { "id": "y", "product_id": "app.yearly", "label": "Yearly", "price_display": "$6.66/mo", "original_price_display": "$99.99", "description": "$79.99 billed yearly", "is_default": true, "sort_order": 0 } ] } }"##
        let h = try host(plans)
        defer { h.close() }
        let size = CGSize(width: 393, height: 852)
        let img = SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return -1 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return -1 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        for y in 0..<hgt { for x in 0..<w {
            let i = (y * w + x) * 4
            if buf[i] > 200 && buf[i + 1] < 90 && buf[i + 2] > 200 { return CGFloat(y) / (CGFloat(hgt) / size.height) }
        } }
        return -1
    }

    func testTheStruckPriceMovesOntoTheSubtitleLine() throws {
        let control = try struckTop("")
        XCTAssertGreaterThan(control, 0, "CONTROL: the struck price is drawn beside the price")
        let inline = try struckTop(##""strikethrough_position": "before_subtitle","##)
        XCTAssertGreaterThan(inline, control + 8, "the struck price now leads the subtitle line, under the price: \(inline) vs \(control)")
    }

    func testResolvers() throws {
        let d = try JSONDecoder().decode(PaywallSectionData.self, from: Data(##"{"title_inline":true,"strikethrough_position":" Before-Subtitle ","plan_display_style":"stack"}"##.utf8))
        XCTAssertTrue(PaywallPurchaseElements.timelineTitleInline(d))
        XCTAssertEqual(PaywallPurchaseElements.strikethroughPosition(d), "before_subtitle")
        let grid = try JSONDecoder().decode(PaywallSectionData.self, from: Data(##"{"strikethrough_position":"before_subtitle","plan_display_style":"grid"}"##.utf8))
        XCTAssertEqual(PaywallPurchaseElements.strikethroughPosition(grid), "with_price")
    }
}
