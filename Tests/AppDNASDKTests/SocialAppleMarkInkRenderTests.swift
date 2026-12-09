import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// The Apple mark in a social_login pill takes the label colour (white on black), never the Button tint.
@MainActor
final class SocialAppleMarkInkRenderTests: G10RenderCase {
    // MARK: 2 — the Apple mark takes the label's colour, not the system tint

    private func apple(_ extra: [String: Any] = [:]) -> [[String: Any]] {
        var p: [String: Any] = ["type": "apple", "label": "Sign in with Apple", "enabled": true, "bg_color": "#000000"]
        extra.forEach { p[$0.key] = $0.value }
        return [["id": "sl", "type": "social_login", "button_style": "filled", "providers": [p]]]
    }

    func testTheAppleMarkIsWhiteOnTheBlackPill() throws {
        let systemBlue: Match = { r, g, b in Int(b) > 200 && Int(b) - Int(r) > 120 && (90...160).contains(Int(g)) }
        // CONTROL: authored blue ink makes the label (and so the mark) blue, and the harness sees it.
        let blueInk = count(try pixels(render(apple(["text_color": "#007AFF"]))), systemBlue)
        XCTAssertGreaterThan(blueInk, 100, "control: the harness can see blue ink on the pill")

        let r = try pixels(render(apple()))
        let blue = count(r, systemBlue)
        let pill = try XCTUnwrap(box(r) { r, g, b in r < 8 && g < 8 && b < 8 }, "the black pill is drawn")
        // The mark sits before the label, in the left part of the label run: white there too.
        let white = count(r, within: pill, nearWhite)
        NSLog("[g10-apple] blueInk=\(blueInk) blue=\(blue) white=\(white) pill=\(pill)")
        XCTAssertLessThan(blue, 10, "the Apple mark is not tinted with the system blue")
        XCTAssertGreaterThan(white, 200, "label and mark are white")
    }
}
