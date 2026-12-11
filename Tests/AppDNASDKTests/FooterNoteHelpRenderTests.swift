import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2794 — the help glyph after the footer note chip (`footer_note_help_icon`, `footer_note_help_color`), RENDERED through
 the real `PaywallRenderer` and read back as pixels: the glyph is authored magenta, a colour nothing else on the page
 uses, and the note's own text cyan. The CONTROL, in the same class, renders the same note with no icon: the note's ink
 is seen and no magenta is. Android `FooterNoteHelpRenderTest` lays it out and taps it; iOS `FooterNoteHelpTests` pins
 the resolver and the symbol. Synthetic copy.
*/
@MainActor
final class FooterNoteHelpRenderTests: XCTestCase {
    let magenta = (0xFF, 0x00, 0xFF)
    let cyan = (0x00, 0xAA, 0xFF)

    private func render(icon: Bool) throws -> PaywallPagePixels.Px {
        let glyph = icon ? #", "footer_note_help_icon": "help-circle""# : ""
        return try PaywallPagePixels.render(PaywallPagePixels.pinnedPaywall(ctaConfig:
            ##""footer_note_text": "Cancel anytime", "footer_note_text_color": "#00AAFF", "footer_note_help_color": "#FF00FF""## + glyph))
    }

    func testTheHelpGlyphIsDrawnAfterTheNoteInItsColour() throws {
        let px = try render(icon: true)
        XCTAssertGreaterThan(px.count(cyan), 10, "the harness sees the note's ink")
        // A 16pt filled circle: well over a hundred pixels at any scale.
        XCTAssertGreaterThan(px.count(magenta), 100, "the help glyph is drawn in its authored colour")
    }

    func testControlNoIconDrawsTheNoteAndNoGlyph() throws {
        let px = try render(icon: false)
        XCTAssertGreaterThan(px.count(cyan), 10, "CONTROL: the harness sees the note's ink")
        XCTAssertEqual(px.count(magenta), 0, "no glyph without an icon")
    }
}
