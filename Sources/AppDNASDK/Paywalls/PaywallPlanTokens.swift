import Foundation

/// Plan-bound paywall text: `{{plan.*}}` tokens filled from the SELECTED plan.
///
/// A header subtitle, CTA, CTA subline, consent line or legal text can name the plan about to be bought
/// ("First 14 days free, then {{plan.price}} ({{plan.price_per_month}}/month)") and changes with the selection.
/// The renderer's `loc` fills these BEFORE the template engine runs, because the engine would read an unknown
/// `plan` namespace as remote config and print nothing.
///
/// Tokens: `name`, `price`, `period`, `price_per_month`, `price_per_week`, `trial_days`.
/// 1. Text without a plan token is returned untouched.
/// 2. The months a price covers are read as `PlanSavings` reads them; the per-period figure is written in the drawn
///    price's own spelling, keeping only the currency beside the number.
/// 3. A value that cannot be known fills empty; a bracket group holding it goes whole; doubled spacing collapses.
/// 4. Unknown `{{plan.x}}` names are left as written.
///
/// Mirrors Android `PaywallPlanTokens.kt` and the console's `plan-tokens.ts`; pinned on all three by the shared
/// fixture `dto_parsing/paywall_plan_text_tokens`.
enum PaywallPlanTokens {
    private static let tokenRegex = try? NSRegularExpression(
        pattern: #"\{\{\s*plan\.(name|price|period|price_per_month|price_per_week|trial_days)\s*\}\}"#)
    private static let currencyAfter = try? NSRegularExpression(pattern: #"^\s?(?:\p{Sc}|[A-Z]{2,3}\b|kr\.?|zł|Kč|Ft)"#)
    private static let missing = "\u{E000}"

    static func hasToken(_ text: String?) -> Bool {
        guard let text, text.contains("{{"), let re = tokenRegex else { return false }
        return re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// The months the plan's drawn price covers, or nil.
    static func months(_ p: PaywallPlan) -> Double? {
        let store = p.priceSource == StorePriceSubstitution.Source.store.rawValue
        let authored = p.price_display ?? p.price
        let words = PlanSavings.months(words: [p.period, p.label ?? p.name, authored, p.productId])
        return store ? (PlanSavings.months(iso: p.resolvedStorePeriod) ?? words)
            : (PlanSavings.months(priceUnit: authored) ?? words ?? PlanSavings.months(iso: p.resolvedStorePeriod))
    }

    /// The drawn price over `divisor`, in its own spelling with only the currency kept. nil when unreadable.
    static func divide(_ priceShown: String, amount: Double?, by divisor: Double) -> String? {
        guard divisor > 0, let s = PlanPack.shape(priceShown) else { return nil }
        let total = (amount.map { $0.isFinite && $0 > 0 } ?? false) ? amount! : s.value
        guard total > 0 else { return nil }
        let rest = String(priceShown[s.range.upperBound...])
        var keep = ""
        if let re = currencyAfter, let m = re.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
           let r = Range(m.range, in: rest) {
            keep = String(rest[r])
        }
        let out = String(priceShown[..<s.range.lowerBound]) + PlanPack.writeLike(s, total / divisor) + keep
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// Days in an ISO trial (`P7D`, `P1W`); nil for months or years, which are not a fixed number of days.
    static func trialDays(iso: String?) -> Int? {
        guard let iso = iso?.trimmingCharacters(in: .whitespaces).uppercased(), iso.hasPrefix("P"),
              let unit = iso.last, unit == "D" || unit == "W",
              let n = Int(iso.dropFirst().dropLast()), n > 0 else { return nil }
        return unit == "W" ? n * 7 : n
    }

    /// The value one token fills with, or nil when it cannot be known.
    static func value(_ token: String, plan: PaywallPlan?) -> String? {
        guard let p = plan else { return nil }
        func nonBlank(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
            return t
        }
        switch token {
        case "name": return nonBlank(p.displayName)
        case "price": return nonBlank(p.displayPrice)
        case "period": return nonBlank(p.displayPeriod)
        case "price_per_month", "price_per_week":
            guard let m = months(p), m > 0 else { return nil }
            let store = p.priceSource == StorePriceSubstitution.Source.store.rawValue
            let amount = store ? p.resolvedStoreAmount : PlanSavings.parseAmount(p.price_display ?? p.price)
            return divide(p.displayPrice, amount: amount, by: token == "price_per_month" ? m : m * (52.0 / 12.0))
        case "trial_days":
            if let d = p.trial?.duration_days, d > 0 { return String(d) }
            return trialDays(iso: p.resolvedStoreTrial).map(String.init)
        default: return nil
        }
    }

    /// `text` with every plan token filled from `plan`; untouched when it carries none.
    static func fill(_ text: String, plan: PaywallPlan?) -> String {
        guard hasToken(text), let re = tokenRegex else { return text }
        let ns = text as NSString
        var out = ""
        var cursor = 0
        var anyMissing = false
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            let name = ns.substring(with: m.range(at: 1))
            if let v = value(name, plan: plan) {
                out += v
            } else {
                out += missing
                anyMissing = true
            }
            cursor = m.range.location + m.range.length
        }
        out += ns.substring(from: cursor)
        guard anyMissing else { return out }
        out = out.replacingOccurrences(of: "\\s*\\([^()\u{E000}]*\u{E000}[^()]*\\)", with: "", options: .regularExpression)
        out = out.replacingOccurrences(of: missing, with: "")
        out = out.replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
        out = out.replacingOccurrences(of: "\\s+([,.!?;:])", with: "$1", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
