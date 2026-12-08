import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// The password field's show / hide eye is Lucide's `Eye`, as the console draws it: its pupil is a RING (empty centre),
/// where SF's `eye` has a solid pupil. Read as magenta pixels of a 40pt eye.
@MainActor
final class PasswordRevealEyeRenderTests: G10RenderCase {
    func testTheRevealEyeHasARingPupil() throws {
        let raw: [[String: Any]] = [[
            "id": "p", "type": "input_password", "field_id": "pw", "field_placeholder": "Password",
            "field_config": ["reveal_icon_color": "#FF00FF", "reveal_icon_size": 40],
        ]]
        let r = try pixels(render(raw))
        let eye = try XCTUnwrap(box(r, magenta), "the eye is drawn")
        // The eye's centre (the pupil's centre) and a point on the pupil's ring (r = 3 of 24, to the left).
        let s = eye.width / 22  // the eye's ink spans ~x 1...23 of its 24 box
        let centre = CGRect(x: eye.midX - 1, y: eye.midY - 1, width: 2, height: 2)
        let ring = CGRect(x: eye.midX - 3 * s - 1, y: eye.midY - 1, width: 2, height: 2)
        let centreInk = count(r, within: centre, magenta), ringInk = count(r, within: ring, magenta)
        NSLog("[g10-eye] eye=\(eye) centreInk=\(centreInk) ringInk=\(ringInk)")
        XCTAssertGreaterThan(ringInk, 0, "control: the pupil's ring is inked")
        XCTAssertEqual(centreInk, 0, "the pupil's centre is empty: a ring, not SF's solid pupil")
    }
}
