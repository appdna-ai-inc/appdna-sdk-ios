import XCTest
import SwiftUI
@testable import AppDNASDK

/// What VoiceOver says for the paywall's separate Back button (`dismiss.back`), read from the accessibility tree of the
/// REAL `PaywallRenderer` in a key window.
///
/// The chevron (and arrow) has no text, so it is labelled "Back". The text link is announced by its visible text:
/// "Back" by default, and a custom "Not now" as "Not now". Overriding a visible label with a different spoken name
/// breaks the accessibility rule that the spoken name contains the label on screen (WCAG 2.5.3).
@MainActor
final class PaywallBackLabelRenderTests: XCTestCase {
    private func labels(style: String, text: String?) throws -> [String] {
        let textField = text.map { #", "text": "\#($0)""# } ?? ""
        let json = #"""
        { "id": "p", "name": "synthetic",
          "layout": { "type": "stack", "background": { "color": "#FFFFFF" },
            "sections": [ { "type": "header", "config": { "title": "A synthetic paywall" } } ] },
          "plans": [],
          "dismiss": { "allowed": true, "type": "x_button",
            "back": { "enabled": true, "style": "\#(style)", "position": "top_left"\#(textField) } } }
        """#
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(1.0)
        return h.labels()
    }

    func testTheChevronIsAnnouncedAsBack() throws {
        let seen = try labels(style: "chevron", text: nil)
        XCTAssertTrue(seen.contains("Back"), "the chevron must read \"Back\"; saw \(seen)")
        // Control: the harness sees the close too, so an absent "Back" is not an empty tree.
        XCTAssertTrue(seen.contains("Close"), "the close must be in the tree; saw \(seen)")
    }

    func testADefaultTextLinkIsAnnouncedAsBack() throws {
        let seen = try labels(style: "text_link", text: nil)
        XCTAssertTrue(seen.contains("Back"), "a default text link reads its text, \"Back\"; saw \(seen)")
    }

    func testACustomTextLinkIsAnnouncedByItsVisibleText() throws {
        let seen = try labels(style: "text_link", text: "Not now")
        XCTAssertTrue(seen.contains("Close"), "the close must be in the tree; saw \(seen)")
        XCTAssertTrue(seen.contains("Not now"), "a custom text link must read its visible text; saw \(seen)")
        XCTAssertFalse(seen.contains("Back"), "a custom text link must not be announced as \"Back\"; saw \(seen)")
    }
}
