import Foundation
import SwiftUI

/**
 How a plan row splits its price: the same on Android and in the console preview (shared fixture
 `dto_parsing/plan_price_lines`). An author writes two prices in one `price_display` with " · " between them
 ("$44.99/year · $3.75/mo"); the row draws the first large and bold and the rest small underneath.
 */
enum PlanPriceLines {
    static let separator = " · "

    static func split(_ priceDisplay: String?) -> (primary: String, secondary: String?) {
        let s = priceDisplay ?? ""
        guard let r = s.range(of: separator), r.lowerBound > s.startIndex else {
            return (s.trimmingCharacters(in: .whitespaces), nil)
        }
        let secondary = s[r.upperBound...].trimmingCharacters(in: .whitespaces)
        return (s[..<r.lowerBound].trimmingCharacters(in: .whitespaces), secondary.isEmpty ? nil : secondary)
    }
}

/**
 The colours of a plan's trial line and savings line (shared fixture `dto_parsing/plan_offer_colours`): the plans
 section's `trial_text_color` / `savings_text_color`, else the brand accent and green.
 */
enum PlanOfferColours {
    static let defaultSavings = "#22C55E"

    static func resolve(trialTextColor: String?, savingsTextColor: String?, accent: String) -> (trial: String, savings: String) {
        func pick(_ v: String?) -> String? {
            guard let t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
            return t
        }
        return (pick(trialTextColor) ?? accent, pick(savingsTextColor) ?? defaultSavings)
    }
}

/**
 The fills of a plan CARD, the same on Android (`PlanCardTile`) and in the console preview (shared fixture
 `dto_parsing/plan_card_tile`): the authored `selected_bg_color` / `unselected_bg_color`, else the brand accent (selected)
 or white (unselected) at 10% over the page. Over a flat page each default is an opaque hex; with no flat page it is the
 wash itself, written `#RRGGBB@0.1`, drawn over whatever is beneath.
 */
enum PlanCardTile {
    static let wash = 0.1
    /// What an unselected card washes the page with: white. A constant, not an authorable colour.
    static let unselectedWashHex = "#FFFFFF"

    static func fills(selectedBg: String?, unselectedBg: String?, accent: String?, page: String?) -> (selected: String, unselected: String) {
        func pick(_ v: String?) -> String? {
            guard let t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
            return t
        }
        // Only a page that is a flat colour `composite` can read; anything else draws the wash itself.
        let p = pick(page).flatMap { PaywallTextDefaults.isHexColour($0) ? $0 : nil }
        func washed(_ fg: String) -> String {
            if let p, let c = PaywallTextDefaults.composite(fg, over: p, alpha: wash) { return c }
            return "\(fg.uppercased())@\(wash)"
        }
        return (pick(selectedBg) ?? washed(pick(accent) ?? "#6366F1"), pick(unselectedBg) ?? washed(unselectedWashHex))
    }

    /// A fill as a colour: a hex, or `#RRGGBB@alpha`, the wash over whatever is beneath.
    static func color(_ fill: String) -> Color {
        let parts = fill.split(separator: "@", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return Color(hex: fill) }
        return Color(hex: parts[0]).opacity(Double(parts[1]) ?? wash)
    }
}
