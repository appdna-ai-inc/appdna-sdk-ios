// SharedFixtureDrivers+DarkVariant.swift
//
// resolve_dark_variant  REAL: the dark appearance of a paywall and of an onboarding flow.
//   paywall:         `PaywallConfig.decodeWithDarkVariant` (what RemoteConfigManager decodes with) →
//                    `resolved(for: .light / .dark)` (what `PaywallAppearanceResolved` hands `PaywallRenderer`) →
//                    the button and plan-card colours, each CTA's style object read before its flat field.
//   onboarding_flow: `OnboardingSettings` decoding → `progressColors(dark:)` (what the progress bar draws).
//
// © 2026 AppDNA AI, Inc.

import Foundation
import SwiftUI
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    func runResolveDarkVariant(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_dark_variant needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            switch obj["surface"]?.stringValue {
            case "paywall":
                guard let doc = obj["config"]?.foundation as? [String: Any],
                      let config = try? PaywallConfig.decodeWithDarkVariant(
                        doc, sanitize: { try JSONSerialization.data(withJSONObject: $0) }, decoder: JSONDecoder()) else {
                    XCTFail("[\(f.id)] case \(name): the paywall did not decode")
                    return NSNull()
                }
                func colours(_ p: PaywallConfig) -> [String: Any] {
                    var out: [String: Any] = [:]
                    func put(_ key: String, _ value: String?) { if let value, !value.isEmpty { out[key] = value } }
                    put("root.bg_color", p.cta?.styleObj?.bg_color ?? p.cta?.bg_color)
                    put("root.text_color", p.cta?.styleObj?.text_color ?? p.cta?.text_color)
                    for s in p.sections {
                        let id = s.id ?? s.type
                        put("\(id).cta_bg_color", s.data?.ctaBgColor)
                        put("\(id).cta_text_color", s.data?.ctaTextColor)
                        put("\(id).cta.bg_color", s.data?.cta?.styleObj?.bg_color ?? s.data?.cta?.bg_color)
                        put("\(id).cta.text_color", s.data?.cta?.styleObj?.text_color ?? s.data?.cta?.text_color)
                        put("\(id).selected_border_color", s.data?.selectedBorderColor)
                        put("\(id).unselected_border_color", s.data?.unselectedBorderColor)
                    }
                    return out
                }
                return ["light": colours(config.resolved(for: .light)), "dark": colours(config.resolved(for: .dark))] as [String: Any]
            case "onboarding_flow":
                guard let settings = obj["settings"]?.foundation as? [String: Any],
                      let data = try? JSONSerialization.data(withJSONObject: settings),
                      let decoded = try? JSONDecoder().decode(OnboardingSettings.self, from: data) else {
                    XCTFail("[\(f.id)] case \(name): the flow settings did not decode")
                    return NSNull()
                }
                func colours(_ dark: Bool) -> [String: Any] {
                    let c = decoded.progressColors(dark: dark)
                    return ["progress_color": SharedFixtureTests.orNull(c.fill), "progress_track_color": SharedFixtureTests.orNull(c.track)]
                }
                return ["light": colours(false), "dark": colours(true)] as [String: Any]
            default:
                XCTFail("[\(f.id)] case \(name): unknown surface")
                return NSNull()
            }
        }
    }
}
