import XCTest
@testable import AppDNASDK

/// `resolve_paywall_cta_label_weight` (fixture `dto_parsing/paywall_cta_label_weight_default`): each case is a `cta`
/// section config; the result is the CSS weight the CTA label draws with (unset 700, as the console; owner 13 Dec).
/// Decodes a real `PaywallConfig`, reads the section's `cta_font_weight` and resolves it through the renderer's own
/// `paywallFontWeightValue(_:default: paywallCTADefaultWeight)`.
extension SharedFixtureTests {
    func runPaywallCtaLabelWeight(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_cta_label_weight needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            let config = (obj["config"]?.foundation as? [String: Any]) ?? [:]
            let paywall: [String: Any] = [
                "id": "pw_cta_weight",
                "layout": ["type": "stack", "sections": [["id": "c", "type": "cta", "config": config]]],
            ]
            guard let data = try? JSONSerialization.data(withJSONObject: paywall),
                  let decoded = try? JSONDecoder().decode(PaywallConfig.self, from: data),
                  let section = decoded.sections.first(where: { $0.type == "cta" }) else {
                XCTFail("[\(f.id)] case \(name): the cta section did not decode")
                return NSNull()
            }
            return paywallFontWeightValue(section.data?.ctaFontWeight, default: paywallCTADefaultWeight)
        }
    }
}
