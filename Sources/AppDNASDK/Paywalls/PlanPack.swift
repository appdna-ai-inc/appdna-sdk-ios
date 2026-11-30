import Foundation

/// #2431 — a paywall plan that is a PACK (a consumable or add-on: "15 boosts"), not a subscription.
///
/// Mirrors the console's `plan-pack.ts` and Android `PlanPack.kt`; pinned on all three by the shared fixture
/// `billing/plan_pack_per_unit`.
///
/// 1. `quantity` (a whole number >= 1) turns on the quantity-led look in `PlanCard`.
/// 2. The PER-UNIT price is derived from the price the paywall DRAWS, in that price's own currency and spelling: the
///    store's numeric amount (or the drawn string's own number) over `quantity`, written back into the drawn string
///    with its decimal mark, grouping and fraction digits ("4,49 €" / 3 → "1,50 €"). An authored
///    `per_unit_price_display` is used ONLY when the drawn price is itself authored: a store price beside an authored
///    per-unit figure would mix two currencies. Nothing for quantity 1.
/// 3. A CTA text may carry `{price}` (single braces; `{{price}}` is a different, older variable and is left alone),
///    filled with the selected plan's drawn price.
enum PlanPack {
    static let defaultPerUnitFormat = "{price} each"
    private static let tokenRegex = try? NSRegularExpression(pattern: #"(?<!\{)\{price\}(?!\})"#)
    private static let numberRegex = try? NSRegularExpression(pattern: "\\d(?:[\\d.,'\u{00A0}\u{202F} ]*\\d)?")

    static func quantity(_ raw: Double?) -> Int? {
        guard let raw, raw.isFinite, raw >= 1, raw.rounded() == raw, raw <= 1_000_000 else { return nil }
        return Int(raw)
    }

    static func hasToken(_ text: String?) -> Bool {
        guard let text, let re = tokenRegex else { return false }
        return re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func replaceToken(_ text: String, with value: String) -> String {
        guard let re = tokenRegex else { return text }
        return re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text),
                                           withTemplate: NSRegularExpression.escapedTemplate(for: value))
    }

    struct NumberShape { let range: Range<String.Index>; let decimal: Character?; let group: Character?; let fraction: Int; let value: Double }

    /// Where the number sits in a price string and how it is written (the same reading as `PlanSavings.parseAmount`).
    static func shape(_ text: String) -> NumberShape? {
        guard let re = numberRegex,
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range, in: text) else { return nil }
        let raw = String(text[r])
        let spaceChars: [Character] = ["'", "\u{00A0}", "\u{202F}", " "]
        let t = raw.filter { !spaceChars.contains($0) }
        let lastDot = t.lastIndex(of: "."), lastComma = t.lastIndex(of: ",")
        var decimal: Character? = nil, group: Character? = nil
        if let d = lastDot, let c = lastComma {
            decimal = d > c ? "." : ","
            group = decimal == "." ? "," : "."
        } else if let idx = lastDot ?? lastComma {
            let sep = t[idx]
            let count = t.filter { $0 == sep }.count
            let after = t.distance(from: idx, to: t.endIndex) - 1
            if count == 1 && after != 3 { decimal = sep } else { group = sep }
        }
        if group == nil, let sg = raw.first(where: { spaceChars.contains($0) }) { group = sg }
        var numeric = t
        var fraction = 0
        if let dec = decimal, let di = numeric.lastIndex(of: dec) {
            fraction = numeric.distance(from: di, to: numeric.endIndex) - 1
            let intPart = String(numeric[..<di]).filter { $0 != "." && $0 != "," }
            numeric = intPart + "." + String(numeric[numeric.index(after: di)...])
        } else {
            numeric = numeric.filter { $0 != "." && $0 != "," }
        }
        guard let value = Double(numeric) else { return nil }
        return NumberShape(range: r, decimal: decimal, group: group, fraction: fraction, value: value)
    }

    private static func writeLike(_ s: NumberShape, _ value: Double) -> String {
        let factor = pow(10.0, Double(s.fraction))
        let rounded = (value * factor + 1e-9).rounded() / factor
        let fixed = String(format: "%.\(s.fraction)f", rounded)
        let parts = fixed.split(separator: ".", omittingEmptySubsequences: false)
        var intPart = String(parts[0])
        if let g = s.group, intPart.count > 3 {
            var out = ""
            for (i, ch) in intPart.reversed().enumerated() {
                if i > 0 && i % 3 == 0 { out.append(g) }
                out.append(ch)
            }
            intPart = String(out.reversed())
        }
        if parts.count > 1 { return intPart + String(s.decimal ?? ".") + parts[1] }
        return intPart
    }

    /// The drawn price over `quantity`, in the drawn price's own currency and spelling. nil when unreadable.
    static func deriveUnitPrice(_ priceShown: String, amount: Double?, quantity: Int) -> String? {
        guard quantity > 0, let s = shape(priceShown) else { return nil }
        let total = (amount.map { $0.isFinite && $0 > 0 } ?? false) ? amount! : s.value
        guard total > 0 else { return nil }
        return priceShown.replacingCharacters(in: s.range, with: writeLike(s, total / Double(quantity)))
    }

    /// The per-unit price to draw, or nil to draw nothing.
    static func perUnitPrice(priceShown: String, priceSource: String, storeAmount: Double?, quantity: Int?, authored: String?) -> String? {
        let a = authored?.trimmingCharacters(in: .whitespacesAndNewlines)
        if priceSource == StorePriceSubstitution.Source.store.rawValue {
            guard let q = quantity, q >= 2 else { return nil }
            return deriveUnitPrice(priceShown, amount: storeAmount, quantity: q)
        }
        if let a, !a.isEmpty { return a }
        guard let q = quantity, q >= 2 else { return nil }
        return deriveUnitPrice(priceShown, amount: nil, quantity: q)
    }

    /// `format` with `{price}` filled (default "{price} each"); a format without the token follows the price.
    static func perUnitLine(_ perUnit: String?, format: String?) -> String? {
        guard let perUnit else { return nil }
        let f = format?.trimmingCharacters(in: .whitespacesAndNewlines)
        let fmt = (f?.isEmpty ?? true) ? defaultPerUnitFormat : f!
        return hasToken(fmt) ? replaceToken(fmt, with: perUnit) : "\(perUnit) \(fmt)"
    }

    /// A CTA text with `{price}` filled by the selected plan's drawn price; with no price the token and its spacing go.
    static func fillCtaPrice(_ text: String, price: String?) -> String {
        guard hasToken(text) else { return text }
        if let p = price?.trimmingCharacters(in: .whitespaces), !p.isEmpty { return replaceToken(text, with: p) }
        var out = replaceToken(text, with: "")
        out = out.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        out = out.replacingOccurrences(of: #"\s+([,.!?])"#, with: "$1", options: .regularExpression)
        out = out.replacingOccurrences(of: #"(?i)\s*(for|—|-|·)\s*$"#, with: "", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespaces)
    }
}
