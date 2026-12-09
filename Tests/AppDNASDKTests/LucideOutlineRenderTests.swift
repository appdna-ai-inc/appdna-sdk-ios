import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// In a content block a Lucide icon is drawn from Lucide's own vectors (the lucide-react paths the console draws), as
/// strokes, except the names the console fills (`IconMapping.lucideDrawnSolid`), which keep their filled SF symbol.
/// Read as the magenta ink of a 48pt button icon.
@MainActor
final class LucideOutlineRenderTests: G10RenderCase {
    private func iconButton(_ library: String, _ name: String) -> [[String: Any]] {
        [[
            "id": "b", "type": "button", "text": "Go", "variant": "text", "text_color": "#FFFFFF", "bg_color": "#FFFFFF",
            "field_config": ["button_icon": ["library": library, "name": name, "color": "#FF00FF", "size": 48]],
        ]]
    }

    private func ink(_ library: String, _ name: String) throws -> Int {
        count(try pixels(render(iconButton(library, name))), magenta)
    }

    func testALucideIconInABlockDrawsItsOutline() throws {
        // CONTROL: the harness tells a filled symbol from its outline.
        let sfFilled = try ink("sf-symbols", "lock.fill")
        let sfOutline = try ink("sf-symbols", "lock")
        XCTAssertGreaterThan(sfFilled, sfOutline + 500, "control: a filled lock has more ink than its outline")
        let lock = try ink("lucide", "lock")
        NSLog("[g10-lucide] sfLockFilled=\(sfFilled) sfLock=\(sfOutline) lucideLock=\(lock)")
        XCTAssertGreaterThan(lock, 200, "the Lucide lock is drawn")
        XCTAssertLessThan(lock, sfFilled * 3 / 4, "the Lucide lock is strokes, not the filled symbol")
    }

    /// Lucide `toggle-left` is a rounded 20 x 14 rect and a radius-3 circle at (9, 12) of its 24 box, all strokes: the
    /// circle's centre is EMPTY and its ring is inked. SF Symbols has no such glyph (the old mapping drew `switch.2`).
    func testTheToggleIsLucidesOwnGlyph() throws {
        let r = try pixels(render(iconButton("lucide", "toggle-left")))
        let glyph = try XCTUnwrap(box(r, magenta), "the toggle is drawn")
        // The ink spans the rect (x 2...22, y 5...19 of 24) plus a 1-unit half stroke each side: 22 x 16 units.
        let s = glyph.width / 22
        let left = glyph.minX - 1 * s, top = glyph.minY - 4 * s
        let centre = CGRect(x: left + 9 * s - 1, y: top + 12 * s - 1, width: 2, height: 2)
        let ring = CGRect(x: left + 6 * s - 1, y: top + 12 * s - 1, width: 2, height: 2)
        let centreInk = count(r, within: centre, magenta), ringInk = count(r, within: ring, magenta)
        NSLog("[g10-lucide-toggle] glyph=\(glyph) centreInk=\(centreInk) ringInk=\(ringInk)")
        XCTAssertGreaterThan(ringInk, 0, "control: the ring at the circle's left edge is inked")
        XCTAssertEqual(centreInk, 0, "the circle's centre is empty (a stroked ring, not a filled knob)")
        XCTAssertEqual(glyph.width / glyph.height, 22.0 / 16.0, accuracy: 0.12, "the glyph is the 20 x 14 rounded rect")
    }

    func testANameTheConsoleFillsStaysFilled() throws {
        let lucideHeart = try ink("lucide", "heart")
        let sfHeartFill = try ink("sf-symbols", "heart.fill")
        let sfHeart = try ink("sf-symbols", "heart")
        NSLog("[g10-lucide-solid] heart=\(lucideHeart) sfHeartFill=\(sfHeartFill) sfHeart=\(sfHeart)")
        XCTAssertGreaterThan(sfHeartFill, sfHeart, "control: the filled heart has more ink")
        XCTAssertEqual(lucideHeart, sfHeartFill, "heart is in the console's solid set, so it stays heart.fill")
    }
}
