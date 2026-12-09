// SharedFixtureDrivers+DarkPairs.swift
//
// resolve_dark_pairs  REAL: the light/dark colour pairs a message and a survey draw.
//   in_app_message: `MessageConfig` decoding → `MessageContent.resolved(for: .light / .dark)` (what
//                   `MessageRenderer` hands every message view) → the four colours the views draw.
//   survey:         `SurveyAppearance` decoding (ThemeSet's flat-or-{light,dark} decoder) →
//                   `theme.resolved(for: .light / .dark)` (what `SurveyRenderer` draws from) → its colours.
//
// © 2026 AppDNA AI, Inc.

import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    func runResolveDarkPairs(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_dark_pairs needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            switch obj["surface"]?.stringValue {
            case "in_app_message":
                guard let content = obj["content"]?.foundation as? [String: Any],
                      // The REAL decode path: the dark blocks are prepared on the document, as RemoteConfigManager does.
                      let data = try? JSONSerialization.data(withJSONObject: MessageDarkBlocks.prepare(["name": name, "message_type": "modal", "content": content])),
                      let decoded = try? JSONDecoder().decode(MessageConfig.self, from: data),
                      let mc = decoded.content else {
                    XCTFail("[\(f.id)] case \(name): the message did not decode")
                    return NSNull()
                }
                // `read`: "<block id>.<path>" of the blocks the resolved content draws (the typed blocks, encoded back).
                let reads = obj["read"]?.arrayValue?.compactMap { $0.stringValue } ?? []
                func colours(_ m: MessageContent) -> [String: Any] {
                    var r: [String: Any] = [
                        "background_color": SharedFixtureTests.orNull(m.background_color),
                        "text_color": SharedFixtureTests.orNull(m.text_color),
                        "button_color": SharedFixtureTests.orNull(m.button_color),
                        "button_text_color": SharedFixtureTests.orNull(m.button_text_color),
                    ]
                    if !reads.isEmpty {
                        let arr = (try? JSONEncoder().encode(m.content_blocks ?? [])).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [[String: Any]] ?? []
                        for path in reads {
                            let parts = path.split(separator: ".").map(String.init)
                            var cur: Any? = arr.first { ($0["id"] as? String) == parts.first }
                            for k in parts.dropFirst() { cur = (cur as? [String: Any])?[k] }
                            r["blocks.\(path)"] = SharedFixtureTests.orNull(cur as? String)
                        }
                    }
                    return r
                }
                return ["light": colours(mc.resolved(for: .light)), "dark": colours(mc.resolved(for: .dark))] as [String: Any]
            case "survey":
                guard let appearance = obj["appearance"]?.foundation as? [String: Any],
                      let data = try? JSONSerialization.data(withJSONObject: appearance),
                      let decoded = try? JSONDecoder().decode(SurveyAppearance.self, from: data),
                      let theme = decoded.theme else {
                    XCTFail("[\(f.id)] case \(name): the survey appearance did not decode")
                    return NSNull()
                }
                func colours(_ t: SurveyTheme) -> [String: Any] {
                    [
                        "background_color": SharedFixtureTests.orNull(t.background_color),
                        "text_color": SharedFixtureTests.orNull(t.text_color),
                        "accent_color": SharedFixtureTests.orNull(t.accent_color),
                        "button_color": SharedFixtureTests.orNull(t.button_color),
                        "button_text_color": SharedFixtureTests.orNull(t.button_text_color),
                        "option_stroke_color": SharedFixtureTests.orNull(t.option_stroke_color),
                        "option_selected_color": SharedFixtureTests.orNull(t.option_selected_color),
                        "progress_track_color": SharedFixtureTests.orNull(t.progress_track_color),
                        "progress_fill_color": SharedFixtureTests.orNull(t.progress_fill_color),
                    ]
                }
                return ["light": colours(theme.resolved(for: .light)), "dark": colours(theme.resolved(for: .dark))] as [String: Any]
            default:
                XCTFail("[\(f.id)] case \(name): unknown surface")
                return NSNull()
            }
        }
    }
}
