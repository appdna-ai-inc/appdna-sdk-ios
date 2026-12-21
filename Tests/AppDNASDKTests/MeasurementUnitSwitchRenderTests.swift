// MeasurementUnitSwitchRenderTests.swift
//
// One two-sided switch drives two measurement wheels, RENDERED through the real `ContentBlockRendererView` on one step
// answer map held by the test:
//   - the switch's answer flips to `false` -> the height wheel shows inches as feet + inches and the weight wheel
//     pounds; each wheel keeps its stored base value; flipping back returns both to cm / kg;
//   - the compound drum draws TWO highlight chips (a gap of page between them on the chip's row) where a one-column drum
//     draws one, read back as pixels;
//   - `show_value: false` removes the value echoed above the wheel (its colour leaves the frame);
//   - CONTROL: a wheel without `unit_source` keeps its own unit when the same answer flips, so a pass is the source
//     being followed, not every wheel reacting to any change.
// Synthetic data only.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
private final class AnswerStore: ObservableObject {
    @Published var values: [String: Any] = [:]
}

@MainActor
private struct StepHost: View {
    let blocks: [ContentBlock]
    @ObservedObject var store: AnswerStore
    var body: some View {
        ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: $store.values)
            .padding(16)
            .background(Color.white)
            .environment(\.colorScheme, .light)
    }
}

@MainActor
final class MeasurementUnitSwitchRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 900)

    private let heightUnits = ##"[{"id":"cm","label":"cm","min":120,"max":220,"step":1,"decimals":0,"factor":1,"offset":0},{"id":"in","label":"in","min":47,"max":87,"step":1,"decimals":0,"factor":0.393701,"offset":0,"parts":[{"label":"ft","factor":12},{"label":"in"}]}]"##
    private let weightUnits = ##"[{"id":"kg","label":"kg","min":30,"max":200,"step":1,"decimals":0,"factor":1,"offset":0},{"id":"lb","label":"lb","min":66,"max":441,"step":1,"decimals":0,"factor":2.20462,"offset":0}]"##

    private func blocks(followWeight: Bool) throws -> [ContentBlock] {
        let weightSource = followWeight ? ##","unit_source":{"field_id":"metric","on":"kg","off":"lb"}"## : ""
        let json = ##"""
        [{"id":"sw","type":"input_toggle","field_id":"metric","field_label":"Metric","field_config":{"label_off":"Imperial","default_value":true}},
         {"id":"h","type":"wheel_picker","field_id":"height","field_config":{"measurement_type":"height","measurement_style":"wheel","measurement_default":168,"unit_default":"cm","show_value":false,"units":\##(heightUnits),"unit_source":{"field_id":"metric","on":"cm","off":"in"}}},
         {"id":"w","type":"wheel_picker","field_id":"weight","field_config":{"measurement_type":"weight","measurement_style":"wheel","measurement_default":70,"unit_default":"kg","show_value":false,"units":\##(weightUnits)\##(weightSource)}}]
        """##
        return try JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
    }

    private func host(_ view: some View) -> (UIWindow, UIHostingController<AnyView>) {
        let host = UIHostingController(rootView: AnyView(view.frame(width: size.width, height: size.height)))
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        settle()
        return (window, host)
    }

    private func settle() { RunLoop.current.run(until: Date().addingTimeInterval(0.6)) }

    private func int(_ v: Any?) -> Int? { (v as? Int) ?? (v as? Double).map { Int($0) } }

    func testOneSwitchDrivesBothWheelsAndKeepsTheirValues() throws {
        let store = AnswerStore()
        let (window, _) = host(StepHost(blocks: try blocks(followWeight: true), store: store))
        defer { window.isHidden = true }
        // The toggle seeds its default (Metric) and both wheels follow it.
        XCTAssertEqual(store.values["metric"] as? Bool, true)
        XCTAssertEqual(store.values["height_display_unit"] as? String, "cm")
        XCTAssertEqual(store.values["weight_display_unit"] as? String, "kg")

        store.values["metric"] = false     // what a tap on the OFF side writes
        settle()
        XCTAssertEqual(store.values["height_display_unit"] as? String, "in")
        XCTAssertEqual(store.values["weight_display_unit"] as? String, "lb")
        // 168 cm = 66.14 in (5 ft 6 in); 70 kg = 154 lb. The stored base does not move.
        XCTAssertEqual(int(store.values["height_display_value"]), 66)
        XCTAssertEqual(int(store.values["height"]), 168)
        XCTAssertEqual(int(store.values["weight_display_value"]), 154)
        XCTAssertEqual(int(store.values["weight"]), 70)

        store.values["metric"] = true
        settle()
        XCTAssertEqual(store.values["height_display_unit"] as? String, "cm")
        XCTAssertEqual(int(store.values["height_display_value"]), 168)
        XCTAssertEqual(store.values["weight_display_unit"] as? String, "kg")
        XCTAssertEqual(int(store.values["weight"]), 70)
    }

    func testControlAWheelWithoutUnitSourceKeepsItsUnit() throws {
        let store = AnswerStore()
        let (window, _) = host(StepHost(blocks: try blocks(followWeight: false), store: store))
        defer { window.isHidden = true }
        store.values["metric"] = false
        settle()
        XCTAssertEqual(store.values["height_display_unit"] as? String, "in", "the following wheel switched (harness sees the change)")
        XCTAssertEqual(store.values["weight_display_unit"] as? String, "kg")
    }

    // MARK: Pixels: the compound drum's two chips, and show_value

    private func frame(_ fieldConfig: String) throws -> (px: [UInt8], w: Int, h: Int) {
        let json = ##"[{ "id": "w", "type": "wheel_picker", "field_id": "height", "field_config": \##(fieldConfig) }]"##
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
        let small = CGSize(width: 393, height: 420)
        let host = UIHostingController(rootView: ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16).frame(width: small.width, height: small.height).background(Color.white).environment(\.colorScheme, .light))
        host.view.bounds = CGRect(origin: .zero, size: small)
        let window = UIWindow(frame: CGRect(origin: .zero, size: small))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        settle()
        defer { window.isHidden = true }
        let image = UIGraphicsImageRenderer(size: small).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height)
    }

    private func isRed(_ px: [UInt8], _ i: Int) -> Bool { px[i] > 220 && px[i + 1] < 40 && px[i + 2] < 40 }
    private func isBlue(_ px: [UInt8], _ i: Int) -> Bool { px[i] < 40 && px[i + 1] < 40 && px[i + 2] > 220 }

    /// The red runs on the reddest row: a chip row above the text (no glyph cuts it). A two-column drum has 2, a
    /// one-column drum 1.
    private func redRuns(_ f: (px: [UInt8], w: Int, h: Int)) -> Int {
        var bestRow = 0, bestCount = 0
        for y in 0..<f.h {
            var n = 0
            for x in 0..<f.w where isRed(f.px, (y * f.w + x) * 4) { n += 1 }
            if n > bestCount { bestCount = n; bestRow = y }
        }
        var runs = 0, inRun = false, len = 0
        for x in 0..<f.w {
            if isRed(f.px, (bestRow * f.w + x) * 4) { len += 1; if !inRun && len >= 20 { runs += 1; inRun = true } } else { inRun = false; len = 0 }
        }
        return runs
    }

    private func blueCount(_ f: (px: [UInt8], w: Int, h: Int)) -> Int {
        var n = 0
        for i in stride(from: 0, to: f.px.count, by: 4) where isBlue(f.px, i) { n += 1 }
        return n
    }

    private func height(_ unitDefault: String, extra: String = "") -> String {
        ##"{"measurement_type":"height","measurement_style":"wheel","measurement_default":168,"unit_default":"\##(unitDefault)","band_color":"#FF0000","band_text_color":"#111111","row_text_color":"#888888","needle_color":"#0000FF","units":\##(heightUnits)\##(extra)}"##
    }

    func testTheCompoundDrumDrawsTwoChipsAndAOneColumnDrumOne() throws {
        let compound = redRuns(try frame(height("in")))
        let single = redRuns(try frame(height("cm")))
        XCTAssertEqual(compound, 2, "feet + inches: two chips on the chip row")
        XCTAssertEqual(single, 1, "control: a one-column drum has one band (the harness sees the band)")
    }

    func testShowValueFalseRemovesTheEchoedValue() throws {
        let shown = blueCount(try frame(height("cm")))
        let hidden = blueCount(try frame(height("cm", extra: ##","show_value":false"##)))
        XCTAssertGreaterThan(shown, 50, "control: the value is drawn in needle_color when shown")
        XCTAssertEqual(hidden, 0, "show_value false: no value above the wheel")
    }
}
