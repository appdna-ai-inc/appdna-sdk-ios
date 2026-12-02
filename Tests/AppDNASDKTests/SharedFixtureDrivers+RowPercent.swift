import XCTest
@testable import AppDNASDK

/// #2750 — `resolve_row_percent_widths`: the REAL `rowPercentContainer` a row hands its percentage children.
extension SharedFixtureTests {
    func runRowPercentWidths(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_row_percent_widths needs action.cases")
            return
        }
        func fmt(_ d: Double) -> String {
            let r = (d * 10).rounded() / 10
            return r.rounded() == r ? String(Int(r)) : String(r)
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue ?? [:]
            let inner = CGFloat(o["inner"]?.doubleValue ?? 0)
            let reserved = CGFloat(o["reserved"]?.doubleValue ?? 0)
            let fractions = (o["fractions"]?.arrayValue ?? []).map { CGFloat($0.doubleValue ?? 0) }
            let container = rowPercentContainer(inner: inner, reserved: reserved, fractionSum: fractions.reduce(0, +))
            return fractions.map { fmt(Double($0 * container)) }
        }
    }
}
