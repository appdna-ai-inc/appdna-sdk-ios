import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// #2983: in a content block a Lucide icon draws its OUTLINE symbol, as the console does, except the names the console
/// fills (`IconMapping.lucideDrawnSolid`, held equal to `lucide-solid.ts`). Read as magenta ink of a 48pt button icon.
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
        // CONTROL: the harness tells the filled symbol from its outline.
        let sfFilled = try ink("sf-symbols", "info.circle.fill")
        let sfOutline = try ink("sf-symbols", "info.circle")
        XCTAssertGreaterThan(sfFilled, sfOutline * 2, "control: a filled disc has far more ink than its outline")

        let lucideInfo = try ink("lucide", "info")
        let lucideLock = try ink("lucide", "lock")
        let sfLockFilled = try ink("sf-symbols", "lock.fill")
        let sfLock = try ink("sf-symbols", "lock")
        NSLog("[g10-lucide] sfFilled=\(sfFilled) sfOutline=\(sfOutline) info=\(lucideInfo) lock=\(lucideLock) sfLockFilled=\(sfLockFilled) sfLock=\(sfLock)")
        XCTAssertEqual(Double(lucideInfo), Double(sfOutline), accuracy: Double(sfOutline) * 0.05, "lucide info draws info.circle")
        XCTAssertEqual(Double(lucideLock), Double(sfLock), accuracy: Double(sfLock) * 0.05, "lucide lock draws lock")
        XCTAssertGreaterThan(sfLockFilled, sfLock, "control: lock.fill has more ink than lock")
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
