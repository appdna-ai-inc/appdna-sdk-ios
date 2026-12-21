// SharedFixtureDrivers+DarkPage.swift
//
// resolve_dark_page  REAL: a self-painted page in dark appearance.
//   paywall:         `PaywallConfig.decodeWithDarkVariant` (what RemoteConfigManager decodes with, now merging
//                    `layout.dark` over `layout`) → `resolved(for:)` (what `PaywallAppearanceResolved` hands the
//                    renderer) → the page background the renderer paints (`background ?? layout.background`), the
//                    CTA style and each section's decoded colour fields.
//   onboarding_flow: `OnboardingFlowConfig.decodeWithDarkVariant` (every decode site in RemoteConfigManager) →
//                    `resolved(for:)` (what `OnboardingAppearanceResolved` hands `OnboardingFlowHost`) → the first
//                    step's decoded background (a step's own, else the flow's), the progress colours and the decoded
//                    block colour fields.
//
// © 2026 AppDNA AI, Inc.

import Foundation
import SwiftUI
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    func runResolveDarkPage(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_dark_page needs action.cases")
            return
        }
        let sanitize: ([String: Any]) throws -> Data = { try JSONSerialization.data(withJSONObject: $0) }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            let reads = (obj["read"]?.arrayValue ?? []).compactMap { $0.stringValue }
            guard let doc = obj["config"]?.foundation as? [String: Any] else {
                XCTFail("[\(f.id)] case \(name): no config")
                return NSNull()
            }
            switch obj["surface"]?.stringValue {
            case "paywall":
                guard let config = try? PaywallConfig.decodeWithDarkVariant(doc, sanitize: sanitize, decoder: JSONDecoder()) else {
                    XCTFail("[\(f.id)] case \(name): the paywall did not decode")
                    return NSNull()
                }
                func read(_ p: PaywallConfig, _ key: String) -> Any {
                    if key == "page_background" {
                        let bg = p.background ?? p.layout?.background
                        return SharedFixtureTests.orNull(bg?.color.flatMap { $0.isEmpty ? nil : $0 } ?? bg?.value)
                    }
                    let parts = key.split(separator: ".", maxSplits: 1).map(String.init)
                    guard parts.count == 2 else { return NSNull() }
                    // System page in dark: the first root plan's own colour.
                    if parts[0] == "plan0" {
                        switch parts[1] {
                        case "price_color": return SharedFixtureTests.orNull(p.plans?.first?.price_color)
                        default: return NSNull()
                        }
                    }
                    if parts[0] == "root" {
                        switch parts[1] {
                        case "bg_color": return SharedFixtureTests.orNull(p.cta?.styleObj?.bg_color ?? p.cta?.bg_color)
                        case "text_color": return SharedFixtureTests.orNull(p.cta?.styleObj?.text_color ?? p.cta?.text_color)
                        default: return NSNull()
                        }
                    }
                    guard let section = p.sections.first(where: { ($0.id ?? $0.type) == parts[0] }), let d = section.data else { return NSNull() }
                    switch parts[1] {
                    case "title_style.color": return SharedFixtureTests.orNull(d.title_style?.color)
                    case "subtitle_style.color": return SharedFixtureTests.orNull(d.subtitle_style?.color)
                    case "style.title.color": return SharedFixtureTests.orNull(section.style?.elements?["title"]?.textStyle?.color)
                    case "cta_bg_color": return SharedFixtureTests.orNull(d.ctaBgColor)
                    case "cta_text_color": return SharedFixtureTests.orNull(d.ctaTextColor)
                    case "item_subtitle_color": return SharedFixtureTests.orNull(d.itemSubtitleColor)
                    case "icon_color": return SharedFixtureTests.orNull(d.iconColor)
                    case "text_color": return SharedFixtureTests.orNull(d.textColor)
                    case "selected_text_color": return SharedFixtureTests.orNull(d.selectedTextColor)
                    default:
                        XCTFail("[\(f.id)] case \(name): the driver cannot read \(key)")
                        return NSNull()
                    }
                }
                func all(_ scheme: ColorScheme) -> [String: Any] {
                    let p = config.resolved(for: scheme)
                    return Dictionary(uniqueKeysWithValues: reads.map { ($0, read(p, $0)) })
                }
                return ["light": all(.light), "dark": all(.dark)] as [String: Any]
            case "onboarding_flow":
                guard let flow = try? OnboardingFlowConfig.decodeWithDarkVariant(doc, sanitize: sanitize, decoder: JSONDecoder()) else {
                    XCTFail("[\(f.id)] case \(name): the flow did not decode")
                    return NSNull()
                }
                func read(_ p: OnboardingFlowConfig, _ dark: Bool, _ key: String) -> Any {
                    switch key {
                    case "step_background": return SharedFixtureTests.orNull(p.steps.first?.config.background?.color)
                    case "progress_color": return SharedFixtureTests.orNull(p.settings.progressColors(dark: dark).fill)
                    case "progress_track_color": return SharedFixtureTests.orNull(p.settings.progressColors(dark: dark).track)
                    default: break
                    }
                    let parts = key.split(separator: ".").map(String.init)
                    guard parts.count >= 2,
                          let block = (p.steps.first?.config.content_blocks ?? []).first(where: { $0.id == parts[0] }) else { return NSNull() }
                    switch parts.dropFirst().joined(separator: ".") {
                    case "style.color": return SharedFixtureTests.orNull(block.style?.color)
                    case "block_style.background_color": return SharedFixtureTests.orNull(block.block_style?.background_color)
                    // a button block's own fill, label and radius (the design system's button targets)
                    case "bg_color": return SharedFixtureTests.orNull(block.bg_color)
                    case "text_color": return SharedFixtureTests.orNull(block.text_color)
                    case "button_corner_radius": return SharedFixtureTests.orNull(block.button_corner_radius.map { Int($0) })
                    case let path where parts.count == 4 && parts[1] == "children":
                        // a multi-buttons child button's own fill and label
                        guard let i = Int(parts[2]), let kids = block.children ?? block.stack_children, i < kids.count else { return NSNull() }
                        if parts[3] == "bg_color" { return SharedFixtureTests.orNull(kids[i].bg_color) }
                        if parts[3] == "text_color" { return SharedFixtureTests.orNull(kids[i].text_color) }
                        XCTFail("[\(f.id)] case \(name): the driver cannot read \(path)")
                        return NSNull()
                    case let path where parts.count == 4 && parts[1] == "field_options":
                        guard let i = Int(parts[2]), let options = block.field_options, i < options.count else { return NSNull() }
                        if parts[3] == "bg_color" { return SharedFixtureTests.orNull(options[i].bg_color) }
                        XCTFail("[\(f.id)] case \(name): the driver cannot read \(path)")
                        return NSNull()
                    default:
                        XCTFail("[\(f.id)] case \(name): the driver cannot read \(key)")
                        return NSNull()
                    }
                }
                func all(_ scheme: ColorScheme) -> [String: Any] {
                    let p = flow.resolved(for: scheme)
                    return Dictionary(uniqueKeysWithValues: reads.map { ($0, read(p, scheme == .dark, $0)) })
                }
                return ["light": all(.light), "dark": all(.dark)] as [String: Any]
            default:
                XCTFail("[\(f.id)] case \(name): unknown surface")
                return NSNull()
            }
        }
    }
}
