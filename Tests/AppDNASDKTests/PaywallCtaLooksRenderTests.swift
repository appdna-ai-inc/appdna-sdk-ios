import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 flows10 v12 — the paywall CTA looks, RENDERED through the real `CTAButton` (the view both CTA-section sites of
 `PaywallRenderer` draw) in a key window, and read back as PIXELS. Android has the same checks
 (`PaywallCtaLooksRenderTest`); the decodes are pinned by the shared fixture `paywall_purchase_elements`.

   - `cta_subtitle_position: below`: the second line under the button, outside it.
   - `border_bottom_width` / `border_bottom_color`: the onboarding button's chunky bottom edge, on the CTA.
   - `dismiss.font_weight` on a `text_link`: a bold "NO THANKS" (two renders compared, one variable changed).
   - `cta_shape: pointed`: a hexagon button, its ends points 14pt deep.

 Every check carries its control, rendered by the same harness, so a harness that cannot see the colour fails the
 control instead of passing the check. Synthetic content only.
*/
@MainActor
final class PaywallCtaLooksRenderTests: XCTestCase {

    /// The rendered RGBA buffer of a view on a white page.
    struct Pixels {
        let w: Int, h: Int, buf: [UInt8]
        func matches(_ x: Int, _ y: Int, _ rgb: (Int, Int, Int), tol: Int = 14) -> Bool {
            let i = (y * w + x) * 4
            return abs(Int(buf[i]) - rgb.0) < tol && abs(Int(buf[i + 1]) - rgb.1) < tol && abs(Int(buf[i + 2]) - rgb.2) < tol
        }
        /// The rows holding at least `minRun` pixels of the colour: (first, last), or nil.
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
        /// The leftmost x of the colour on a row, or nil.
        func leftmost(_ rgb: (Int, Int, Int), row y: Int) -> Int? { (0..<w).first { matches($0, y, rgb) } }
        func count(_ rgb: (Int, Int, Int)) -> Int {
            var n = 0
            for y in 0..<h { for x in 0..<w where matches(x, y, rgb) { n += 1 } }
            return n
        }
    }

    func pixels(_ view: some View) -> Pixels {
        let h = HostedStep(VStack { Spacer(); view; Spacer() }.environment(\.colorScheme, .light).background(Color.white))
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

    func cta(_ json: String) throws -> PaywallCTA {
        try JSONDecoder().decode(PaywallCTA.self, from: Data(json.utf8))
    }
    let black = (0, 0, 0)
    let magenta = (0xFF, 0x00, 0xFF)

    // MARK: - second line below the button

    private func subtitleButton(position: String) throws -> some View {
        CTAButton(cta: try cta(##"{ "text": "Continue", "style": { "bg_color": "#000000", "text_color": "#FFFFFF", "corner_radius": 28 } }"##),
                  isPurchasing: false, onTap: {},
                  // A large magenta line so its pixels are unmistakable.
                  subtitle: "BILLED YEARLY", subtitleColor: "#FF00FF", subtitleFontSize: 24, subtitlePosition: position)
    }

    func testABelowSecondLineIsDrawnUnderTheButtonOutsideIt() throws {
        let px = pixels(try subtitleButton(position: "below"))
        guard let button = px.rows(black, minRun: 200), let line = px.rows(magenta) else {
            return XCTFail("the harness saw no button or no line")
        }
        XCTAssertGreaterThan(line.0, button.1, "the line starts below the button's last row (button \(button), line \(line))")
    }

    func testControlAnInsideSecondLineIsDrawnInTheButton() throws {
        let px = pixels(try subtitleButton(position: "inside"))
        guard let button = px.rows(black, minRun: 200), let line = px.rows(magenta) else {
            return XCTFail("the harness saw no button or no line")
        }
        XCTAssertTrue(line.0 > button.0 && line.1 < button.1, "the line sits within the button (button \(button), line \(line))")
    }

    // MARK: - chunky bottom edge

    private func edgeButton(width: Double?, canPurchase: Bool = true) throws -> some View {
        CTAButton(cta: try cta(##"{ "text": "Continue", "style": { "bg_color": "#000000", "text_color": "#FFFFFF", "corner_radius": 14 } }"##),
                  isPurchasing: false, canPurchase: canPurchase, onTap: {},
                  bottomEdgeWidth: width, bottomEdgeColor: "#FF00FF")
    }

    func testAChunkyEdgeIsDrawnUnderTheFaceItsWidthDeep() throws {
        let px = pixels(try edgeButton(width: 6))
        guard let face = px.rows(black, minRun: 200), let edge = px.rows(magenta, minRun: 200) else {
            return XCTFail("the harness saw no face or no edge")
        }
        let scale = Double(px.h) / 852
        XCTAssertGreaterThan(edge.1, face.1, "the edge reaches below the face (face \(face), edge \(edge))")
        // Only the part not under the face shows: about `width` points of rows (rounded corners add a little).
        let rows = Double(edge.1 - face.1)
        XCTAssertEqual(rows / scale, 6, accuracy: 2.5, "the edge shows ~6pt below the face (\(rows) px at \(scale)x)")
    }

    func testControlNoWidthDrawsNoEdge() throws {
        let px = pixels(try edgeButton(width: nil))
        XCTAssertNotNil(px.rows(black, minRun: 200), "the harness sees the face")
        XCTAssertLessThan(px.count(magenta), 20, "no edge without a width")
    }

    func testADisabledButtonsEdgeGoesFlatInTheFill() throws {
        // canPurchase false dims the whole button to 50%, so look for the authored edge colour at any strength: none.
        let px = pixels(try edgeButton(width: 6, canPurchase: false))
        XCTAssertLessThan(px.count((0xFF, 0x80, 0xFF)) + px.count(magenta), 20, "a disabled edge is not drawn in the edge colour")
    }

    // MARK: - text link weight

    /// The real `PaywallRenderer` with a magenta `text_link` dismiss, `weight` authored or not.
    private func paywallWithTextLink(weight: String?) throws -> some View {
        let w = weight.map { #", "font_weight": "\#($0)""# } ?? ""
        let json = """
        { "id": "pw_tl", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99", "period": "year",
                "use_store_price": false, "is_default": true } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#000000", "text_color": "#FFFFFF" } },
          "dismiss": { "allowed": true, "style": "text_link", "text": "NO THANKS", "color": "#FF00FF"\(w) } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        return PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
    }

    func testABoldTextLinkDrawsHeavierThanTheRegularOne() throws {
        let regular = pixels(try paywallWithTextLink(weight: nil)).count(magenta)
        let bold = pixels(try paywallWithTextLink(weight: "bold")).count(magenta)
        XCTAssertGreaterThan(regular, 50, "CONTROL: the harness sees the regular link's ink")
        XCTAssertGreaterThan(Double(bold), Double(regular) * 1.15, "bold ink \(bold) vs regular \(regular)")
    }

    func testControlNormalIsTheRegularLink() throws {
        let regular = pixels(try paywallWithTextLink(weight: nil)).count(magenta)
        let normal = pixels(try paywallWithTextLink(weight: "normal")).count(magenta)
        XCTAssertEqual(Double(normal), Double(regular), accuracy: Double(regular) * 0.03, "normal = unset")
    }

    // MARK: - pointed CTA

    private func shapedButton(_ shape: String, edge: Double? = nil) throws -> some View {
        CTAButton(cta: try cta(##"{ "text": "Go", "style": { "bg_color": "#000000", "text_color": "#000000", "corner_radius": 0 } }"##),
                  isPurchasing: false, onTap: {}, bottomEdgeWidth: edge, bottomEdgeColor: "#FF00FF", shape: shape)
    }

    /// (leftmost black x on the button's top row + 1, on its middle row), in pixels.
    private func ends(_ px: Pixels) -> (top: Int, mid: Int)? {
        guard let rows = px.rows(black, minRun: 200),
              let top = px.leftmost(black, row: rows.0 + 1), let mid = px.leftmost(black, row: (rows.0 + rows.1) / 2) else { return nil }
        return (top, mid)
    }

    func testAPointedButtonsEndsArePoints14ptDeep() throws {
        let px = pixels(try shapedButton("pointed"))
        guard let e = ends(px) else { return XCTFail("the harness saw no button") }
        let scale = Double(px.h) / 852
        XCTAssertEqual(Double(e.top - e.mid) / scale, 14, accuracy: 2, "the top edge starts ~14pt in from the point (top \(e.top), mid \(e.mid))")
    }

    /// `cta_point_corner_radius` starts the top edge later than a sharp point does (16 x 0.618 = 9.9 points at radius 16).
    func testAPointedButtonsCornersAreRoundedOnlyByTheirOwnRadius() throws {
        func gap(_ radius: CGFloat) throws -> Double {
            let button = CTAButton(cta: try cta(##"{ "text": " ", "style": { "bg_color": "#000000", "text_color": "#000000", "corner_radius": 12 } }"##),
                                   isPurchasing: false, onTap: {}, shape: "pointed", pointCornerRadius: radius)
            let px = pixels(button)
            let e = try XCTUnwrap(ends(px), "the harness saw no button")
            return Double(e.top - e.mid) / (Double(px.h) / 852)
        }
        let sharp = try gap(0), round = try gap(16)
        NSLog("[cta-point] sharp=\(sharp) rounded=\(round)")
        XCTAssertEqual(sharp, 14, accuracy: 2, "CONTROL: the button's own corner radius leaves the points sharp")
        XCTAssertGreaterThan(round, sharp + 3, "the corners are rounded")
    }

    func testControlARoundedSquareButtonHasStraightEnds() throws {
        let px = pixels(try shapedButton("rounded"))
        guard let e = ends(px) else { return XCTFail("the harness saw no button") }
        XCTAssertLessThanOrEqual(abs(e.top - e.mid), 1, "radius 0: the top row starts where the middle does")
    }

    func testAPointedButtonsChunkyEdgeFollowsThePoints() throws {
        let px = pixels(try shapedButton("pointed", edge: 6))
        guard let face = px.rows(black, minRun: 200), let edge = px.rows(magenta, minRun: 100) else {
            return XCTFail("the harness saw no face or no edge")
        }
        XCTAssertGreaterThan(edge.1, face.1, "the edge shows below the face")
        // The edge's lowest row is a pointed bottom too: it starts in from the side, as the face's top row does.
        guard let faceMid = px.leftmost(black, row: (face.0 + face.1) / 2), let edgeLow = px.leftmost(magenta, row: edge.1 - 1) else {
            return XCTFail("no rows to compare")
        }
        XCTAssertGreaterThan(edgeLow - faceMid, Int(8 * Double(px.h) / 852), "the edge's bottom row is inset like a point's")
    }

    // MARK: - cta_height

    private func heightButton(_ h: CGFloat?) throws -> some View {
        CTAButton(cta: try cta(##"{ "text": "Continue", "style": { "bg_color": "#000000", "text_color": "#FFFFFF", "corner_radius": 8 } }"##),
                  isPurchasing: false, onTap: {}, faceHeight: h)
    }
    /// The black face's height in points (rows of the fill, over the render's scale).
    private func faceHeight(_ px: Pixels) -> CGFloat? {
        guard let r = px.rows(black, minRun: px.w / 2) else { return nil }
        return CGFloat(r.1 - r.0 + 1) / (CGFloat(px.w) / 393)
    }

    func testCtaHeightSizesTheFace() throws {
        let d = try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "cta_height": 44 }"#))
        let h = try XCTUnwrap(PaywallPurchaseElements.ctaHeight(d))
        XCTAssertEqual(h, 44)
        let got = try XCTUnwrap(faceHeight(pixels(try heightButton(h))))
        XCTAssertEqual(got, 44, accuracy: 2, "a 44pt face")
        let tall = try XCTUnwrap(faceHeight(pixels(try heightButton(PaywallPurchaseElements.ctaHeight(
            try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "cta_height": 200 }"#)))))))
        XCTAssertEqual(tall, 80, accuracy: 2, "200 clamps to 80")
    }

    /// Unset `cta_height`: the console's button, 56 (16px padding around a 24px label line), and Android's 56dp. It was
    /// 16pt padding around the 17pt label, ~52pt (owner, 13 Dec: phones adopt the console paywall model).
    func testUnsetCtaHeightIsTheConsoles56() throws {
        XCTAssertEqual(PaywallPurchaseElements.ctaDefaultHeight, 56)
        let got = try XCTUnwrap(faceHeight(pixels(try heightButton(nil))))
        XCTAssertEqual(got, 56, accuracy: 1, "an unauthored face is the console's 56pt")
        // the paywall-level root CTA (no cta section) resolves the same default.
        XCTAssertEqual(try cta(##"{ "text": "Continue" }"##).resolvedHeight, 56)
        XCTAssertEqual(try cta(##"{ "text": "Continue", "height": 48 }"##).resolvedHeight, 48)
    }

    /// Control: 56 is a minimum for an unauthored face, not a cap: a label taller than 24pt still gets its padding.
    func testControlUnsetCtaHeightStillGrowsForATallLabel() throws {
        let big = CTAButton(cta: try cta(##"{ "text": "Continue", "font_size": 40, "style": { "bg_color": "#000000", "text_color": "#FFFFFF", "corner_radius": 8 } }"##),
                            isPurchasing: false, onTap: {}, ctaFontSize: 40)
        let got = try XCTUnwrap(faceHeight(pixels(big)))
        XCTAssertGreaterThan(got, 70, "a 40pt label + 2 x 16pt padding grows past 56")
    }

    // MARK: - the close glyph's backing

    /// The X as `dismissGlyph` draws it (a 16pt glyph in a 32pt box), on the authored backing, in magenta.
    private func closeGlyph(_ backing: String) -> some View {
        Image(systemName: "xmark")
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(Color(hex: "#FF00FF"))
            .frame(width: 32, height: 32)
            .paywallDismissBacking(PaywallPurchaseElements.dismissGlyphBackground(backing), ink: Color(hex: "#FF00FF"))
            .scaleEffect(4) // large enough that a ring's pixels are unmistakable
    }
    let discGrey = (179, 179, 179)

    func testControlTheDefaultDiscIsDrawn() {
        XCTAssertGreaterThan(pixels(closeGlyph("")).count(discGrey), 400, "the harness sees the translucent disc")
    }

    func testNoneDrawsTheBareGlyph() {
        let px = pixels(closeGlyph("none"))
        XCTAssertEqual(px.count(discGrey), 0, "no disc")
        XCTAssertGreaterThan(px.count(magenta), 50, "the X is drawn")
    }

    func testRingDrawsAnOutlineInTheGlyphColourNoFill() {
        let bare = pixels(closeGlyph("none")).count(magenta)
        let ring = pixels(closeGlyph("ring"))
        XCTAssertEqual(ring.count(discGrey), 0, "no disc")
        XCTAssertGreaterThan(ring.count(magenta), bare + 100, "the ring adds magenta around the X")
    }

    // MARK: - consent look

    private func gatedButton(dims: Bool) throws -> some View {
        CTAButton(cta: try cta(##"{ "text": "Continue", "style": { "bg_color": "#000000", "text_color": "#FFFFFF", "corner_radius": 8 } }"##),
                  isPurchasing: false, canPurchase: false, onTap: {}, dimsWhenDisabled: dims)
    }

    func testConsentDimsCtaFalseDrawsTheGatedButtonSolid() throws {
        let d = try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "consent_dims_cta": false, "consent_checkbox_shape": "circle", "consent_checkbox_size": 32 }"#))
        XCTAssertFalse(PaywallPurchaseElements.consentDimsCta(d))
        XCTAssertEqual(PaywallPurchaseElements.consentCheckboxShape(d), "circle")
        XCTAssertEqual(PaywallPurchaseElements.consentCheckboxSize(d), 32)
        XCTAssertNotNil(pixels(try gatedButton(dims: false)).rows(black, minRun: 200), "a solid black face while gated")
    }

    func testControlADisabledButtonIsFaded() throws {
        XCTAssertNil(pixels(try gatedButton(dims: true)).rows(black, minRun: 200), "no solid black face: faded to 50%")
    }

    // MARK: - consent ring

    private func consentRow(_ json: String) throws -> some View {
        PaywallConsentRow(text: "I agree", checked: .constant(false), data: try XCTUnwrap(PaywallSectionData.decodeForTest(json)),
                          accentHex: "#000000", pageBackgroundHex: "#FFFFFF")
            .frame(width: 300).padding(8).background(Color.white)
    }

    func testAnAuthoredRingDrawsTheUntickedBoxInItsColourAndWidth() throws {
        let d = try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "consent_checkbox_border_color": " #FF00FF ", "consent_checkbox_border_width": 9 }"#))
        XCTAssertEqual(PaywallPurchaseElements.consentRingColor(d), "#FF00FF")
        XCTAssertEqual(PaywallPurchaseElements.consentRingWidth(d), 4)
        let thick = pixels(try consentRow(##"{ "consent_checkbox_border_color": "#FF00FF", "consent_checkbox_border_width": 4 }"##)).count(magenta)
        let thin = pixels(try consentRow(##"{ "consent_checkbox_border_color": "#FF00FF", "consent_checkbox_border_width": 1 }"##)).count(magenta)
        XCTAssertGreaterThan(thin, 20, "a 1pt magenta ring is drawn")
        XCTAssertGreaterThan(thick, thin * 2, "a 4pt ring draws well over twice the 1pt ring's pixels")
    }

    func testControlAnUnsetRingDrawsNoMagenta() throws {
        XCTAssertEqual(pixels(try consentRow("{}")).count(magenta), 0)
        XCTAssertEqual(PaywallPurchaseElements.consentRingWidth(try XCTUnwrap(PaywallSectionData.decodeForTest("{}"))), 1.5)
        XCTAssertNil(PaywallPurchaseElements.consentRingColor(try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "consent_checkbox_border_color": "  " }"#))))
    }

    // MARK: - gated disabled colours

    private func greyGated(_ look: PaywallPurchaseElements.CtaDisabledLook?) throws -> some View {
        CTAButton(cta: try cta(##"{ "text": "Continue", "style": { "bg_color": "#000000", "text_color": "#FFFFFF", "corner_radius": 8 } }"##),
                  isPurchasing: false, canPurchase: false, onTap: {}, disabledLook: look)
    }

    func testAuthoredDisabledColoursDrawTheGatedButtonInThemUnfaded() throws {
        let d = try XCTUnwrap(PaywallSectionData.decodeForTest(##"{ "cta_disabled_bg_color": "#9E9EA0", "cta_disabled_text_color": " #FF00FF " }"##))
        let look = try XCTUnwrap(PaywallPurchaseElements.ctaDisabledLook(d))
        XCTAssertEqual(look, .init(bg: "#9E9EA0", text: "#FF00FF"))
        let px = pixels(try greyGated(look))
        XCTAssertNotNil(px.rows((0x9E, 0x9E, 0xA0), minRun: 200), "the authored grey face at full strength")
        XCTAssertNotNil(px.rows((0xFF, 0x00, 0xFF), minRun: 2), "the authored label ink")
        XCTAssertNil(PaywallPurchaseElements.ctaDisabledLook(try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "cta_disabled_bg_color": "  " }"#))))
    }

    func testControlNoDisabledColoursKeepsTheFade() throws {
        XCTAssertNil(pixels(try greyGated(nil)).rows((0x9E, 0x9E, 0xA0), minRun: 200), "no authored grey face")
    }

    // MARK: - pinned fade (resolver; the renderer draws it over the scroll body, walked on device by the lane)

    func testPinnedFadeResolvesColourAndClampedHeightAndAPanelWins() throws {
        let d = try XCTUnwrap(PaywallSectionData.decodeForTest(#"{ "pinned_fade_color": " #1E1B22 ", "pinned_fade_height": 500 }"#))
        let f = try XCTUnwrap(PaywallPurchaseElements.pinnedFade(d))
        XCTAssertEqual(f.hex, "#1E1B22")
        XCTAssertEqual(f.height, 200)
        let p = try XCTUnwrap(PaywallSectionData.decodeForTest(##"{ "pinned_fade_color": "#1E1B22", "pinned_panel_color": "#FFFFFF" }"##))
        XCTAssertNil(PaywallPurchaseElements.pinnedFade(p), "the panel wins")
    }

    func testControlUnsetHasNoFade() throws {
        XCTAssertNil(PaywallPurchaseElements.pinnedFade(try XCTUnwrap(PaywallSectionData.decodeForTest("{}"))))
    }

    // MARK: - pinned fade, RENDERED: the whole paywall through the real `PaywallRenderer`, read as pixels

    /// The fade colour is one nothing else on the page uses: pure green on a white page.
    let fadeGreen = (0, 255, 0)

    func testAPinnedFadeIsDrawnAboveTheGroupFadingIntoItsColour() throws {
        let px = try PaywallPagePixels.render(PaywallPagePixels.pinnedPaywall(
            ctaConfig: ##""pinned_fade_color": "#00FF00", "pinned_fade_height": 120"##))
        // Behind the group: the fade colour, solid, edge to edge.
        guard let solid = px.rows(fadeGreen, minRun: px.w / 2) else {
            return XCTFail("no solid fade-colour backdrop behind the pinned group: the fade was not drawn")
        }
        // Above it, over the body: rows tinted towards the fade colour (white under green at alpha a reads G - R = 255a),
        // walked up the page's left edge until the tint is gone. That run is the fade's height.
        var y = solid.0 - 1, tinted = 0
        while y >= 0 { let p = px.rgb(2, y); if p.1 - p.0 > 6 { tinted += 1; y -= 1 } else { break } }
        XCTAssertEqual(Double(tinted) / px.scale, 120, accuracy: 24,
                       "a ~120pt fade above the group's top edge (row \(solid.0)): \(tinted) tinted px at \(px.scale)x")
    }

    func testControlAnUnsetFadeDrawsNoFadeColour() throws {
        let px = try PaywallPagePixels.render(PaywallPagePixels.pinnedPaywall(ctaConfig: ""))
        XCTAssertNotNil(px.rows(black, minRun: px.w / 2), "CONTROL: the harness sees the CTA's black face")
        XCTAssertEqual(px.count { $0.1 - $0.0 > 40 && $0.1 - $0.2 > 40 }, 0, "no green anywhere without a fade")
    }
}


extension PaywallSectionData {
    /// A section config decoded the way the paywall decode does (shared by the paywall render tests in this target).
    static func decodeForTest(_ json: String) -> PaywallSectionData? {
        try? JSONDecoder().decode(PaywallSectionData.self, from: Data(json.utf8))
    }
}
