import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2768: OPERATES a server-driven screen's CTA footer (`cta_footer` and `sticky_footer`) through the REAL
 `SectionRegistry.shared.render`, the call `ScreenRenderer` makes. Each authored button is found by its label in
 the accessibility tree and activated, and the action the section hands to the screen is read back.
 `dto_parsing/screen_cta_footer_*` pins what the model resolves; this is whether a tap on the drawn button does it.
 A primary "open a screen in your app" button must hand `.deepLink(url:)` to the screen, which routes it through
 the SPEC-561 router (`AppDNA.deepLinks.route(_, source: "screen")`). Synthetic data only.
*/
/// What a footer tap handed to the screen, as text (free function: the context's closure is not main-actor isolated).
private func describeFooterAction(_ a: SectionAction) -> String {
    switch a {
    case .deepLink(let url): return "deepLink:\(url)"
    case .dismiss: return "dismiss"
    case .next: return "next"
    default: return "other:\(a)"
    }
}

@MainActor
final class CTAFooterOperateTests: XCTestCase {

    private final class Seen { var actions: [String] = [] }

    private func show(_ type: String) throws -> (HostedStep, Seen) {
        let json = """
        { "id": "scr_cta", "sections": [ { "id": "s1", "type": "\(type)", "data": {
            "primary_button": { "text": "Open settings", "action": "deep_link", "action_value": "exampleapp://settings" },
            "secondary_button": { "text": "Later", "action": "dismiss" } } } ] }
        """
        let screen = try JSONDecoder().decode(ScreenConfig.self, from: Data(json.utf8))
        let section = try XCTUnwrap(screen.sections?.first)
        let seen = Seen()
        let ctx = SectionContext(screenId: "scr_cta", onAction: { [weak seen] a in seen?.actions.append(describeFooterAction(a)) })
        let hosted = HostedStep(SectionRegistry.shared.render(section: section, context: ctx))
        hosted.spin(0.4)
        return (hosted, seen)
    }

    func testTappingTheFooterButtonsHandsTheirActionsToTheScreen() throws {
        for type in ["cta_footer", "sticky_footer"] {
            let (h, seen) = try show(type)
            // CONTROL: the harness can see both authored buttons (an empty tree would make every assertion below vacuous).
            XCTAssertTrue(h.has(label: "Open settings"), "[\(type)] labels: \(h.labels())")
            XCTAssertTrue(h.has(label: "Later"), "[\(type)] labels: \(h.labels())")
            XCTAssertEqual(seen.actions, [], "[\(type)] nothing fires before a tap")

            XCTAssertTrue(h.tap("primary") { $0 == "Open settings" })
            XCTAssertEqual(seen.actions, ["deepLink:exampleapp://settings"], "[\(type)] the primary opens the host screen")

            XCTAssertTrue(h.tap("secondary") { $0 == "Later" })
            XCTAssertEqual(seen.actions, ["deepLink:exampleapp://settings", "dismiss"], "[\(type)] the secondary closes")
            h.close()
        }
    }
}
