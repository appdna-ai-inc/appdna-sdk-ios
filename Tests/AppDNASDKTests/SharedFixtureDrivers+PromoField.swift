// SharedFixtureDrivers+PromoField.swift
//
// resolve_promo_field  REAL: the paywall promo-code field's look. `PaywallConfig.decodeWithDarkVariant` (what
// RemoteConfigManager decodes with) → `resolved(for:)` (what `PaywallAppearanceResolved` hands the renderer) → the
// `promo_input` section → `PromoFieldStyle.resolve` (what `promoInputSectionView` draws).
//
// © 2026 AppDNA AI, Inc.

import Foundation
import SwiftUI
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    func runResolvePromoField(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_promo_field needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            guard let doc = obj["config"]?.foundation as? [String: Any],
                  let config = try? PaywallConfig.decodeWithDarkVariant(
                    doc, sanitize: { try JSONSerialization.data(withJSONObject: $0) }, decoder: JSONDecoder()) else {
                XCTFail("[\(f.id)] case \(name): the paywall did not decode")
                return NSNull()
            }
            func style(_ scheme: ColorScheme) -> Any {
                guard let section = config.resolved(for: scheme).sections.first(where: { $0.type == "promo_input" }) else {
                    XCTFail("[\(f.id)] case \(name): no promo_input section")
                    return NSNull()
                }
                let s = PromoFieldStyle.resolve(section.data, brandAccent: nil)
                return [
                    "fill": s.fill, "ink": s.ink,
                    "placeholder": SharedFixtureTests.orNull(s.placeholder), "border": SharedFixtureTests.orNull(s.border),
                    "border_width": Double(s.borderWidth), "radius": Double(s.radius),
                    "button_fill": s.buttonFill, "button_ink": s.buttonInk,
                    "input_font_size": SharedFixtureTests.orNull(s.inputFontSize.map(Double.init)),
                    "button_font_size": SharedFixtureTests.orNull(s.buttonFontSize.map(Double.init)),
                    "button_font_weight": SharedFixtureTests.orNull(s.buttonFontWeight),
                ] as [String: Any]
            }
            return ["light": style(.light), "dark": style(.dark)] as [String: Any]
        }
    }
}
