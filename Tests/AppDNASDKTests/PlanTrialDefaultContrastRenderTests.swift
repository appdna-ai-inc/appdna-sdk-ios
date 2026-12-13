import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 an unauthored trial line reads at WCAG AA on a light card, RENDERED through the real `PaywallRenderer` in a key
 window and read back as pixels, with a light orange accent (#FF8800, 2.4:1 on white): the accent darkened to #B35F00 on
 white (iOS's unselected card there), the accent itself on a dark page, and an authored colour drawn as authored. The
 CTA is drawn in the accent too, so the trial line's own accent ink is the frame's minus the same frame's with the trial
 line authored in another colour. Android `PlanTrialDefaultContrastRenderTest`.
 Synthetic content only.
*/
@MainActor
final class PlanTrialDefaultContrastRenderTests: XCTestCase {

    private func host(style: String, page: String, trialColor: String?) throws -> HostedStep {
        let colour = trialColor.map { #", "trial_text_color": "\#($0)""# } ?? ""
        let json = """
        { "id": "pw_trial_contrast", "layout": { "type": "stack", "background": { "type": "color", "value": "\(page)" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "\(style)", "selected_border_color": "#1E40AF" \(colour), "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$39.99/year",
                "use_store_price": false, "is_default": false, "trial": { "duration_days": 7, "label": "7-day free trial" } },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$6.99/month",
                "use_store_price": false, "is_default": true } ] } },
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

    /// Pixels within a few levels of `hex`.
    private func ink(_ hex: Int, style: String, page: String, trialColor: String?) throws -> Int {
        let h = try host(style: style, page: page, trialColor: trialColor)
        defer { h.close() }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        func near(_ i: Int, _ r: Int, _ g: Int, _ b: Int) -> Bool {
            let dr: Int = abs(Int(buf[i]) - r)
            let dg: Int = abs(Int(buf[i + 1]) - g)
            let db: Int = abs(Int(buf[i + 2]) - b)
            return dr <= 10 && dg <= 10 && db <= 10
        }
        var n = 0
        for i in stride(from: 0, to: buf.count, by: 4) where near(i, (hex >> 16) & 0xFF, (hex >> 8) & 0xFF, hex & 0xFF) { n += 1 }
        return n
    }

    /// The accent drawn by the trial line alone.
    private func trialAccentInk(_ style: String, page: String) throws -> Int {
        try ink(0xFF8800, style: style, page: page, trialColor: nil) - ink(0xFF8800, style: style, page: page, trialColor: "#7C3C70")
    }

    private func checkUnsetOnWhite(_ style: String) throws {
        let accent = try trialAccentInk(style, page: "#FFFFFF")
        XCTAssertLessThan(accent, 5, "unset on white must not draw the 2.4:1 accent (\(style))")
        let dark = try ink(0xB35F00, style: style, page: "#FFFFFF", trialColor: nil)
        XCTAssertGreaterThan(dark, 20, "unset on white must draw the darkened accent (\(style))")
    }

    func testUnsetReadsOnWhiteVerticalStack() throws { try checkUnsetOnWhite("vertical_stack") }
    func testUnsetReadsOnWhiteRadioList() throws { try checkUnsetOnWhite("radio_list") }

    /// CONTROL, true before and after the change.
    func testControlDarkPageKeepsTheAccent() throws {
        for style in ["vertical_stack", "radio_list"] {
            let n = try trialAccentInk(style, page: "#111827")
            XCTAssertGreaterThan(n, 20, "a dark page keeps the accent (\(style))")
        }
    }

    func testAuthoredColourIsDrawn() throws {
        for style in ["vertical_stack", "radio_list"] {
            let n = try ink(0x7C3C70, style: style, page: "#FFFFFF", trialColor: "#7C3C70")
            XCTAssertGreaterThan(n, 20, "trial_text_color is drawn as authored (\(style))")
        }
    }
}
