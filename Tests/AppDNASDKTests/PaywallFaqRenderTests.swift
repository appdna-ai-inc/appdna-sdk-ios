import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2433 — OPERATES the paywall `faq` section (`PaywallFaqSection`, fed by `PaywallFaqSection.items` exactly as the
 renderer feeds it) in a real key window: `expand_first` shows the first answer, activating a question (a VoiceOver
 double-tap runs the button's action) toggles its answer. The decode is pinned by `dto_parsing/paywall_faq_section`.
 CONTROL: before any tap the second answer is not drawn. Synthetic content.
*/
@MainActor
final class PaywallFaqRenderTests: XCTestCase {
    func testTheFirstAnswerIsOpenAndActivatingAQuestionTogglesIt() throws {
        let json = #"""
        { "id": "p", "name": "p", "layout": { "type": "stack", "sections": [ { "id": "f", "type": "faq", "config": {
          "title": "Questions", "expand_first": true, "faq_items": [
            { "question": "Can I cancel anytime?", "answer": "Yes, from your store settings." },
            { "question": "When am I charged?", "answer": "When the free trial ends." },
            { "question": "  ", "answer": "dropped" } ] } } ] } }
        """#
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let data = config.sections.first?.data
        let items = PaywallFaqSection.items(data)
        XCTAssertEqual(items.map(\.0), ["Can I cancel anytime?", "When am I charged?"])
        let h = HostedStep(PaywallFaqSection(title: data?.title, items: items, expandFirst: data?.expandFirst ?? false,
                                             questionColor: .black, answerColor: nil, dividerColor: nil).padding(16))
        defer { h.close() }
        h.spin(0.5)
        XCTAssertTrue(h.wait(3) { h.has(label: "Yes, from your store settings.") }, "first answer open: \(h.labels())")
        XCTAssertFalse(h.has(label: "When the free trial ends."), "control: second answer closed")
        XCTAssertTrue(h.tap("second question") { $0 == "When am I charged?" }, "labels: \(h.labels())")
        h.spin(0.5)
        XCTAssertTrue(h.wait(2) { h.has(label: "When the free trial ends.") }, "tap opens it: \(h.labels())")
        XCTAssertTrue(h.tap("first question") { $0 == "Can I cancel anytime?" })
        h.spin(0.5)
        XCTAssertTrue(h.wait(2) { !h.has(label: "Yes, from your store settings.") }, "tap closes it: \(h.labels())")
    }
}
