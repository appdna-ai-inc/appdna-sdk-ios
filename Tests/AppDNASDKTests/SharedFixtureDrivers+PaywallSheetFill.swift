import XCTest
@testable import AppDNASDK

/// `resolve_paywall_sheet_fill` (fixture `dto_parsing/paywall_sheet_fill`): each case is a paywall's `background` and
/// `layout.background`; the result is the hex a bottom-sheet / card paywall fills its sheet with. Decodes a REAL
/// `PaywallConfig` and resolves it through `PaywallSheetFill.hex(for:)`, the call `PaywallManager` presents with.
extension SharedFixtureTests {
    func runPaywallSheetFill(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_sheet_fill needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = (c.foundation as? [String: Any]) ?? [:]
            let name = obj["name"] as? String ?? "?"
            var layout: [String: Any] = ["type": "stack", "presentation": ["style": "bottom_sheet"], "sections": [] as [Any]]
            if let lb = obj["layout_background"] { layout["background"] = lb }
            var paywall: [String: Any] = ["id": "pw_sheet_fill", "layout": layout]
            if let b = obj["background"] { paywall["background"] = b }
            guard let data = try? JSONSerialization.data(withJSONObject: paywall),
                  let decoded = try? JSONDecoder().decode(PaywallConfig.self, from: data) else {
                XCTFail("[\(f.id)] case \(name): the paywall did not decode")
                return NSNull()
            }
            return PaywallSheetFill.hex(for: decoded)
        }
    }
}
