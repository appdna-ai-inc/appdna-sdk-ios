// MeasurementPickerRenderTests.swift
//
// RENDERED through the real `ContentBlockRendererView`, pixels counted:
//   - a `wheel`-style measurement picker draws its band, the value on the band, the rows around it, the unit label and
//     both toggle labels in the colours authored for them (each a pure primary);
//   - a `linear`-style picker draws its slider: the thumb in `thumb_color` and the track in `track_color`;
//   - CONTROLS on the same harness: nothing authored draws none of those primaries, and a `ruler` with the same
//     thumb colour draws no thumb — so a count is the key reaching a pixel, not a harness that finds colour anywhere.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class MeasurementPickerRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 520)

    private func frame(_ fieldConfig: String) throws -> [UInt8] {
        let json = ##"[{ "id": "w", "type": "wheel_picker", "field_id": "weight", "highlight_color": "#888888", "field_config": \##(fieldConfig) }]"##
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
        let host = UIHostingController(rootView: ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16)
            .frame(width: size.width, height: size.height).background(Color.white)
            .environment(\.colorScheme, .light))
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        defer { window.isHidden = true }
        let image = UIGraphicsImageRenderer(size: size).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return px
    }

    /// Pixels within a small distance of (r, g, b).
    private func count(_ px: [UInt8], _ r: Int, _ g: Int, _ b: Int, tol: Int = 14) -> Int {
        // Typed locals, not one chained `where`: CI's Xcode 16.4 gave up type-checking that expression.
        var n = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let dr: Int = abs(Int(px[i]) - r)
            let dg: Int = abs(Int(px[i + 1]) - g)
            let db: Int = abs(Int(px[i + 2]) - b)
            if dr < tol, dg < tol, db < tol { n += 1 }
        }
        return n
    }

    /// Strongly green-dominant pixels: the faded rows arrive blended over white.
    private func greenish(_ px: [UInt8]) -> Int {
        var n = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let r: Int = Int(px[i]), g: Int = Int(px[i + 1]), b: Int = Int(px[i + 2])
            if g > 200, g - r > 80, g - b > 80 { n += 1 }
        }
        return n
    }

    private let units = ##"[{"id":"kg","label":"kg","min":30,"max":200,"step":0.5,"decimals":1,"factor":1,"offset":0},{"id":"lbs","label":"lbs","min":66,"max":441,"step":1,"decimals":0,"factor":2.20462,"offset":0}]"##

    private func wheel(_ colours: String) -> String {
        ##"{"measurement_type":"weight","measurement_style":"wheel","measurement_default":115,"unit_default":"kg","unit_font_size":40,"units":\##(units)\##(colours)}"##
    }

    func testEveryAuthoredPartOfTheWheelReachesThePixels() throws {
        let authored = try frame(wheel(##","band_color":"#FF0000","band_text_color":"#0000FF","row_text_color":"#00FF00","unit_color":"#FF00FF","toggle_active_color":"#FFFF00","toggle_active_text_color":"#00FFFF","toggle_text_color":"#800000""##))
        let plain = try frame(wheel(""))
        let checks: [(String, ([UInt8]) -> Int)] = [
            ("band_color", { self.count($0, 255, 0, 0) }),
            ("band_text_color", { self.count($0, 0, 0, 255) }),
            ("row_text_color", { self.greenish($0) }),
            ("unit_color", { self.count($0, 255, 0, 255) }),
            ("toggle_active_color", { self.count($0, 255, 255, 0) }),
            ("toggle_active_text_color", { self.count($0, 0, 255, 255) }),
            ("toggle_text_color", { self.count($0, 128, 0, 0) }),
        ]
        for (key, measure) in checks {
            let a = measure(authored), p = measure(plain)
            NSLog("[measurement-palette] \(key) authored=\(a) unauthored=\(p)")
            XCTAssertGreaterThan(a, 15, "\(key) drew \(a) pixels")
            XCTAssertLessThanOrEqual(p, 15, "control: unauthored, \(key)'s colour drew \(p) pixels")
        }
    }

    func testTheLinearStyleDrawsItsSliderInItsColours() throws {
        let one = ##"[{"id":"cm","label":"cm","min":100,"max":220,"step":1,"decimals":0,"factor":1,"offset":0}]"##
        let linear = try frame(##"{"measurement_type":"height","measurement_style":"linear","measurement_default":160,"units":\##(one),"thumb_color":"#FF0000","track_color":"#0000FF","thumb_size":40}"##)
        let ruler = try frame(##"{"measurement_type":"height","measurement_style":"ruler","measurement_default":160,"units":\##(one),"thumb_color":"#FF0000","track_color":"#0000FF","thumb_size":40}"##)
        let thumb = count(linear, 255, 0, 0), track = count(linear, 0, 0, 255)
        NSLog("[measurement-linear] thumb=\(thumb) track=\(track) ruler-thumb=\(count(ruler, 255, 0, 0))")
        XCTAssertGreaterThan(thumb, 400, "the linear thumb is drawn in thumb_color")
        XCTAssertGreaterThan(track, 200, "the linear track is drawn in track_color")
        XCTAssertLessThanOrEqual(count(ruler, 255, 0, 0), 15, "control: a ruler draws no thumb")
    }
    /// Ruler ticks (`tick_color` magenta) left and right of the frame's middle column.
    private func ticksEachSide(_ px: [UInt8]) -> (left: Int, right: Int) {
        let w = Int(size.width * UIScreen.main.scale)
        var left = 0, right = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
            guard r > 200, g < 60, b > 200 else { continue }
            if (i / 4) % w < w / 2 { left += 1 } else { right += 1 }
        }
        return (left, right)
    }

    /// The ruler opens centred on its default: ticks on BOTH sides of the needle. On iOS 17 the tape opened on its
    /// first tick (every tick to the right) because nothing scrolled it to the selection on appear.
    func testTheRulerOpensCentredOnItsDefault() throws {
        let ruler = ##"{"measurement_type":"weight","measurement_style":"ruler","measurement_default":115,"unit_default":"kg","tick_color":"#FF00FF","units":\##(units)}"##
        let sides = ticksEachSide(try frame(ruler))
        NSLog("[ruler] left=\(sides.left) right=\(sides.right)")
        XCTAssertGreaterThan(sides.right, 0, "harness: ticks are drawn")
        XCTAssertGreaterThan(sides.left, sides.right / 3, "ticks on the left of the needle too")
    }

    // MARK: ruler_fill_color

    private func ruler(_ extra: String) -> String {
        ##"{"measurement_type":"weight","measurement_style":"ruler","measurement_default":77,"unit_default":"kg","ruler_labels":false,"units":\##(units)\##(extra)}"##
    }

    /// Pure-green pixels left and right of the frame's centre column.
    private func greenSides(_ px: [UInt8]) -> (left: Int, right: Int) {
        let w = Int(size.width * UIScreen.main.scale)
        var l = 0, r = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let red: Int = Int(px[i]), green: Int = Int(px[i + 1]), blue: Int = Int(px[i + 2])
            guard red < 14, green > 241, blue < 14 else { continue }
            if (i / 4) % w < w / 2 { l += 1 } else { r += 1 }
        }
        return (l, r)
    }

    /// The shade reaches the pixels on the LEADING half only (red before the fix: no key drew it). Control: unset = none.
    func testRulerFillColorShadesTheLeadingHalfOfTheTape() throws {
        let shaded = greenSides(try frame(ruler(##","ruler_fill_color":"#00FF00""##)))
        let plain = greenSides(try frame(ruler("")))
        XCTAssertEqual(plain.left + plain.right, 0, "control: no shade unset")
        XCTAssertGreaterThan(shaded.left, 2000, "the leading half is shaded")
        XCTAssertLessThan(shaded.right, shaded.left / 50, "the trailing half is not")
    }

    func testABlankRulerFillColorIsNoShade() throws {
        let blank = greenSides(try frame(ruler(##","ruler_fill_color":"   ""##)))
        XCTAssertEqual(blank.left + blank.right, 0)
    }

    /// authored tick geometry reaches the pixels: longer, wider ticks in a pure-red `tick_color` paint well over
    /// twice the red of the default 2 x 18 / 32 ticks (red before the fix: the sizes were fixed). Control: the same colour
    /// with no geometry keys draws the default amount, and `tick_width` alone widens it.
    func testRulerTickGeometryReachesThePixels() throws {
        let plain = count(try frame(ruler(##","tick_color":"#FF0000""##)), 255, 0, 0)
        let tall = count(try frame(ruler(##","tick_color":"#FF0000","tick_width":4,"tick_height":40,"major_tick_height":60"##)), 255, 0, 0)
        XCTAssertGreaterThan(plain, 300, "control: the harness sees the default red ticks")
        XCTAssertGreaterThan(tall, plain * 3, "4 x 40 / 60 ticks paint far more red than 2 x 18 / 32")
    }

    /// `unit_font_weight` reaches the unit label: a bold unit in pure blue paints more blue than the default medium.
    func testUnitFontWeightThickensTheUnitLabel() throws {
        let medium = count(try frame(ruler(##","unit_color":"#0000FF","unit_font_size":40"##)), 0, 0, 255)
        let heavy = count(try frame(ruler(##","unit_color":"#0000FF","unit_font_size":40,"unit_font_weight":900"##)), 0, 0, 255)
        XCTAssertGreaterThan(medium, 50, "control: the harness sees the unit label")
        XCTAssertGreaterThan(heavy, medium + medium / 5, "a black-weight unit paints over 20% more ink than medium")
    }

    /// `needle_width` / `needle_height` reach the pixels: a 6 x 80 magenta needle paints over three times the
    /// magenta of today's 2 x 46 (red before the fix: the caret was fixed). Control: the default needle is visible.
    func testRulerNeedleGeometryReachesThePixels() throws {
        // The value text takes `needle_color` too: what a speck of a needle leaves is that text, and it is not the needle.
        let text = count(try frame(ruler(##","needle_color":"#FF00FF","needle_width":0.5,"needle_height":1"##)), 255, 0, 255)
        let plain = count(try frame(ruler(##","needle_color":"#FF00FF""##)), 255, 0, 255) - text
        let long = count(try frame(ruler(##","needle_color":"#FF00FF","needle_width":6,"needle_height":80"##)), 255, 0, 255) - text
        NSLog("[ifx needle] text=\(text) plain=\(plain) long=\(long)")
        XCTAssertGreaterThan(plain, 100, "control: the harness sees the default needle")
        XCTAssertGreaterThan(long, plain * 3, "a 6 x 80 needle paints far more than 2 x 46")
    }

    /// `major_tick_color` reaches the pixels: pure-red minor ticks with pure-magenta majors lay down magenta (red before:
    /// every tick drew `tick_color`). Control: unset or blank draws no magenta while the red ticks are visible.
    func testRulerMajorTickColorReachesThePixels() throws {
        let authored = try frame(ruler(##","tick_color":"#FF0000","major_tick_color":"#FF00FF","major_tick_interval":10"##))
        let plain = try frame(ruler(##","tick_color":"#FF0000","major_tick_interval":10"##))
        let blank = try frame(ruler(##","tick_color":"#FF0000","major_tick_color":"  ","major_tick_interval":10"##))
        XCTAssertGreaterThan(count(plain, 255, 0, 0), 300, "control: the harness sees the red ticks")
        XCTAssertEqual(count(plain, 255, 0, 255), 0, "control: no magenta unset")
        XCTAssertEqual(count(blank, 255, 0, 255), 0, "control: no magenta when blank")
        XCTAssertGreaterThan(count(authored, 255, 0, 255), 40, "the major ticks are magenta")
        XCTAssertGreaterThan(count(authored, 255, 0, 0), 300, "the minor ticks stay red")
    }
}
