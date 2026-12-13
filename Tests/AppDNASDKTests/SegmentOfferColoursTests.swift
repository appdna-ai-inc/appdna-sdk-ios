import XCTest
@testable import AppDNASDK

/// #3299: a `segment_contents: full` segment's trial / savings line reads off the track it sits on (as Android + console).
final class SegmentOfferColoursTests: XCTestCase {
    private func data(_ extra: String = "") throws -> PaywallSectionData? {
        let json = #"{ "plan_display_style": "segmented_toggle" \#(extra) }"#
        return try JSONDecoder().decode(PaywallSectionData.self, from: Data(json.utf8))
    }
    private let page = "#FFFFFF", accent = "#A5B4FC"
    private var track: String { PaywallTextDefaults.composite(PaywallTextDefaults.readableHex(on: page), over: page, alpha: 0.08)! }

    func testUnauthoredSavingsReadsAtAAOnTheTrack() throws {
        let o = PaywallSegmentContents.offer(try data(), accentHex: accent, pageBackgroundHex: page)
        XCTAssertGreaterThanOrEqual(PaywallTextDefaults.contrastRatio(o.savings, track) ?? 0, 4.5, o.savings)
    }

    func testUnauthoredTrialOnALightAccentReadsAtAA() throws {
        let o = PaywallSegmentContents.offer(try data(), accentHex: accent, pageBackgroundHex: page)
        XCTAssertGreaterThanOrEqual(PaywallTextDefaults.contrastRatio(o.trial, track) ?? 0, 4.5, o.trial)
    }

    func testAuthoredColoursWin() throws {
        let o = PaywallSegmentContents.offer(try data(##", "savings_text_color": "#FF00FF", "trial_text_color": "#00FFFF""##), accentHex: accent, pageBackgroundHex: page)
        XCTAssertEqual([o.savings, o.trial], ["#FF00FF", "#00FFFF"])
    }

    func testControlWithoutTheTileTheShippedDefaultFails() {
        let noTile = PlanOfferColours.resolve(trialTextColor: nil, savingsTextColor: nil, accent: accent)
        XCTAssertLessThan(PaywallTextDefaults.contrastRatio(noTile.savings, track) ?? 99, 4.5)
    }
}
