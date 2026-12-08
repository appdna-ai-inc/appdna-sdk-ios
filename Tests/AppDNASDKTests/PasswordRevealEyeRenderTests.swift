import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// The password field's show / hide eye is Lucide's `Eye`, as the console draws it (22 pt, stroke 1.75).
///
/// What tells the two glyphs apart is their PROPORTIONS, not the pupil: SF's `eye` also draws a ring pupil (hold 6's red
/// pass on base read centreInk = 0, ringInk = 36 for SF, the same as Lucide), so an empty-centre assertion passes on base
/// and proves nothing. Lucide's almond is 21.75 x 15.05 of its 24 box with the stroke (about 1.4 wide-to-tall, ~0.9 of
/// the box wide); SF's `eye` fills its box's width and is flatter (base: 39.3 x 24 in a 40 box, 1.64). Read as magenta
/// pixels.
@MainActor
final class PasswordRevealEyeRenderTests: G10RenderCase {
    private func eye(_ config: [String: Any]) throws -> (box: CGRect, centreInk: Int, ringInk: Int) {
        let raw: [[String: Any]] = [[
            "id": "p", "type": "input_password", "field_id": "pw", "field_placeholder": "Password",
            "field_config": config,
        ]]
        let r = try pixels(render(raw))
        let eye = try XCTUnwrap(box(r, magenta), "the eye is drawn")
        // The pupil's centre, and a point on the pupil's ring (r = 3 of the ~22 inked units, to the left).
        let s = eye.width / 22
        let centre = CGRect(x: eye.midX - 1, y: eye.midY - 1, width: 2, height: 2)
        let ring = CGRect(x: eye.midX - 3 * s - 1, y: eye.midY - 1, width: 2, height: 2)
        return (eye, count(r, within: centre, magenta), count(r, within: ring, magenta))
    }

    func testTheRevealEyeHasLucidesProportions() throws {
        let e = try eye(["reveal_icon_color": "#FF00FF", "reveal_icon_size": 40])
        let aspect = e.box.width / e.box.height
        NSLog("[g10-eye] eye=\(e.box) aspect=\(aspect) widthOfBox=\(e.box.width / 40) centreInk=\(e.centreInk) ringInk=\(e.ringInk)")
        // Control: the harness sees the eye's pupil (both glyphs ink a ring there), so a blank capture cannot pass.
        XCTAssertGreaterThan(e.ringInk, 0, "control: the pupil's ring is inked")
        XCTAssertEqual(Double(aspect), 1.42, accuracy: 0.1, "Lucide's eye is ~1.4 wide-to-tall; SF's eye is 1.64")
        XCTAssertEqual(Double(e.box.width / 40), 0.9, accuracy: 0.04, "Lucide's eye inks ~0.9 of its box's width; SF's fills it")
    }

    func testAnUnsizedEyeIsTheConsoles22PointLucideEye() throws {
        let e = try eye(["reveal_icon_color": "#FF00FF"])
        let aspect = e.box.width / e.box.height
        NSLog("[g10-eye unsized] eye=\(e.box) aspect=\(aspect) ringInk=\(e.ringInk)")
        XCTAssertGreaterThan(e.ringInk, 0, "control: the pupil's ring is inked")
        XCTAssertEqual(Double(aspect), 1.42, accuracy: 0.12, "Lucide's proportions, not SF's 1.64")
        XCTAssertEqual(Double(e.box.width), 22 * 0.9, accuracy: 2.5, "unset draws the console's 22 pt eye")
    }
}
