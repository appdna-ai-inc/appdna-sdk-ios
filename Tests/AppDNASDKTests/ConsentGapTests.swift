import XCTest
@testable import AppDNASDK

/*
 A cta section's `consent_gap`: the space between the consent row and the button (0-40); unset keeps the CTA group's own
 spacing (`restore_gap`, default 8). Android `ConsentGapRenderTest` measures the laid-out rows; the rule is pinned by the
 shared fixture `paywall_purchase_elements` (`consent_gap`). Synthetic content only.
*/
final class ConsentGapTests: XCTestCase {
    private func data(_ json: String) throws -> PaywallSectionData {
        try JSONDecoder().decode(PaywallSectionData.self, from: Data(json.utf8))
    }

    func testResolver() throws {
        XCTAssertNil(PaywallPurchaseElements.consentGap(try data("{}")), "unset: the group's own spacing")
        XCTAssertEqual(PaywallPurchaseElements.consentGap(try data(#"{"consent_gap":19}"#)), 19)
        XCTAssertEqual(PaywallPurchaseElements.consentGap(try data(#"{"consent_gap":-4}"#)), 0)
        XCTAssertEqual(PaywallPurchaseElements.consentGap(try data(#"{"consent_gap":90}"#)), 40)
    }
}
