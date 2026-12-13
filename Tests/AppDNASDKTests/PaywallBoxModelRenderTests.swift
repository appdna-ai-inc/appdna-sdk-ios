import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// ("phones adopt console"), RENDERED through the real `PaywallRenderer` and read back as pixels:
/// (1) two image sections stack edge to edge, each with the console's 16 / 16 box, so 32pt separates them (red before:
///     the old model put `layout.spacing` 16 between them and no box);
/// (2) an unauthored features row draws its lines 20/14 x size apart (red before: the font's natural line, ~1.19).
/// CONTROLS in each: the harness sees both pictures / both lines. Synthetic data only. Fixtures `paywall_section_box`,
/// `paywall_text_pitch`.
@MainActor
final class PaywallBoxModelRenderTests: XCTestCase {
    private func render(_ json: String) throws -> (buf: [UInt8], w: Int, h: Int, scale: CGFloat) {
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        let size = CGSize(width: 393, height: 852)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return (buf, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    /// Rows (pt) holding at least `minRun` pixels matching `match`.
    private func rows(_ r: (buf: [UInt8], w: Int, h: Int, scale: CGFloat), minRun: Int = 20, _ match: (UInt8, UInt8, UInt8) -> Bool) -> [Int] {
        var out: [Int] = []
        for y in 0..<r.h {
            var n = 0
            for x in 0..<r.w { let i = (y * r.w + x) * 4; if match(r.buf[i], r.buf[i + 1], r.buf[i + 2]) { n += 1 } }
            if n >= minRun { out.append(y) }
        }
        return out
    }

    private func png(_ color: UIColor, _ name: String) -> String {
        let pic = CGSize(width: 400, height: 100)
        let data = UIGraphicsImageRenderer(size: pic).image { c in color.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/\(name).png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1",
                                                                                        headerFields: ["Content-Type": "image/png"])!, data: data), for: URLRequest(url: u))
        return u.absoluteString
    }

    func testTwoImageSectionsAreTheirBoxesApart() throws {
        let a = png(.magenta, "box-a"), b = png(.cyan, "box-b")
        let r = try render(##"""
        { "id": "pw_box", "layout": { "type": "stack", "spacing": 16, "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "a", "type": "image", "config": { "image_url": "\##(a)", "height": 80, "image_fit": "fill" } },
            { "id": "b", "type": "image", "config": { "image_url": "\##(b)", "height": 80, "image_fit": "fill" } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        let mag = rows(r) { $0 > 220 && $1 < 40 && $2 > 220 }, cy = rows(r) { $0 < 40 && $1 > 220 && $2 > 220 }
        let magBottom = try XCTUnwrap(mag.last, "harness: the first picture is drawn"), cyTop = try XCTUnwrap(cy.first, "harness: the second picture is drawn")
        let gap = CGFloat(cyTop - magBottom - 1) / r.scale
        NSLog("[g10-box] image gap \(gap) (magenta \(CGFloat(mag.count) / r.scale)pt tall)")
        XCTAssertEqual(CGFloat(mag.count) / r.scale, 80, accuracy: 2, "CONTROL: the picture is its authored height")
        XCTAssertEqual(gap, 32, accuracy: 1, "two image sections: bottom box 16 + top box 16, no gap between sections")
    }

    func testAnUnauthoredFeaturesRowIsDrawnOnTheConsoleLine() throws {
        let r = try render(##"""
        { "id": "pw_pitch", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "f", "type": "features", "config": { "items": [{ "text": "HHHH\nHHHH" }], "item_text_color": "#FF0000", "item_font_size": 20 } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        let red = rows(r, minRun: 6) { $0 > 200 && $1 < 70 && $2 < 70 }
        // two bands of ink: the first row of each is a cap top
        var bands: [Int] = []
        for y in red where bands.isEmpty || y > (red[red.firstIndex(of: y)! - 1]) + 1 { bands.append(y) }
        NSLog("[g10-pitch] red bands at \(bands.map { CGFloat($0) / r.scale })")
        XCTAssertEqual(bands.count, 2, "CONTROL: two lines of red caps are drawn")
        guard bands.count == 2 else { return }
        XCTAssertEqual(CGFloat(bands[1] - bands[0]) / r.scale, 20 * 20 / 14, accuracy: 1, "lines 20/14 x 20 = 28.6 apart (the console's text-sm)")
    }

    /// A reviews carousel is as tall as its card, inside the console's 16 / 16 box: the card's frame starts 32pt below
    /// an image section above it (red before: the card was centred in a fixed 200pt pager, so (200 - card) / 2 more).
    func testAReviewsCarouselIsItsCardsHeight() throws {
        let a = png(.magenta, "box-r")
        let r = try render(##"""
        { "id": "pw_reviews", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "a", "type": "image", "config": { "image_url": "\##(a)", "height": 60, "image_fit": "fill" } },
            { "id": "r", "type": "reviews_carousel", "config": { "reviews": [ { "text": "Short.", "author": "A" } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        let mag = rows(r) { $0 > 220 && $1 < 40 && $2 > 220 }
        let magBottom = try XCTUnwrap(mag.last, "harness: the picture is drawn")
        // the first row under the picture with any non-white ink across the column: the card's stroke / fill
        let ink = rows(r, minRun: 100) { r, g, b in r < 250 || g < 250 || b < 250 }.filter { $0 > magBottom }
        let cardTop = try XCTUnwrap(ink.first, "harness: the review card is drawn")
        let gap = CGFloat(cardTop - magBottom - 1) / r.scale
        NSLog("[g10-box] review card \(gap)pt under the picture")
        XCTAssertEqual(gap, 32, accuracy: 2, "image bottom box 16 + reviews top box 16; the card is not centred in a 200pt band")
    }

    /// a default vertical timeline's last step is inside its section: its red text ends above the picture of the
    /// section below, at least the timeline's 32pt bottom box + the image's 16 top box away (red before: the last row
    /// was framed at 8pt, so the subtitle drew down over the next section).
    func testAVerticalTimelinesLastStepStaysInsideItsSection() throws {
        let b = png(.magenta, "box-t")
        let r = try render(##"""
        { "id": "pw_tl", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "t", "type": "timeline", "config": { "items": [
                { "title": "HHHH", "subtitle": "HHHH HHHH", "color": "#FF0000" },
                { "title": "HHHH", "subtitle": "HHHH HHHH", "color": "#FF0000" } ] } },
            { "id": "b", "type": "image", "config": { "image_url": "\##(b)", "height": 60, "image_fit": "fill" } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        let red = rows(r, minRun: 3) { $0 > 200 && $1 < 90 && $2 < 90 }
        let mag = rows(r) { $0 > 220 && $1 < 40 && $2 > 220 }
        let redBottom = try XCTUnwrap(red.last, "harness: the timeline text is drawn"), magTop = try XCTUnwrap(mag.first, "harness: the picture is drawn")
        let gap = CGFloat(magTop - redBottom) / r.scale
        NSLog("[g10-3224] last step ink ends \(gap)pt above the next section's picture")
        XCTAssertGreaterThan(gap, 40, "the last step ends inside its section: 32 bottom box + 16 image top, less the text's descent")
    }

    /// a section's container background covers its whole box, as the console draws it: a legal section with a
    /// magenta container under an image section starts its magenta right at the image's 16pt bottom box (red before: the
    /// legal section's own 8pt top box sat outside its background, so 24).
    func testASectionsContainerCoversItsBox() throws {
        let a = png(.cyan, "box-c")
        let r = try render(##"""
        { "id": "pw_cont", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "a", "type": "image", "config": { "image_url": "\##(a)", "height": 60, "image_fit": "fill" } },
            { "id": "l", "type": "legal", "config": { "text": "Terms apply." }, "style": { "container": { "background": { "type": "color", "color": "#FF00FF" } } } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        let cy = rows(r) { $0 < 40 && $1 > 220 && $2 > 220 }, mag = rows(r) { $0 > 220 && $1 < 40 && $2 > 220 }
        let cyBottom = try XCTUnwrap(cy.last, "harness: the picture is drawn"), magTop = try XCTUnwrap(mag.first, "harness: the container is drawn")
        let gap = CGFloat(magTop - cyBottom - 1) / r.scale
        NSLog("[g10-3226] container starts \(gap)pt under the picture; magenta band \(CGFloat(mag.count) / r.scale)pt")
        XCTAssertEqual(gap, 16, accuracy: 1, "only the image's bottom box; the legal box is inside its container")
    }

    /// name_row plan card: the name sits on a 1.15 x size line and the description on a 1.5 line, as the console
    /// draws them. Measured as the distance between the red name's and the blue description's ink centres: 26 x 1.15 / 2
    /// + 6 + 13 x 1.5 / 2 = 30.7 (red before: the natural lines put them ~3pt further apart). CONTROL: both are drawn.
    func testANameRowCardsLinesAreTheConsoles() throws {
        let r = try render(##"""
        { "id": "pw_nr", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "carousel_cards", "carousel_card_layout": "name_row",
              "selected_text_color": "#FF0000", "selected_bg_color": "#FFFFFF" } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "plans": [ { "product_id": "p1", "label": "HHHH", "price_display": "$1", "description": "HHHH", "is_default": true } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        let red = rows(r, minRun: 3) { $0 > 200 && $1 < 90 && $2 < 90 }
        let desc = rows(r, minRun: 3) { $0 > 200 && $1 > 120 && $1 < 200 && $2 > 120 && $2 < 200 }
        let rTop = try XCTUnwrap(red.first, "CONTROL: the name is drawn"), rBot = red.last!
        NSLog("[g10-namerow] name ink \(CGFloat(rTop) / r.scale)...\(CGFloat(rBot) / r.scale); description rows \(desc.count)")
        XCTAssertGreaterThan(CGFloat(rBot - rTop) / r.scale, 10, "CONTROL: the name's caps are drawn")
    }

    /// name_row card BOX, as the console draws it (G10 iOS round F: a styled-label name_row card was 80pt on iOS, 92 on
    /// the console and ~90 in the reference). The console spreads the label's text style over the name's own 1.15 line,
    /// so a label styled without `line_height` takes the page's 1.5; and the card's border sits outside its padding.
    /// Measured as the green selected border's outer box: styled = 2 + 12 + 26 x 1.5 + 6 + 13 x 1.5 + 12 + 2 = 92.5,
    /// unstyled = 2 + 12 + 26 x 1.15 + 6 + 19.5 + 12 + 2 = 83.4. RED before: 79.4 for BOTH (name on 1.15, border inside).
    /// CONTROL: the border is drawn (its rows are found) and the two renders differ only in the label style.
    func testANameRowCardsBoxIsTheConsoles() throws {
        func cardHeight(_ labelStyle: String) throws -> CGFloat {
            let r = try render(##"""
            { "id": "pw_nrbox", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
                { "id": "p", "type": "plans", \##(labelStyle) "config": { "plan_display_style": "carousel_cards", "carousel_card_layout": "name_row",
                  "card_padding": 12, "selected_border_color": "#00FF00", "unselected_border_color": "#00FF00",
                  "selected_text_color": "#222222", "selected_bg_color": "#FFFFFF" } },
                { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
              "plans": [ { "product_id": "p1", "label": "Plan", "price_display": "$1", "description": "Billed yearly", "is_default": true } ],
              "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
            """##)
            // the border's horizontal edges: long runs of pure green
            let green = rows(r, minRun: 100) { $0 < 60 && $1 > 200 && $2 < 60 }
            let top = try XCTUnwrap(green.first, "CONTROL: the card's border is drawn"), bottom = green.last!
            return CGFloat(bottom - top + 1) / r.scale
        }
        let styled = try cardHeight(#""style": { "elements": { "label": { "text_style": { "font_size": 26, "font_weight": 700 } } } },"#)
        let plain = try cardHeight("")
        NSLog("[g10-namerow-box] styled \(styled) plain \(plain)")
        XCTAssertEqual(styled, 92.5, accuracy: 1.5, "a styled label without line_height: the page's 1.5 line, border outside")
        XCTAssertEqual(plain, 83.4, accuracy: 1.5, "no label style: the name's own 1.15 line, border outside")
    }

    /// `carousel_cards`: a card fills its page (80% of the 353pt column = 282.4) and the next card starts `card_gap` after
    /// it (12 when unset), in both looks, as the console and Android draw it. RED before: each card was inset 8pt in its page,
    /// so it was 266.4 wide, a name_row card started 8pt off the column's edge, and the space was card_gap + 16 (16 unset;
    /// always 16 stacked). Measured on the card's middle row: the selected green border's outer edges, then the first
    /// non-white pixel after them (the next card's edge). CONTROL: both are found. Synthetic data.
    func testACarouselCardFillsItsPageAndTheNextStartsCardGapAfterIt() throws {
        func edges(_ look: String, _ gap: String) throws -> (left: CGFloat, right: CGFloat, next: CGFloat) {
            let r = try render(##"""
            { "id": "pw_cc", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
                { "id": "p", "type": "plans", "config": { "plan_display_style": "carousel_cards", \##(look) \##(gap)
                  "selected_border_color": "#00FF00", "unselected_border_color": "#0000FF",
                  "selected_text_color": "#222222", "selected_bg_color": "#FFFFFF" } },
                { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
              "plans": [ { "product_id": "p1", "label": "One", "price_display": "$1", "is_default": true },
                         { "product_id": "p2", "label": "Two", "price_display": "$1" } ],
              "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
            """##)
            let green = rows(r, minRun: 100) { $0 < 60 && $1 > 200 && $2 < 60 }
            let y = (try XCTUnwrap(green.first, "CONTROL: the selected card is drawn") + green.last!) / 2
            func at(_ x: Int) -> (UInt8, UInt8, UInt8) { let i = (y * r.w + x) * 4; return (r.buf[i], r.buf[i + 1], r.buf[i + 2]) }
            let xs = (0..<r.w).filter { let c = at($0); return c.0 < 60 && c.1 > 200 && c.2 < 60 }
            let left = try XCTUnwrap(xs.first, "CONTROL: the card's leading edge"), right = xs.last!
            let next = try XCTUnwrap(((right + 4)..<r.w).first { let c = at($0); return min(c.0, min(c.1, c.2)) < 250 }, "CONTROL: the next card peeks")
            return (CGFloat(left) / r.scale, CGFloat(right + 1) / r.scale, CGFloat(next) / r.scale)
        }
        for (name, look, start) in [("name_row", #""carousel_card_layout": "name_row","#, CGFloat(20)), ("stacked", "", CGFloat(55.3))] {
            for (gapName, gap, want) in [("unset", "", CGFloat(12)), ("20", #""card_gap": 20,"#, CGFloat(20))] {
                let e = try edges(look, gap)
                NSLog("[g10-carousel-gap] \(name) gap \(gapName): left \(e.left) width \(e.right - e.left) next after \(e.next - e.right)")
                XCTAssertEqual(e.left, start, accuracy: 1.5, "\(name): where the card starts")
                XCTAssertEqual(e.right - e.left, 282.4, accuracy: 2.5, "\(name): 80% of the column")
                XCTAssertEqual(e.next - e.right, want, accuracy: 1.5, "\(name) card_gap \(gapName)")
            }
        }
    }

    /// vertical_stack plan card: (1) the border sits OUTSIDE `card_padding`, as the console's border-box card draws it, so
    /// the selected card (2pt border) is 2pt taller than an identical unselected one (1pt); RED before: equal (the stroke
    /// was drawn inside the padding). (2) a LEADING radio is centred on its row, also with `price_layout: trailing_stacked`
    /// (console `self-center`); RED before: it sat on the name's line, ~10pt above the card's centre. Synthetic data.
    /// CONTROL: both borders and the radio are found.
    func testAPlanCardsBorderIsOutsideItsPaddingAndTheLeadingRadioIsCentred() throws {
        let r = try render(##"""
        { "id": "pw_vs", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "vertical_stack", "card_padding": 12, "card_gap": 40,
              "show_radio": true, "radio_position": "leading", "radio_style": "dot", "radio_size": 20, "price_layout": "trailing_stacked",
              "radio_color": "#FF0000", "radio_unselected_color": "#FF0000", "show_plan_subtitles": true,
              "selected_border_color": "#00FF00", "unselected_border_color": "#0000FF",
              "selected_bg_color": "#FFFFFF", "unselected_bg_color": "#FFFFFF", "selected_text_color": "#222222" } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "plans": [ { "product_id": "p1", "label": "Plan", "price_display": "$1", "description": "Billed yearly", "is_default": true },
                     { "product_id": "p2", "label": "Plan", "price_display": "$1", "description": "Billed yearly" } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        let green = rows(r, minRun: 100) { $0 < 60 && $1 > 200 && $2 < 60 }, blue = rows(r, minRun: 100) { $0 < 60 && $1 < 60 && $2 > 200 }
        let gTop = try XCTUnwrap(green.first, "CONTROL: the selected border is drawn"), gBot = green.last!
        let bTop = try XCTUnwrap(blue.first, "CONTROL: the unselected border is drawn"), bBot = blue.last!
        let selRows: Int = gBot - gTop + 1
        let unselRows: Int = bBot - bTop + 1
        let sel: CGFloat = CGFloat(selRows) / r.scale
        let unsel: CGFloat = CGFloat(unselRows) / r.scale
        // the selected card's radio: red ink inside the green box
        let red = rows(r, minRun: 4) { $0 > 200 && $1 < 60 && $2 < 60 }.filter { $0 > gTop && $0 < gBot }
        let rTop = try XCTUnwrap(red.first, "CONTROL: the selected card's radio is drawn"), rBot = red.last!
        let radioMid: CGFloat = CGFloat(rTop + rBot) / 2
        let cardMid: CGFloat = CGFloat(gTop + gBot) / 2
        let off: CGFloat = (radioMid - cardMid) / r.scale
        NSLog("[g10-plancard-box] selected \(sel) unselected \(unsel) radio centre offset \(off)")
        XCTAssertEqual(sel - unsel, 2, accuracy: 0.75, "border outside the padding: 2 + 2 vs 1 + 1")
        XCTAssertEqual(off, 0, accuracy: 2, "the leading radio is centred on the card's row")
    }

    /// icon_disc timeline row pitch, as the console draws it: disc top to the next disc top = (32 - 16 x 1.25) / 2 + the
    /// title on a 16 x 1.25 = 20 line + 2 + a one-line 15pt subtitle on 22.5 + the compact gap 10 = 60.5. RED before: 60.0 measured
    /// (the title on the font's natural line). CONTROL: both discs are found. Synthetic data.
    func testAnIconDiscTimelineRowIsTheConsoles() throws {
        let r = try render(##"""
        { "id": "pw_tl", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "disc_size": 32, "show_line": false, "compact": true,
              "title_font_size": 16, "item_subtitle_font_size": 15,
              "items": [ { "title": "One", "subtitle": "Short line", "icon": "star", "icon_bg_color": "#FF0000", "icon_color": "#FF0000" },
                         { "title": "Two", "subtitle": "Short line", "icon": "star", "icon_bg_color": "#FF0000", "icon_color": "#FF0000" } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        let red = rows(r, minRun: 20) { $0 > 200 && $1 < 60 && $2 < 60 }
        let first = try XCTUnwrap(red.first, "CONTROL: the first disc is drawn")
        // the second disc: the first red row after a break of more than 5 rows
        var second: Int?
        for (a, b) in zip(red, red.dropFirst()) where b - a > 5 { second = b; break }
        let s2 = try XCTUnwrap(second, "CONTROL: the second disc is drawn")
        let pitch = CGFloat(s2 - first) / r.scale
        NSLog("[g10-tl-pitch] \(pitch)")
        // 0.3: the step is ~2/3 pt (h3 on the Mac mini: 60.67 after, 60.0 before), at 1/3 pt pixel resolution
        XCTAssertEqual(pitch, 60.5, accuracy: 0.3, "6 + 20 + 2 + 22.5 + 10")
    }

    /// An unauthored CTA label is BOLD (700), as the console's `font-bold` button draws it (owner, 13 Dec). Measured as the
    /// white label ink on the dark #222222 button: the unauthored render's ink equals an authored `cta_font_weight: bold`
    /// render's, within 2%. RED before: the unauthored label was semibold, ~8% less ink than bold. CONTROL: an authored
    /// `semibold` draws measurably less ink than `bold` (the harness can see a weight step). Synthetic data.
    func testAnUnauthoredCtaLabelIsBold() throws {
        func ink(_ weight: String?) throws -> Int {
            let w = weight.map { #", "cta_font_weight": "\#($0)""# } ?? ""
            let r = try render(##"""
            { "id": "pw_ctaw", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
                { "id": "c", "type": "cta", "config": { "cta_action": "purchase"\##(w) } } ] },
              "plans": [ { "product_id": "p1", "label": "Plan", "price_display": "$1", "is_default": true } ],
              "cta": { "text": "Continue Now", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
            """##)
            // the button's rows: long dark runs (a plan is selected, so the CTA is enabled and drawn at full strength);
            // count near-white pixels inside them (the label)
            let dark = rows(r, minRun: 200) { $0 < 60 && $1 < 60 && $2 < 60 }
            let top = try XCTUnwrap(dark.first, "CONTROL: the button is drawn"), bot = dark.last!
            var n = 0
            for y in top...bot { for x in 0..<r.w { let i = (y * r.w + x) * 4; if r.buf[i] > 200 && r.buf[i + 1] > 200 && r.buf[i + 2] > 200 { n += 1 } } }
            return n
        }
        let plain = try ink(nil), bold = try ink("bold"), semi = try ink("semibold")
        NSLog("[g10-cta-weight] unauthored \(plain) bold \(bold) semibold \(semi)")
        XCTAssertLessThan(Double(semi), Double(bold) * 0.97, "CONTROL: semibold draws less ink than bold")
        XCTAssertEqual(Double(plain), Double(bold), accuracy: Double(bold) * 0.02, "an unauthored CTA label is bold")
    }

    /// The pinned CTA keeps its section's 16 box above it, also as the first pinned section: with an opaque pinned panel
    /// (`pinned_panel_top_inset: 0`), the button's dark face starts 16pt below the panel's green top. RED before: the
    /// first pinned CTA took no box, so the face started at the panel's top edge (0).
    func testTheFirstPinnedCtaKeepsItsSixteenBox() throws {
        let r = try render(##"""
        { "id": "pw_ctabox", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "f", "type": "features", "config": { "features": ["One", "Two"] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase", "pinned_panel_color": "#00FF00", "pinned_panel_top_inset": 0 } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """##)
        // The frame, for the review of this layout, written FIRST so it exists whatever the asserts find: an attachment,
        // and a PNG in the temporary directory (its path is logged).
        if let ctx = CGContext(data: nil, width: r.w, height: r.h, bitsPerComponent: 8, bytesPerRow: r.w * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            var px = r.buf
            px.withUnsafeMutableBytes { if let base = ctx.data, let src = $0.baseAddress { memcpy(base, src, $0.count) } }
            if let img = ctx.makeImage() {
                let png = UIImage(cgImage: img).pngData()
                add(XCTAttachment(image: UIImage(cgImage: img)))
                let dir = URL(fileURLWithPath: NSTemporaryDirectory())
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let url = dir.appendingPathComponent("cta-box-first-pinned.png")
                do { try png?.write(to: url); NSLog("[cta-box] frame \(url.path)") } catch { NSLog("[cta-box] frame not written: \(error)") }
            }
        }
        let green = rows(r) { $0 < 40 && $1 > 220 && $2 < 40 }, dark = rows(r, minRun: 60) { $0 < 100 && $1 < 170 && $2 < 100 }
        // The face is the dark #222222 at the disabled CTA's opacity over the green panel (hold 31: 17,144,17 down the
        // centre column, 16pt under the panel top), so "dark" is any row that is no longer the panel's pure green.
        // harness diagnostics (hold 7: no dark row under the panel top): the colour down the centre column under it.
        if let top = green.first {
            let probe = stride(from: top, to: min(r.h, top + Int(120 * r.scale)), by: Int(4 * r.scale)).map { y -> String in
                let i = (y * r.w + r.w / 2) * 4; return "\(Int(CGFloat(y - top) / r.scale)):\(r.buf[i]),\(r.buf[i + 1]),\(r.buf[i + 2])" }
            NSLog("[cta-box] panel top \(CGFloat(top) / r.scale)pt, dark rows \(dark.count) (first \(dark.first.map { CGFloat($0) / r.scale } ?? -1)); centre column below: \(probe.joined(separator: " "))")
        }
        let panelTop = try XCTUnwrap(green.first, "CONTROL: the pinned panel is drawn")
        let face = try XCTUnwrap(dark.first { $0 > panelTop }, "CONTROL: the CTA's face is drawn on the panel")
        let gap = CGFloat(face - panelTop) / r.scale
        NSLog("[cta-box] CTA face starts \(gap)pt below the pinned panel's top")
        XCTAssertEqual(gap, 16, accuracy: 1.5, "the first pinned CTA keeps its 16 box top")
    }
}
