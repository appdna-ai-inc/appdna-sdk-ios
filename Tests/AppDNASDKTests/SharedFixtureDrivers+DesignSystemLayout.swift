// SharedFixtureDrivers+DesignSystemLayout.swift
//
// resolve_design_system_layout  REAL (#2753): the design system's spacing and input tokens as an onboarding flow draws
// them. Settings through the `OnboardingSettings` decoder; the inset through `BlockFullBleed.stepHorizontalInset`
// (what `StepHorizontalInset` pads by); the zone gap through `OnboardingSettings.resolvedBlockSpacing`; the block
// through the `ContentBlock` decoder and `FormFieldBlockStyle.resolvedForAppearance` (what the step router hands the
// layout), its border through `textInputBorderHex` (what `FormInputTextBlock` strokes).
//
// © 2026 AppDNA AI, Inc.

import Foundation
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    func runResolveDesignSystemLayout(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_design_system_layout needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            guard let settingsJSON = obj["settings"]?.foundation as? [String: Any],
                  let sData = try? JSONSerialization.data(withJSONObject: settingsJSON),
                  let settings = try? JSONDecoder().decode(OnboardingSettings.self, from: sData),
                  let blockJSON = obj["block"]?.foundation as? [String: Any],
                  let bData = try? JSONSerialization.data(withJSONObject: blockJSON),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: bData) else {
                XCTFail("[\(f.id)] case \(name): settings or block did not decode")
                return NSNull()
            }
            let width = obj["screen_width"]?.doubleValue ?? 390
            let readId = obj["read_block_id"]?.stringValue ?? block.id
            func find(_ blocks: [ContentBlock]) -> ContentBlock? {
                for b in blocks {
                    if b.id == readId { return b }
                    if let hit = find(b.children ?? []) ?? find(b.stack_children ?? []) { return hit }
                }
                return nil
            }
            func appearance(_ dark: Bool) -> [String: Any] {
                let inset = BlockFullBleed.stepHorizontalInset(screenWidth: width, contentPadding: settings.content_padding.map(Double.init))
                guard let field = find(FormFieldBlockStyle.resolvedForAppearance([block], dark: dark)) else {
                    XCTFail("[\(f.id)] case \(name): no block \(readId)")
                    return [:]
                }
                let s = field.field_style
                let fieldOut: [String: Any] = [
                    "background_color": SharedFixtureTests.orNull(s?.background_color),
                    "border": textInputBorderHex(s, focused: false, hasError: false),
                    "focused_border": textInputBorderHex(s, focused: true, hasError: false),
                    "text_color": SharedFixtureTests.orNull(s?.text_color),
                    "placeholder_color": SharedFixtureTests.orNull(s?.placeholder_color),
                    "corner_radius": s?.corner_radius.map { $0 as Any } ?? NSNull(),
                    "border_width": s?.border_width.map { $0 as Any } ?? NSNull(),
                ]
                return [
                    "step_inset": (inset * 10).rounded() / 10,
                    "block_spacing": settings.resolvedBlockSpacing,
                    "field": fieldOut,
                ]
            }
            return ["light": appearance(false), "dark": appearance(true)] as [String: Any]
        }
    }
}
