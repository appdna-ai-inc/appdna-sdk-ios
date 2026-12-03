import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2833 — three paywall looks, RENDERED through the real views (`paywallDismissBacking`, `CTAButton`, `HeaderSection`) in a
 key window and read back as PIXELS. Android has the same checks (`CloseSquareCtaGlowRenderTest`); the decodes are pinned
 by the shared fixture `paywall_purchase_elements` (`dismiss_look`, `dismiss_square`, `cta_shadow`, `header_top`).

   - `dismiss.glyph_background: rounded_square` (+ `glyph_corner_radius`, `glyph_bg_color`): the close on a rounded square.
   - `cta` section `button_shadow_*` (the onboarding button's keys): a shadow / glow under the button.
   - header `top_inset`: the space above the title, so a nav title can sit on the close control's row.

 Every check carries its control, rendered by the same harness. Synthetic content only.
*/
@MainActor
final class CloseSquareCtaGlowRenderTests: XCTestCase {

    struct Pixels {
        let w: Int, h: Int, buf: [UInt8]
        func matches(_ x: Int, _ y: Int, _ rgb: (Int, Int, Int), tol: Int = 14) -> Bool {
            let i = (y * w + x) * 4
            return abs(Int(buf[i]) - rgb.0) < tol && abs(Int(buf[i + 1]) - rgb.1) < tol && abs(Int(buf[i + 2]) - rgb.2) < tol
        }
        func rows(_ rgb: (Int, Int, Int), minRun: Int = 4) -> (Int, Int)? {
            var first: Int?, last: Int?
            for y in 0..<h {
                var n = 0
                for x in 0..<w where matches(x, y, rgb) { n += 1 }
                if n >= minRun { if first == nil { first = y }; last = y }
            }
            guard let f = first, let l = last else { return nil }
            return (f, l)
        }
        func count(_ rgb: (Int, Int, Int)) -> Int {
            var n = 0
            for y in 0..<h { for x in 0..<w where matches(x, y, rgb) { n += 1 } }
            return n
        }
    }

    /// `topAligned` pins the view to the top of the page, so a change in its top padding moves its content by that much.
    func pixels(_ view: some View, topAligned: Bool = false) -> Pixels {
        let page = Group {
            if topAligned { VStack(spacing: 0) { view; Spacer() } } else { VStack { Spacer(); view; Spacer() } }
        }
        let h = HostedStep(page.environment(\.colorScheme, .light).background(Color.white))
        defer { h.close() }
        h.spin(0.6)
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return Pixels(w: 0, h: 0, buf: []) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        if let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        }
        return Pixels(w: w, h: hgt, buf: buf)
    }

    let green = (0x00, 0xC0, 0x00)
    let red = (0xFF, 0x00, 0x00)
    let black = (0, 0, 0)

    // MARK: - the close control's rounded square

    private func dismiss(_ json: String) throws -> PaywallDismiss {
        try JSONDecoder().decode(PaywallDismiss.self, from: Data(json.utf8))
    }
    /// The X as `dismissGlyph` draws it (a 16pt glyph in a 32pt box) on the decoded backing, scaled up 4x.
    private func closeGlyph(_ d: PaywallDismiss) -> some View {
        Image(systemName: "xmark")
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(Color(hex: "#FF00FF"))
            .frame(width: 32, height: 32)
            .paywallDismissBacking(PaywallPurchaseElements.dismissGlyphBackground(d.glyphBackground), ink: Color(hex: "#FF00FF"),
                                   cornerRadius: PaywallPurchaseElements.dismissCornerRadius(d.glyphCornerRadius),
                                   fill: PaywallPurchaseElements.dismissFill(d.glyphBgColor))
            .scaleEffect(4)
    }

    func testRoundedSquareCoversMoreThanTheDiscInTheAuthoredFill() throws {
        let disc = pixels(closeGlyph(try dismiss(##"{ "glyph_bg_color": "#00C000" }"##))).count(green)
        let square = pixels(closeGlyph(try dismiss(##"{ "glyph_background": "rounded_square", "glyph_corner_radius": 2, "glyph_bg_color": "#00C000" }"##))).count(green)
        // CONTROL: the harness sees the authored fill on the default disc.
        XCTAssertGreaterThan(disc, 2_000, "the green disc is drawn")
        // A 32pt square has 4/pi the area of its circle (~1.27x); its corners are filled.
        XCTAssertGreaterThan(Double(square), Double(disc) * 1.18, "the square fills its corners: \(square) vs \(disc)")
    }

    func testControlUnsetFillKeepsTheTranslucentBlack() throws {
        let px = pixels(closeGlyph(try dismiss(#"{ "glyph_background": "rounded_square" }"#)))
        XCTAssertEqual(px.count(green), 0)
        XCTAssertGreaterThan(px.count((179, 179, 179)), 2_000, "black at 0.3 over white, on the square")
    }

    // MARK: - the CTA's shadow / glow

    private func button(_ shadow: ButtonShadowLook?) throws -> some View {
        CTAButton(cta: try JSONDecoder().decode(PaywallCTA.self, from: Data(##"{ "text": "Continue", "style": { "bg_color": "#000000", "text_color": "#FFFFFF", "corner_radius": 28 } }"##.utf8)),
                  isPurchasing: false, onTap: {}, shadow: shadow)
    }

    func testAShadowDrawsBelowTheFaceInItsColour() throws {
        let d = try XCTUnwrap(PaywallSectionData.decodeForTest(##"{ "button_shadow_color": "#FF0000", "button_shadow_blur": 0, "button_shadow_y": 8 }"##))
        let look = try XCTUnwrap(PaywallPurchaseElements.ctaShadow(d))
        let px = pixels(try button(look))
        let face = try XCTUnwrap(px.rows(black, minRun: 40))
        let shadow = try XCTUnwrap(px.rows(red, minRun: 40), "the red shadow is drawn")
        XCTAssertGreaterThan(shadow.1, face.1, "it shows below the face")
    }

    func testControlNoColourDrawsNoShadow() throws {
        let d = try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "button_shadow_blur": 10 }"#))
        XCTAssertNil(PaywallPurchaseElements.ctaShadow(d))
        let px = pixels(try button(nil))
        XCTAssertNotNil(px.rows(black, minRun: 40), "the face is drawn")
        XCTAssertNil(px.rows(red, minRun: 4), "no shadow")
    }

    // MARK: - the header's top inset

    private func header(_ topInset: CGFloat) throws -> some View {
        HeaderSection(data: try XCTUnwrap(PaywallSectionData.decodeForTest(##"{ "title": "TITLE", "title_text_color": "#000000", "title_font_size": 28 }"##)),
                      topInset: topInset)
    }

    func testTopInsetMovesTheTitleUp() throws {
        let section = try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "top_inset": 4 }"#))
        let inset = PaywallHeaderInset.topInset(isFirstSection: true, authored: section.topInset)
        XCTAssertEqual(inset, 4)
        let control = try XCTUnwrap(pixels(try header(PaywallHeaderInset.topInset(isFirstSection: true)), topAligned: true).rows(black, minRun: 2))
        let moved = try XCTUnwrap(pixels(try header(inset), topAligned: true).rows(black, minRun: 2))
        let px = pixels(try header(inset), topAligned: true)
        let scale = Double(px.w) / 393
        XCTAssertEqual(Double(control.0 - moved.0) / scale, 36, accuracy: 2, "40 -> 4 lifts the title 36pt")
    }

    func testTheResolverClampsAndDefaults() {
        XCTAssertEqual(PaywallHeaderInset.topInset(isFirstSection: true), 40)
        XCTAssertEqual(PaywallHeaderInset.topInset(isFirstSection: false), 0)
        XCTAssertEqual(PaywallHeaderInset.topInset(isFirstSection: false, authored: 300), 120)
        XCTAssertEqual(PaywallPurchaseElements.dismissCornerRadius(nil), 10)
        XCTAssertEqual(PaywallPurchaseElements.dismissGlyphBackground(" Rounded-Square "), "rounded_square")
    }
}
