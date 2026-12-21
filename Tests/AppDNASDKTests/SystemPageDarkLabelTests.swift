// SystemPageDarkLabelTests.swift
//
// The system-page rule in dark: a button fill it moves to the dark ink gets a label that reads on it, authored or not.
// An unset label is drawn in the renderer's default white, so the label drawn is `text_color ?? "#FFFFFF"`.
// Synthetic content only. The shared fixture `dto_parsing/system_page_dark_button_label` drives the same rule through
// the real decoders.
//
// © 2026 AppDNA AI, Inc.

import XCTest
@testable import AppDNASDK

final class SystemPageDarkLabelTests: XCTestCase {
    private func dark(_ o: Any?) -> [String: Any] { ((o as? [String: Any])?["dark"] as? [String: Any]) ?? [:] }
    private func drawn(_ o: [String: Any], _ label: String = "text_color") -> String {
        (dark(o)[label] as? String) ?? (o[label] as? String) ?? "#FFFFFF"
    }
    private func fill(_ o: [String: Any], _ key: String = "bg_color") -> String { (dark(o)[key] as? String) ?? (o[key] as? String) ?? "" }

    func testBlackPaywallCtaAndCtaSectionWithoutLabelGetReadableLabel() {
        let doc: [String: Any] = [
            "cta": ["text": "Go", "style": ["bg_color": "#000000"]],
            "layout": ["type": "stack", "sections": [["id": "c", "type": "cta", "config": ["cta_bg_color": "#0A0A0A"]]]],
        ]
        let out = SystemPageDark.paywall(doc)
        let style = (out["cta"] as! [String: Any])["style"] as! [String: Any]
        XCTAssertEqual(fill(style), "#F5F5F7")
        XCTAssertGreaterThanOrEqual(MessageDarkDefault.contrast(drawn(style), fill(style)), 3)
        let cfg = (((out["layout"] as! [String: Any])["sections"] as! [Any])[0] as! [String: Any])["config"] as! [String: Any]
        XCTAssertGreaterThanOrEqual(MessageDarkDefault.contrast(drawn(cfg, "cta_text_color"), fill(cfg, "cta_bg_color")), 3)
        XCTAssertNil(style["text_color"], "light is unchanged")
    }

    func testOnboardingButtonsTypographyLabelAndMultiButtonChildReadOutlineGetsNoLabel() {
        let blocks: [[String: Any]] = [
            ["id": "a", "type": "button", "bg_color": "#000000"],
            ["id": "b", "type": "button", "bg_color": "#000000", "style": ["color": "#FFFFFF"]],
            ["id": "m", "type": "multi_buttons", "children": [["id": "c", "type": "button", "bg_color": "#000000"]]],
            ["id": "o", "type": "button", "variant": "outline", "bg_color": "#000000"],
        ]
        let flow: [String: Any] = ["settings": [String: Any](), "steps": [["id": "s", "type": "custom", "layout": ["content_blocks": blocks]]]]
        let out = SystemPageDark.flow(flow)
        let walked = (((out["steps"] as! [Any])[0] as! [String: Any])["layout"] as! [String: Any])["content_blocks"] as! [[String: Any]]
        let child = (walked[2]["children"] as! [[String: Any]])[0]
        for x in [walked[0], walked[1], child] {
            XCTAssertGreaterThanOrEqual(MessageDarkDefault.contrast(drawn(x), fill(x)), 3, "\(x["id"] ?? "?")")
        }
        XCTAssertEqual(dark(walked[3]) as? [String: String], ["bg_color": "#F5F5F7"])
    }

    func testAuthorDarkLabelWinsAndReadableFillLeftAlone() {
        let doc: [String: Any] = ["cta": ["style": ["bg_color": "#000000", "dark": ["text_color": "#222222"]]]]
        let style = (SystemPageDark.paywall(doc)["cta"] as! [String: Any])["style"]
        XCTAssertEqual(dark(style) as? [String: String], ["bg_color": "#F5F5F7", "text_color": "#222222"])
        let blue: [String: Any] = ["cta": ["style": ["bg_color": "#2F5BD3"]]]
        XCTAssertTrue(dark((SystemPageDark.paywall(blue)["cta"] as! [String: Any])["style"]).isEmpty)
    }
}
