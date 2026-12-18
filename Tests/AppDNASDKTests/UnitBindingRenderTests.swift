import XCTest
import SwiftUI
import Vision
@testable import AppDNASDK

/*
 OPERATES a step with a segmented unit choice and a bound number input through the real `ContentBlockRendererView`
 (`HostedStep`): activating the unit converts the number, redraws its unit and stores both. CONTROL: without the binding
 the number does not move. Twin of Android `UnitBindingRenderTest`.
*/
@MainActor
final class UnitBindingRenderTests: XCTestCase {
    private struct Screen: View {
        let blocks: [ContentBlock]
        let sink: ([String: Any]) -> Void
        @State var values: [String: Any]
        var body: some View {
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]),
                                     inputValues: Binding(get: { values }, set: { values = $0; sink($0) })).padding(16)
        }
    }
    private final class Store { var values: [String: Any] = [:] }

    private func host(_ type: String, bound: Bool = true, style: String? = "ruler", def: String = "63.5", choiceFirst: Bool = true, saved: [String: Any] = [:]) throws -> (HostedStep, Store) {
        let b = bound ? #", "unit_binding": { "field_id": "unit", "units": [ { "id": "kg", "label": "kg", "min": 30, "max": 200, "step": 0.5, "factor": 1 }, { "id": "lbs", "label": "lbs", "min": 66, "max": 441, "step": 1, "factor": 2.20462 } ] }"# : ""
        let st = style.map { #", "slider_style": "\#($0)""# } ?? ""
        let json = #"[{ "id": "u", "type": "input_segmented", "field_id": "unit", "field_options": [ { "id": "lbs", "label": "Pounds", "value": "lbs" }, { "id": "kg", "label": "Kilos", "value": "kg" } ], "field_config": { "default_value": "lbs" } }, { "id": "w", "type": "\#(type)", "field_id": "weight", "field_label": "Weight", "field_config": { "min_value": 80, "max_value": 400, "step": 1, "default_value": \#(def)\#(st)\#(b) } }]"#
        var blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
        if !choiceFirst { blocks.reverse() }
        let store = Store()
        store.values = saved
        let h = HostedStep(Screen(blocks: blocks, sink: { store.values = $0 }, values: saved))
        h.spin(0.8)
        return (h, store)
    }
    /// The text the screen draws, read back from its pixels (Vision).
    private func drawnText(_ h: HostedStep) throws -> [String] {
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852))
        let cg = try XCTUnwrap(img.cgImage)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: cg).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }
    private func weight(_ s: Store) -> Double? { UnitBinding.number(s.values["weight"]) }
    private func tap(_ h: HostedStep, _ label: String) throws {
        let el = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == label }, "no \(label): \(h.labels())")
        XCTAssertTrue(el.accessibilityActivate()); h.spin(0.5)
    }

    func testTappingTheUnitConvertsTheRulerAndStoresTheUnitShown() throws {
        let (h, s) = try host("input_slider"); defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "140") }, "labels: \(h.labels())")
        XCTAssertEqual(weight(s), 140); XCTAssertEqual(s.values["weight_unit"] as? String, "lbs")
        try tap(h, "Kilos")
        XCTAssertTrue(h.wait(2) { h.has(label: "63.5") }, "labels: \(h.labels())")
        XCTAssertEqual(weight(s), 63.5); XCTAssertEqual(s.values["weight_unit"] as? String, "kg"); XCTAssertEqual(s.values["unit"] as? String, "kg")
        try tap(h, "Pounds"); try tap(h, "Kilos")
        XCTAssertEqual(weight(s), 63.5, "there and back is the same number")
        let track = try XCTUnwrap(h.elements().first { $0.accessibilityTraits.contains(.adjustable) })
        track.accessibilityIncrement(); h.spin(0.3)
        let kg = try XCTUnwrap(weight(s)); XCTAssertGreaterThan(kg, 63.5)
        try tap(h, "Pounds")
        XCTAssertEqual(weight(s), measurementRoundHalfAway(kg * 2.20462)); XCTAssertEqual(s.values["weight_unit"] as? String, "lbs")
    }
    func testRepeatedTogglesDoNotDrift() throws {
        let (h, s) = try host("input_slider"); defer { h.close() }
        for _ in 0..<5 {
            try tap(h, "Kilos"); XCTAssertEqual(weight(s), 63.5)
            try tap(h, "Pounds"); XCTAssertEqual(weight(s), 140); XCTAssertEqual(s.values["weight_unit"] as? String, "lbs")
        }
    }
    func testAnOutOfRangeResultIsClamped() throws {
        let (h, s) = try host("input_slider", def: "500"); defer { h.close() }
        XCTAssertTrue(h.wait(4) { self.weight(s) == 441 }, "stored: \(s.values)")
        try tap(h, "Kilos"); XCTAssertEqual(weight(s), 200)
        try tap(h, "Pounds"); XCTAssertEqual(weight(s), 441)
    }
    /// The choice sets its own default while the number is starting: the start is not the user's edit, whichever block comes first.
    func testTheNumberStartsRightWhicheverBlockComesFirst() throws {
        for first in [true, false] {
            let (h, s) = try host("input_slider", choiceFirst: first); defer { h.close() }
            XCTAssertTrue(h.wait(4) { self.weight(s) == 140 }, "choiceFirst \(first) stored: \(s.values)")
            XCTAssertEqual(s.values["weight_unit"] as? String, "lbs")
            try tap(h, "Kilos"); XCTAssertEqual(weight(s), 63.5, "choiceFirst \(first)")
        }
        let (h, s) = try host("input_stepper", style: nil, choiceFirst: false); defer { h.close() }
        XCTAssertTrue(h.wait(4) { self.weight(s) == 140 }, "stepper stored: \(s.values)")
        try tap(h, "Kilos"); XCTAssertEqual(weight(s), 64)
    }
    func testASavedNumberIsReadInItsSavedUnit() throws {
        let (h, s) = try host("input_slider", saved: ["weight": 65.5, "weight_unit": "kg", "unit": "lbs"]); defer { h.close() }
        XCTAssertTrue(h.wait(4) { self.weight(s) == 144 }, "stored: \(s.values)")
        XCTAssertEqual(s.values["weight_unit"] as? String, "lbs")
    }
    func testTheStepperConverts() throws {
        let (h, s) = try host("input_stepper", style: nil); defer { h.close() }
        XCTAssertTrue(h.wait(4) { self.weight(s) == 140 }, "stored: \(s.values)")
        try tap(h, "Kilos")
        XCTAssertEqual(weight(s), 64); XCTAssertEqual(s.values["weight_unit"] as? String, "kg")
        // The harness exposes no text for a system Stepper's label, so what it DRAWS is read from the pixels.
        let drawn = try drawnText(h)
        XCTAssertTrue(drawn.contains { $0.contains("64 kg") }, "drawn: \(drawn)")
        try tap(h, "Pounds")
        // Text recognition reads a lowercase l in the system font as a capital I ("140 Ibs"); compare with that undone.
        let ocr = { (t: String) in t.replacingOccurrences(of: "I", with: "l") }
        let back = try drawnText(h)
        XCTAssertTrue(back.contains { ocr($0).contains("140 lbs") }, "drawn: \(back)")
        // CONTROL: the same step with no link draws 140 and neither unit, so the reader sees the number, not the choice.
        let (u, us) = try host("input_stepper", bound: false, style: nil, def: "140"); defer { u.close() }
        XCTAssertTrue(u.wait(4) { self.weight(us) == 140 })
        try tap(u, "Kilos")
        let plain = try drawnText(u)
        XCTAssertTrue(plain.contains { $0.contains("140") }, "drawn: \(plain)")
        XCTAssertFalse(plain.contains { $0.contains("64") || $0.contains("kg") || ocr($0).contains("lbs") }, "drawn: \(plain)")
    }
    func testTheNumberFieldConverts() throws {
        let (h, s) = try host("input_number", style: nil); defer { h.close() }
        XCTAssertTrue(h.wait(4) { self.weight(s) == 140 }, "stored: \(s.values)")
        try tap(h, "Kilos")
        XCTAssertEqual(weight(s), 63.5); XCTAssertEqual(s.values["weight_unit"] as? String, "kg")
        XCTAssertTrue(h.has(label: "kg"), "the unit beside the field: \(h.labels())")
    }
    func testControlWithoutTheBindingTheNumberDoesNotMove() throws {
        let (h, s) = try host("input_slider", bound: false, def: "140"); defer { h.close() }
        try tap(h, "Kilos")
        XCTAssertEqual(weight(s), 140); XCTAssertNil(s.values["weight_unit"]); XCTAssertEqual(s.values["unit"] as? String, "kg")
    }
}
