import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A MESSAGE'S CONTENT BLOCKS ARE DRAWN, AND EACH BLOCK BUTTON DOES WHAT ITS ACTION SAYS.

 The shared fixture `dto_parsing/message_content_blocks` pins the decode and the action routing. This OPERATES the
 REAL `MessageRenderer` (modal and fullscreen) through the accessibility tree (`HostedStep`): the heading, the list
 rows, the legal line and both side-by-side buttons are present, `next` runs the message's CTA, `dismiss` closes it
 and an unknown action does nothing. Red against the previous renderer: `content_blocks` was not decoded, so none of
 the block labels exist. The control in each test: a message without blocks still shows its own title and CTA.
 Synthetic content.
*/
@MainActor
final class MessageContentBlocksOperateTests: XCTestCase {

    private static let blocks = """
    [ { "id": "h", "type": "heading", "text": "Everything included", "level": 2 },
      { "id": "l", "type": "list", "list_style": "check", "items": ["First benefit row", "Second benefit row"] },
      { "id": "bad", "type": 7 },
      { "id": "r", "type": "row", "children": [
          { "id": "b1", "type": "button", "text": "Not now", "action": "dismiss", "variant": "outline" },
          { "id": "b2", "type": "button", "text": "Upgrade now", "action": "next", "variant": "primary" } ] },
      { "id": "odd", "type": "button", "text": "Odd action", "action": "request_permission" },
      { "id": "legal", "type": "text", "text": "Cancel anytime in settings." } ]
    """

    private func config(_ type: String, blocks: Bool) throws -> MessageConfig {
        let extra = blocks ? #", "content_blocks": \#(Self.blocks)"# : ""
        let json = """
        { "name": "synthetic", "message_type": "\(type)",
          "content": { "title": "A synthetic title", "body": "Body copy", "cta_text": "Main action",
                       "background_color": "#FFFFFF", "text_color": "#111111"\(extra) },
          "trigger_rules": { "event": "e" } }
        """
        return try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
    }

    private final class Calls { var cta = 0; var dismiss = 0 }

    private func show(_ c: MessageConfig) -> (HostedStep, Calls) {
        let calls = Calls()
        let hosted = HostedStep(MessageRenderer(messageId: "m", config: c, onCTATap: { calls.cta += 1 }, onDismiss: { calls.dismiss += 1 })
            .environment(\.colorScheme, .light))
        hosted.spin(1.0)
        return (hosted, calls)
    }

    private func has(_ h: HostedStep, _ text: String) -> Bool {
        h.wait(HostedStep.lookupTimeout) { h.labels().contains(where: { $0.contains(text) }) }
    }

    func testBlocksAreDrawnAndEachButtonDoesItsAction() throws {
        for type in ["modal", "fullscreen"] {
            let (h, calls) = show(try config(type, blocks: true))
            for t in ["Everything included", "First benefit row", "Second benefit row", "Not now", "Upgrade now", "Cancel anytime in settings."] {
                XCTAssertTrue(has(h, t), "[\(type)] '\(t)' is drawn; labels: \(h.labels())")
            }
            XCTAssertTrue(h.tap("next block button") { $0 == "Upgrade now" }, "[\(type)]")
            XCTAssertTrue(h.wait(2) { calls.cta == 1 }, "[\(type)] next = the message's CTA (cta \(calls.cta), dismiss \(calls.dismiss))")
            XCTAssertTrue(h.tap("unknown-action block button") { $0 == "Odd action" }, "[\(type)]")
            h.spin(0.4)
            XCTAssertEqual(calls.cta + calls.dismiss, 1, "[\(type)] an unknown action does nothing")
            XCTAssertTrue(h.tap("dismiss block button") { $0 == "Not now" }, "[\(type)]")
            XCTAssertTrue(h.wait(2) { calls.dismiss == 1 }, "[\(type)] dismiss = close")
            h.close()
        }
    }

    func testControlAMessageWithoutBlocksShowsItsOwnTitleAndCta() throws {
        let (h, calls) = show(try config("modal", blocks: false))
        XCTAssertTrue(has(h, "A synthetic title"), "labels: \(h.labels())")
        XCTAssertFalse(h.labels().contains(where: { $0.contains("Everything included") }))
        XCTAssertTrue(h.tap("CTA") { $0 == "Main action" })
        XCTAssertTrue(h.wait(2) { calls.cta == 1 })
        h.close()
    }
}
