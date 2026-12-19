import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #3534 — A ROW OF A FILLED BUTTON + A TEXT BUTTON DRAWS BOTH, AND BOTH WORK.

 The generator writes a text button with `"style": "text"` beside `"variant": "text"`. `style` is a button's
 Typography OBJECT, so the string failed `TextStyleConfig` and threw out of `ContentBlock.init(from:)`; the row's
 lenient `children` array then dropped the whole button. The row held one child, which filled it: no second button,
 no accessibility node, no tap. Android's `objMap` reads the string as null and keeps the button.

 The instrument: the REAL `MessageRenderer`, given a bottom-sheet message decoded from the JSON the server publishes,
 hosted in a real key window (`HostedStep`), its accessibility tree read and its buttons activated.

 THE CONTROLS, in the same test: the filled button is found as a button with a real width (the harness can see a
 row's button at all), and the decode of the same row WITHOUT the stray `style` keeps two children (the shape is
 otherwise drawable). Synthetic copy (Rule 11).
*/
@MainActor
final class MessageButtonRowRenderTests: XCTestCase {

    private let primary = "Primary action"
    private let later = "Maybe later"

    private func message(textButtonStyle: String) throws -> MessageConfig {
        let json = """
        { "name": "synthetic", "message_type": "modal",
          "content": { "title": "A synthetic sheet", "text_color": "#1A1A2E", "background_color": "#F7F4FF",
            "presentation": { "style": "bottom_sheet", "height": "fit", "backdrop": "dim" },
            "dismiss_allowed": true,
            "content_blocks": [
              { "id": "list_1", "type": "list", "items": ["One", "Two"], "list_style": "check" },
              { "id": "row_1", "type": "row", "children": [
                { "id": "btn_primary", "type": "button", "text": "\(primary)", "action": "next",
                  "bg_color": "#D4AF37", "text_color": "#1A1A2E" },
                { "id": "btn_later", "type": "button", "text": "\(later)", \(textButtonStyle)
                  "variant": "text", "action": "dismiss", "text_color": "#6B6B6B" } ] } ] },
          "trigger_rules": { "event": "e" } }
        """
        return try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
    }

    private func rowChildren(_ config: MessageConfig) -> [String] {
        (config.content?.content_blocks?.first { $0.id == "row_1" }?.children ?? []).map(\.id)
    }

    /// The decode: the text button survives a `style` that is not a Typography object.
    func testATextButtonWithAStringStyleIsKeptInItsRow() throws {
        // CONTROL: without the stray key the row has both buttons.
        XCTAssertEqual(rowChildren(try message(textButtonStyle: "")), ["btn_primary", "btn_later"])
        XCTAssertEqual(rowChildren(try message(textButtonStyle: #""style": "text","#)), ["btn_primary", "btn_later"],
                       "a string `style` dropped the button from its row (#3534)")
        // A Typography object still decodes as one.
        let styled = try message(textButtonStyle: #""style": {"font_size": 15},"#)
        let later = styled.content?.content_blocks?.first { $0.id == "row_1" }?.children?.last
        XCTAssertEqual(later?.style?.font_size, 15)
    }

    /// The render: both buttons are in the tree with a width, and each does what its action says.
    func testBothButtonsAreDrawnAndEachWorks() throws {
        var dismissed = 0, primaryTaps = 0
        let config = try message(textButtonStyle: #""style": "text","#)
        let hosted = HostedStep(
            MessageRenderer(messageId: "m", config: config, onCTATap: { primaryTaps += 1 }, onDismiss: { dismissed += 1 })
                .environment(\.colorScheme, .light)
        )
        defer { hosted.close() }
        XCTAssertTrue(hosted.wait(HostedStep.lookupTimeout) { hosted.has(label: self.primary) },
                      "control: the filled button is read: \(hosted.labels())\(hosted.treeDiagnosis())")
        hosted.spin(1.0)   // the sheet's entrance

        func button(_ label: String) -> NSObject? {
            hosted.elements().first { $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button) }
        }
        let p = try XCTUnwrap(button(primary), "control: the filled button is a button: \(hosted.labels())")
        let l = try XCTUnwrap(button(later), "the text button has no accessibility node (#3534): \(hosted.labels())")
        NSLog("[3534] primary=\(p.accessibilityFrame) later=\(l.accessibilityFrame)")
        XCTAssertGreaterThan(p.accessibilityFrame.width, 40, "control: the filled button has a width")
        XCTAssertGreaterThan(l.accessibilityFrame.width, 40, "the text button is drawn with a width")
        XCTAssertFalse(p.accessibilityFrame.intersects(l.accessibilityFrame), "the two buttons share the row side by side")
        XCTAssertEqual(p.accessibilityFrame.midY, l.accessibilityFrame.midY, accuracy: 4, "both sit in the one row")

        XCTAssertTrue(hosted.tap(later) { $0 == self.later })
        XCTAssertEqual(dismissed, 1, "\"\(later)\" (action dismiss) closes the message")
        XCTAssertEqual(primaryTaps, 0, "the text button does not run the primary action")
        XCTAssertTrue(hosted.tap(primary) { $0 == self.primary })
        XCTAssertEqual(primaryTaps, 1, "the filled button (action next) runs the primary action")
    }
}
