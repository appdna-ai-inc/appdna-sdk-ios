import XCTest
@testable import AppDNASDK

/*
 The plans layout a section draws (#2844) and the single_hero hero (#2887), through the resolvers the renderer calls:
 with a more-plans label a single_hero section draws every plan as the list (`vertical_stack`), trimmed and any case; any
 other layout is drawn as authored; the hero is the default plan, else the first. Pinned for all platforms by the shared
 fixture `paywall_more_plans`. Synthetic content only.
*/
final class MorePlansShownStyleTests: XCTestCase {
    func testSingleHeroBehindALinkIsTheList() {
        XCTAssertEqual(PaywallMorePlans.shownStyle("single_hero", label: "Show other plans"), "vertical_stack")
        XCTAssertEqual(PaywallMorePlans.shownStyle(" Single_Hero ", label: "Show other plans"), "vertical_stack")
    }
    func testControlsOtherLayoutsAndNoLabelAreDrawnAsAuthored() {
        XCTAssertEqual(PaywallMorePlans.shownStyle("single_hero", label: nil), "single_hero")
        XCTAssertEqual(PaywallMorePlans.shownStyle("carousel_cards", label: "Show other plans"), "carousel_cards")
    }
    func testTheHeroIsTheDefaultElseTheFirst() {
        XCTAssertEqual(PaywallSingleHero.heroIndex([false, true, false]), 1)
        XCTAssertEqual(PaywallSingleHero.heroIndex([false, false]), 0)
        XCTAssertEqual(PaywallSingleHero.heroIndex([]), 0)
    }
}
