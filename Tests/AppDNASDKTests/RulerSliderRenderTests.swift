import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2433 — OPERATES the real `input_slider` with `field_config.slider_style: "ruler"` inside `ContentBlockRendererView`
 (`HostedStep`): it draws the large value, and VoiceOver's adjust action on the ruler moves the value one step and
 stores it at `field_id`. The drag arithmetic itself is pinned by the shared fixture `dto_parsing/ruler_slider_model`.
 CONTROL: the same block without the style draws the ordinary "70 kg" value label and no large value.
*/
@MainActor
final class RulerSliderRenderTests: XCTestCase {
    private final class Store { var values: [String: Any] = [:] }

    private func host(style: String?) throws -> (HostedStep, Store) {
        let ss = style.map { #", "slider_style": "\#($0)""# } ?? ""
        let json = #"[{ "id": "w", "type": "input_slider", "field_id": "weight", "field_label": "Your weight", "unit": " kg", "field_config": { "min_value": 30, "max_value": 200, "step": 1, "default_value": 70\#(ss) } }]"#
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
        let store = Store()
        let binding = Binding<[String: Any]>(get: { store.values }, set: { store.values = $0 })
        let hosted = HostedStep(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: binding)
            .padding(16))
        hosted.spin(0.5)
        return (hosted, store)
    }

    func testTheRulerDrawsTheLargeValueAndAdjustingStoresIt() throws {
        let (h, store) = try host(style: "ruler"); defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "70") }, "no large value; labels: \(h.labels())")
        let big = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "70" }?.accessibilityFrame)
        XCTAssertGreaterThan(big.height, 40, "a 44pt value: \(big)")
        XCTAssertEqual(store.values["weight"] as? Double, 70)

        let track = try XCTUnwrap(h.elements().first { $0.accessibilityTraits.contains(.adjustable) }, "no adjustable ruler; labels: \(h.labels())")
        track.accessibilityIncrement(); h.spin(0.2)
        track.accessibilityIncrement(); h.spin(0.2)
        XCTAssertEqual(store.values["weight"] as? Double, 72, "stored: \(store.values)")
        XCTAssertTrue(h.wait(2) { h.has(label: "72") }, "the large value follows: \(h.labels())")
        track.accessibilityDecrement(); h.spin(0.2)
        XCTAssertEqual(store.values["weight"] as? Double, 71)
    }

    func testControlWithoutTheStyleTheOrdinaryTrackDraws() throws {
        let (h, _) = try host(style: nil); defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "70 kg") }, "labels: \(h.labels())")
        XCTAssertFalse(h.has(label: "70"), "no large ruler value without the style")
    }
}
