import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A form step's scroll content gains the keyboard's height as room while the keyboard is up, so a Continue in the
 scrolling content (not pinned) can be scrolled above the keyboard. The step's scroll view ignores the keyboard on
 purpose (a focused field must not move the form), and before this the covered button could not be reached: a walked
 sign-up form stayed stuck. Driven through the real `ThreeZoneStepLayout` in a key window by posting the keyboard's own
 frame notifications, and read from the hosting UIScrollView's content height. THE CONTROL: a keyboard frame entirely
 below the screen adds nothing, and hiding the keyboard gives the room back.
*/
@MainActor
final class KeyboardRoomRenderTests: XCTestCase {
    private func scrollViews(in view: UIView) -> [UIScrollView] {
        var out: [UIScrollView] = []
        if let s = view as? UIScrollView { out.append(s) }
        for v in view.subviews { out += scrollViews(in: v) }
        return out
    }

    private func contentHeight(_ h: HostedStep) -> CGFloat {
        h.host.view.layoutIfNeeded()
        h.spin(0.4)
        return scrollViews(in: h.host.view).map(\.contentSize.height).max() ?? -1
    }

    private func postKeyboard(top: CGFloat, height: CGFloat) {
        let screen = UIScreen.main.bounds
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [
            UIResponder.keyboardFrameEndUserInfoKey: CGRect(x: 0, y: top, width: screen.width, height: height),
        ])
    }

    func testTheKeyboardAddsRoomUnderTheScrollingContent() throws {
        let json = ##"""
        [ { "id": "h", "type": "heading", "text": "A form" },
          { "id": "f", "type": "input_text", "field_id": "name", "field_placeholder": "Name" },
          { "id": "go", "type": "button", "text": "Continue", "action": "next" } ]
        """##
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
        let h = HostedStep(ThreeZoneStepLayout(blocks: blocks, onAction: { _, _ in },
                                               toggleValues: .constant([:]), inputValues: .constant([:])))
        defer { h.close() }
        let screenH = UIScreen.main.bounds.height
        let rest = contentHeight(h)
        XCTAssertGreaterThan(rest, 0, "control: the step's scroll view is found")

        postKeyboard(top: screenH, height: 336)          // CONTROL: a keyboard frame off the screen covers nothing
        let offscreen = contentHeight(h)
        postKeyboard(top: screenH - 336, height: 336)    // the keyboard up, covering 336pt
        let up = contentHeight(h)
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        let down = contentHeight(h)
        NSLog("[g10-keyboard] rest=\(rest) offscreen=\(offscreen) up=\(up) down=\(down)")
        XCTAssertEqual(offscreen, rest, accuracy: 0.5, "control: an off-screen keyboard adds no room")
        XCTAssertEqual(up - rest, 336, accuracy: 1, "the keyboard's height is added under the content")
        XCTAssertEqual(down, rest, accuracy: 0.5, "the room goes when the keyboard does")
        XCTAssertEqual(KeyboardOverlap.overlap(keyboardFrame: CGRect(x: 0, y: 500, width: 10, height: 400), screenHeight: 852), 352)
    }
}
