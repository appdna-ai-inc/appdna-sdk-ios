import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2434 — DOES A CHOICE QUESTION DRAW ITS OPTIONS AS CHIPS / A GRID, AND DO THEY STILL SELECT?

 The shared fixture `dto_parsing/survey_choice_display_style` pins the decode. This is the render half: the REAL
 `SurveyContainerView`, decoded from the JSON the console publishes, hosted in a real key window, read back through
 the accessibility tree (geometry) and OPERATED (each option activated, its selected trait read back). Positions come
 from the options' labels, so this file runs against the previous renderer too, where every layout assertion fails
 (rows stack). Each test carries its control. Synthetic survey.
*/
@MainActor
final class SurveyChoiceDisplayRenderTests: XCTestCase {

    private func survey(type: String, style: String?, labels: [String], emoji: Bool = false) throws -> HostedStep {
        let faces = ["😴", "🎯", "🌿", "⚡"]
        let opts = labels.enumerated().map { i, l in
            #"{ "id": "o\#(i)", "label": "\#(l)"\#(emoji ? #", "emoji": "\#(faces[i % 4])""# : "") }"#
        }.joined(separator: ", ")
        let ds = style.map { #", "display_style": "\#($0)""# } ?? ""
        let json = """
        { "id": "s", "name": "synthetic", "survey_type": "custom",
          "questions": [ { "id": "q1", "type": "\(type)", "text": "What went well?", "required": false,
                           "choice_config": { "options": [\(opts)]\(ds) } } ],
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true,
                          "theme": { "background_color": "#FFFFFF", "text_color": "#111827", "accent_color": "#6366F1" } } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let hosted = HostedStep(SurveyContainerView(config: config, completion: { _ in })
            .environment(\.colorScheme, .light))
        hosted.spin(0.6)
        _ = hosted.wait(HostedStep.lookupTimeout) { hosted.has(label: labels[0]) }
        return hosted
    }

    private let chipLabels = ["Fast", "Friendly", "Good value", "Clean", "On time", "Easy"]
    private let gridLabels = ["Sleep", "Focus", "Calm", "Energy"]

    private func option(_ h: HostedStep, _ label: String) -> NSObject? {
        h.elements().first(where: { ($0.accessibilityLabel ?? "").hasSuffix(label) && $0.accessibilityTraits.contains(.button) })
            ?? h.elements().first(where: { ($0.accessibilityLabel ?? "").hasSuffix(label) })
    }
    private func frame(_ h: HostedStep, _ label: String) throws -> CGRect {
        try XCTUnwrap(option(h, label)?.accessibilityFrame, "no \(label); labels: \(h.labels())")
    }
    private func tap(_ h: HostedStep, _ label: String) {
        _ = option(h, label)?.accessibilityActivate()
        h.spin(0.4)
    }
    private func selected(_ h: HostedStep) -> [String] {
        h.elements().filter { $0.accessibilityTraits.contains(.selected) }.compactMap { $0.accessibilityLabel?.components(separatedBy: ", ").last }
    }

    func testChipsWrapSeveralToARowAndToggle() throws {
        let s = try survey(type: "multi_choice", style: "chips", labels: chipLabels); defer { s.close() }
        let fast = try frame(s, "Fast"), friendly = try frame(s, "Friendly"), easy = try frame(s, "Easy")
        XCTAssertEqual(fast.midY, friendly.midY, accuracy: 1, "Fast \(fast) and Friendly \(friendly) share a row")
        XCTAssertGreaterThan(friendly.minX, fast.maxX - 1, "Friendly sits right of Fast")
        XCTAssertGreaterThan(easy.minY, fast.maxY - 1, "the chips wrap: Easy \(easy) is on a later row")
        XCTAssertEqual(fast.height, 40, accuracy: 4, "a chip is 40pt tall: \(fast)")
        XCTAssertLessThan(fast.width, 200, "a chip hugs its label: \(fast)")

        // OPERATE: two chips toggle on independently; tapping one again turns it off.
        XCTAssertTrue(selected(s).isEmpty)
        tap(s, "Fast"); tap(s, "Clean")
        XCTAssertEqual(Set(selected(s)), ["Fast", "Clean"], "selected: \(selected(s))")
        tap(s, "Fast")
        XCTAssertEqual(selected(s), ["Clean"])
    }

    func testSingleChipsSelectOne() throws {
        let s = try survey(type: "single_choice", style: "chips", labels: chipLabels); defer { s.close() }
        tap(s, "Fast"); tap(s, "Easy")
        XCTAssertEqual(selected(s), ["Easy"])
    }

    func testGridIsTwoEqualColumnsAndSelects() throws {
        let s = try survey(type: "single_choice", style: "grid", labels: gridLabels, emoji: true); defer { s.close() }
        let a = try frame(s, "Sleep"), b = try frame(s, "Focus"), c = try frame(s, "Calm"), d = try frame(s, "Energy")
        XCTAssertEqual(a.midY, b.midY, accuracy: 1, "Sleep \(a) and Focus \(b) share a row")
        XCTAssertGreaterThan(c.minY, a.maxY - 1, "Calm \(c) is below Sleep \(a)")
        XCTAssertEqual(a.midX, c.midX, accuracy: 1, "same column")
        XCTAssertEqual(b.midX, d.midX, accuracy: 1, "same column")
        XCTAssertEqual(a.width, b.width, accuracy: 1, "equal columns")
        XCTAssertGreaterThanOrEqual(a.height, 95, "a grid cell is at least 96pt tall: \(a)")
        tap(s, "Calm")
        XCTAssertEqual(selected(s).count, 1)
        XCTAssertTrue(selected(s).first?.hasSuffix("Calm") ?? false, "\(selected(s))")
    }

    func testControlRowsAndUnknownStyleStack() throws {
        for style in [nil, "carousel"] as [String?] {
            let s = try survey(type: "multi_choice", style: style, labels: chipLabels); defer { s.close() }
            let fast = try frame(s, "Fast"), friendly = try frame(s, "Friendly")
            XCTAssertGreaterThan(friendly.minY, fast.maxY - 1, "[\(style ?? "rows")] rows stack: \(fast) / \(friendly)")
            XCTAssertGreaterThan(fast.width, 300, "[\(style ?? "rows")] a row is full width: \(fast)")
        }
    }
}
