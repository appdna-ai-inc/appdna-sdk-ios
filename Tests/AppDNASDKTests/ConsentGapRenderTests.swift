import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2885 — a cta section's `consent_gap` (the space between the consent row and the button, 0-40; unset keeps the group's
 own spacing, 8), RENDERED through the real `PaywallRenderer` and read back as pixels: the consent box's ring is drawn
 magenta and the CTA's face pure blue (both colours nothing else on the page uses), so the rows between the ring's last
 row and the face's first row are the gap. Every check is measured against the unset render in the same test, and the
 CONTROL (an authored 8 is the unset look) runs in the same class. Android `ConsentGapRenderTest` is the same; iOS
 `ConsentGapTests` pins the resolver. Synthetic copy.
*/
@MainActor
final class ConsentGapRenderTests: XCTestCase {
    let magenta = (0xFF, 0x00, 0xFF)
    let blue = (0x00, 0x00, 0xFF)

    /// Points from the ring's last row to the CTA face's first row below it, or nil if the harness saw either missing.
    private func gap(_ gapJSON: String) throws -> Double? {
        let cfg = ##""consent_text": "I agree to the terms", "consent_dims_cta": false, "consent_checkbox_border_color": "#FF00FF", "consent_checkbox_border_width": 4"##
            + gapJSON
        let px = try PaywallPagePixels.render(PaywallPagePixels.pinnedPaywall(ctaConfig: cfg, ctaHex: "#0000FF"))
        guard let ring = px.rows(magenta, minRun: 2), let face = px.rows(blue, minRun: px.w / 2, from: ring.1 + 1) else { return nil }
        return Double(face.0 - ring.1) / px.scale
    }

    func testAConsentGapWidensTheSpaceAboveTheButton() throws {
        let base = try XCTUnwrap(try gap(""), "the harness sees the ring and the face, unset")
        let wide = try XCTUnwrap(try gap(#", "consent_gap": 40"#), "the harness sees the ring and the face, 40")
        XCTAssertEqual(wide - base, 32, accuracy: 3, "40pt authored vs the unset 8pt (unset \(base), authored \(wide))")
        let clamped = try XCTUnwrap(try gap(#", "consent_gap": 90"#))
        XCTAssertEqual(clamped - base, 32, accuracy: 3, "90 clamps to 40 (\(clamped) vs \(base))")
    }

    func testControlAnAuthored8IsTheUnsetLook() throws {
        let base = try XCTUnwrap(try gap(""), "CONTROL: the harness sees the ring and the face")
        let eight = try XCTUnwrap(try gap(#", "consent_gap": 8"#))
        XCTAssertEqual(eight, base, accuracy: 1, "8 authored = unset")
    }
}
