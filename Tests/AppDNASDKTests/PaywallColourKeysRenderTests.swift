import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 Colour keys of the purchase elements, read off the PIXELS of the real `PaywallRenderer` in a key window: the consent box,
 its words and its link, the button's second line and the footer note's chip. Every case has its control: the same paywall
 without the key draws none of that colour, so a key that is decoded and never drawn fails.
 Android `PaywallColourKeysRenderTest` is the same. Synthetic content only.
*/
@MainActor
final class PaywallColourKeysRenderTests: XCTestCase {

    /// `#00B050`: a green nothing else on the page draws.
    private func greenPixels(cta: String, tick: String? = nil) throws -> Int {
        let json = """
        { "id": "pw_colours", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$0.00", "use_store_price": false, "is_default": true } ] } },
            { "id": "c", "type": "cta", "config": { \(cta) } } ] },
          "cta": { "text": "Start trial", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Start trial") } }, "harness: the paywall is drawn")
        if let tick {
            let box = { h.elements().first { ($0.accessibilityLabel ?? "") == tick && $0.accessibilityTraits.contains(.button) } }
            XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { box() != nil }, "harness: the consent box is there")
            _ = box()?.accessibilityActivate()
            XCTAssertTrue(h.wait(2) { box()?.accessibilityTraits.contains(.selected) == true }, "harness: the box is ticked")
        }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        let cg = try XCTUnwrap(img.cgImage)
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var n = 0
        for i in stride(from: 0, to: buf.count, by: 4) {
            let r = Int(buf[i]), g = Int(buf[i + 1]), b = Int(buf[i + 2])
            if r <= 8 && abs(g - 0xB0) <= 8 && abs(b - 0x50) <= 8 { n += 1 }
        }
        NSLog("[colour-keys] \(cta.prefix(90)) tick=\(tick != nil) green=\(n)")
        return n
    }

    private let words = "I agree to the terms of renewal and billing"
    private var consent: String { "\"consent_text\": \"\(words)\"" }
    private let linked = #""consent_text": "I agree to the [terms of renewal](https://example.com/terms)""#

    func testConsentCheckboxColorFillsTheTickedBox() throws {
        let key = ##", "consent_checkbox_color": "#00B050""##
        XCTAssertEqual(try greenPixels(cta: consent + key), 0, "an unticked box is not filled")
        XCTAssertGreaterThan(try greenPixels(cta: consent + key, tick: words), 250, "the ticked box is the authored colour")
        XCTAssertEqual(try greenPixels(cta: consent, tick: words), 0, "CONTROL: unset, a ticked box is another colour")
    }

    func testConsentTextColorDrawsTheWords() throws {
        XCTAssertGreaterThan(try greenPixels(cta: consent + ##", "consent_text_color": "#00B050""##), 40)
        XCTAssertEqual(try greenPixels(cta: consent), 0, "CONTROL: unset")
    }

    func testConsentLinkColorDrawsTheLinkAndOnlyTheLink() throws {
        let key = ##", "consent_link_color": "#00B050""##
        XCTAssertGreaterThan(try greenPixels(cta: linked + key), 20)
        XCTAssertEqual(try greenPixels(cta: consent + key), 0, "CONTROL: words with no link take none of it")
        XCTAssertEqual(try greenPixels(cta: linked), 0, "CONTROL: unset")
    }

    func testCtaSubtitleColorDrawsTheSecondLine() throws {
        XCTAssertGreaterThan(try greenPixels(cta: ##""cta_subtitle": "Cancel anytime", "cta_subtitle_color": "#00B050""##), 20)
        XCTAssertEqual(try greenPixels(cta: #""cta_subtitle": "Cancel anytime""#), 0, "CONTROL: unset")
    }

    func testFooterNoteBgColorFillsTheChip() throws {
        XCTAssertGreaterThan(try greenPixels(cta: ##""footer_note_text": "No payment due now", "footer_note_bg_color": "#00B050""##), 800)
        XCTAssertEqual(try greenPixels(cta: #""footer_note_text": "No payment due now""#), 0, "CONTROL: unset")
    }
}
