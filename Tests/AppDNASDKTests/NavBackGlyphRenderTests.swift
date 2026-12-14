import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 flows10 v10 — an authored back glyph `←` at 26 pt is drawn as a vector arrow (`NavBackArrow`, the lucide arrow-left
 geometry the console and Android draw), not as the system font's arrow, whose width is the font's own. THE CONTROL,
 in the same test: the same character drawn as text the way `NavGlyph` drew it before measures a different width (19 pt
 on the iOS 26 system font; narrower on older ones), so the measurement can tell the two apart. Mirrors Android `NavBackGlyphRenderTest`. Synthetic data only.
*/
@MainActor
final class NavBackGlyphRenderTests: XCTestCase {
    private let size = CGSize(width: 120, height: 80)

    /// The width (points) of the red pixels drawn.
    private func redWidth(_ view: some View) throws -> CGFloat {
        let framed = view.padding(20).frame(width: size.width, height: size.height).background(Color.white)
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(framed)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var minX = Int.max, maxX = -1
        for y in 0..<cg.height { for x in 0..<cg.width {
            let i = (y * cg.width + x) * 4
            if px[i] > 180 && px[i + 1] < 110 && px[i + 2] < 110 { minX = min(minX, x); maxX = max(maxX, x) }
        } }
        XCTAssertGreaterThanOrEqual(maxX, 0, "red pixels were drawn")
        return CGFloat(maxX - minX + 1) * size.width / CGFloat(cg.width)
    }

    func testAnAuthoredLeftArrowDrawsAVectorArrowIconSizeWide() throws {
        let vector = try redWidth(NavGlyph(glyph: "\u{2190}", color: .red, size: 26))
        let text = try redWidth(Text("\u{2190}").font(.system(size: 26, weight: .semibold)).foregroundColor(.red))
        NSLog("[nav-back-glyph] vector=\(vector) text=\(text)")
        // (14 shaft + 2 stroke caps) / 24 of 26pt = 17.33: exactly the vector geometry.
        XCTAssertEqual(vector, 26 * 16 / 24, accuracy: 0.7, "the vector arrow spans its 26 pt box (shaft 5...19 on 24 + caps)")
        XCTAssertGreaterThan(abs(text - vector), 1, "CONTROL: the text arrow measures differently from the vector one, so the width above names the vector")
        XCTAssertEqual(NavBackGlyph.resolve("Back"), "text")
        XCTAssertEqual(NavBackGlyph.resolve(nil), "default")
    }

    /// The red ink's box in points, its thickness near the right end (an arrow's shaft) and across at a quarter of its height
    /// (a 45 degree arm: thickness x 1.41).
    private func ink(_ view: some View) throws -> (width: CGFloat, height: CGFloat, shaft: CGFloat, arm: CGFloat) {
        let framed = view.padding(20).frame(width: size.width, height: size.height).background(Color.white)
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(traitsFrom: [.init(userInterfaceStyle: .light), .init(displayScale: 3)]))
            .snapshot(AnyView(framed)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        func cover(_ x: Int, _ y: Int) -> CGFloat { 1 - CGFloat(px[(y * w + x) * 4 + 2]) / 255 } // red on white: how much is ink
        var l = Int.max, r = -1, t = Int.max, b = -1
        for y in 0..<h { for x in 0..<w where cover(x, y) > 0.5 { l = min(l, x); r = max(r, x); t = min(t, y); b = max(b, y) } }
        XCTAssertGreaterThanOrEqual(r, 0, "red pixels were drawn")
        let scale = CGFloat(w) / size.width
        let shaftX = r - (r - l) / 6, quarterY = t + (b - t) / 4
        let shaft: CGFloat = (0..<h).reduce(CGFloat(0)) { $0 + cover(shaftX, $1) }
        let arm: CGFloat = (0..<w).reduce(CGFloat(0)) { $0 + cover($1, quarterY) }
        return (CGFloat(r - l + 1) / scale, CGFloat(b - t + 1) / scale, shaft / scale, arm / scale)
    }

    func testALineThicknessIsDrawnOnTheArrowAndTheChevronAndUnsetKeepsBoth() throws {
        let red = Color(red: 1, green: 0, blue: 0)
        let plain = try ink(NavGlyph(glyph: "\u{2190}", color: red, size: 24))
        let thin = try ink(NavGlyph(glyph: "\u{2190}", color: red, size: 24, stroke: 1.2))
        let chevron = try ink(NavGlyph(glyph: "\u{2039}", color: red, size: 24, stroke: 1.4))
        let text = try ink(NavGlyph(glyph: "\u{2039}", color: red, size: 24))
        let wild = try ink(NavGlyph(glyph: "\u{2039}", color: red, size: 24, stroke: 9))
        NSLog("[nav-back-stroke] plain=\(plain) thin=\(thin) chevron=\(chevron) text=\(text)")
        XCTAssertEqual(plain.shaft, 2, accuracy: 0.2, "CONTROL: unset, the arrow's shaft is 2 at 24")
        XCTAssertEqual(thin.shaft, 1.2, accuracy: 0.2, "the shaft is 1.2 thick")
        XCTAssertEqual(chevron.height, 24, accuracy: 0.7, "the chevron is icon_size high")
        XCTAssertEqual(chevron.width, 12.7, accuracy: 0.7, "two 45 degree arms")
        XCTAssertEqual(chevron.arm, 1.4 * 1.414, accuracy: 0.3, "and 1.4 thick")
        XCTAssertLessThan(text.height, 20, "CONTROL: unset, the chevron is the font's character")
        XCTAssertEqual(text.height, wild.height, accuracy: 0.01, "out of range is unset")
    }

    /// The default chevron (no icon authored) takes the thickness too, through the REAL back control.
    func testTheDefaultChevronTakesTheThickness() throws {
        func face(_ style: String) throws -> (width: CGFloat, height: CGFloat, shaft: CGFloat, arm: CGFloat) {
            let s = try JSONDecoder().decode(OnboardingSettings.self, from: Data(##"{"back_button_style":{\##(style)}}"##.utf8))
            let chrome = NavChrome.resolve(settings: s, step: nil, stepIndex: 1, totalSteps: 3)
            return try ink(NavBackFace(chrome: chrome, glyph: s.back_button_style?.icon, color: Color(red: 1, green: 0, blue: 0), size: 24))
        }
        let thin = try face(##""icon_stroke_width":1.4"##), plain = try face("")
        NSLog("[nav-back-stroke] default thin=\(thin) plain=\(plain)")
        XCTAssertEqual(thin.arm, 1.4 * 1.414, accuracy: 0.3)
        XCTAssertGreaterThan(plain.arm, thin.arm + 1, "CONTROL: unset, the system's semibold chevron")
    }

    /// `icon_width`: the arrow's shaft grows and its head does not; the chevron gets wider arms; neither changes its height.
    func testAWidthIsDrawnApartFromTheHeightAndUnsetIsSquare() throws {
        let red = Color(red: 1, green: 0, blue: 0)
        let square = try ink(NavGlyph(glyph: "\u{2190}", color: red, size: 24))
        let same = try ink(NavGlyph(glyph: "\u{2190}", color: red, size: 24, width: 24))
        let wide = try ink(NavGlyph(glyph: "\u{2190}", color: red, size: 24, width: 36))
        let chevron = try ink(NavGlyph(glyph: "\u{2039}", color: red, size: 24, stroke: 2))
        let wider = try ink(NavGlyph(glyph: "\u{2039}", color: red, size: 24, stroke: 2, width: 34))
        let only = try ink(NavGlyph(glyph: "\u{2039}", color: red, size: 24, width: 12))
        NSLog("[nav-back-width] square=\(square) wide=\(wide) chevron=\(chevron) wider=\(wider) only=\(only)")
        XCTAssertEqual(square.width, same.width, accuracy: 0.01, "CONTROL: a width equal to the size draws the square arrow")
        XCTAssertEqual(wide.width, 23, accuracy: 0.6, "14/24 of the width and the line")
        XCTAssertEqual(wide.height, square.height, accuracy: 0.4, "the height stays")
        XCTAssertEqual(wide.arm, square.arm, accuracy: 0.3, "the head keeps its 45 degrees")
        XCTAssertEqual(wider.width, 18, accuracy: 0.7, "(34 - 2) / 2 + 2 wide")
        XCTAssertEqual(wider.height, chevron.height, accuracy: 0.4, "and as high")
        XCTAssertEqual(only.height, 24, accuracy: 0.7, "a width alone draws the chevron icon_size high")
    }

    /// The back sign in its tile under each placement rule, through the REAL back control: how far the ink's middle is from the tile's.
    /// Under rules 3 it is in the middle; below them it stays where the font puts it, at the same size.
    func testAChevronSitsInTheMiddleOfItsTileFromRules3() throws {
        func at(_ glyph: String, _ rules: Int, _ points: CGFloat) throws -> (dx: CGFloat, dy: CGFloat, w: CGFloat, h: CGFloat) {
            let json = ##"{"back_button_style":{"icon":"\##(glyph)","icon_size":\##(points),"background_size":56,"background_color":"#00FF00"}}"##
            let s = try JSONDecoder().decode(OnboardingSettings.self, from: Data(json.utf8))
            let chrome = NavChrome.resolve(settings: s, step: nil, stepIndex: 1, totalSteps: 3)
            let view = NavBackFace(chrome: chrome, glyph: glyph, color: Color(red: 1, green: 0, blue: 0), size: points)
                .environment(\.appdnaPlacementRules, rules).padding(10).background(Color.white)
            var image: UIImage?
            let done = expectation(description: "snapshot")
            Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(traitsFrom: [.init(userInterfaceStyle: .light), .init(displayScale: 3)]))
                .snapshot(AnyView(view)).run { image = $0; done.fulfill() }
            wait(for: [done], timeout: 10)
            let cg = try XCTUnwrap(image?.cgImage)
            let w = cg.width, h = cg.height
            var px = [UInt8](repeating: 0, count: w * h * 4)
            _ = px.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            func box(_ hit: (UInt8, UInt8) -> Bool) -> CGRect {
                var l = Int.max, t = Int.max, r = -1, b = -1
                for y in 0..<h { for x in 0..<w where hit(px[(y * w + x) * 4], px[(y * w + x) * 4 + 1]) { l = min(l, x); r = max(r, x); t = min(t, y); b = max(b, y) } }
                return CGRect(x: l, y: t, width: r - l + 1, height: b - t + 1)
            }
            let tile = box { $0 < 128 && $1 > 128 }, ink = box { $0 > 128 && $1 < 128 }
            let scale = CGFloat(w) / size.width
            return ((ink.midX - tile.midX) / scale, (ink.midY - tile.midY) / scale, ink.width / scale, ink.height / scale)
        }
        for (glyph, points) in [("\u{2039}", CGFloat(36.5)), ("\u{2039}", 16), ("<", 24)] {
            let old = try at(glyph, 2, points), new = try at(glyph, 3, points)
            NSLog("[back-centre] \(glyph) \(points) rules 2=\(old) rules 3=\(new)")
            XCTAssertEqual(new.dy, 0, accuracy: 1, "in the middle, up and down")
            XCTAssertEqual(new.dx, 0, accuracy: 1, "and across")
            XCTAssertEqual(new.w, old.w, accuracy: 0.7, "the same width")
            XCTAssertEqual(new.h, old.h, accuracy: 0.7, "the same height")
        }
        XCTAssertEqual(try at("\u{2039}", 1, 36.5).dy, try at("\u{2039}", 2, 36.5).dy, accuracy: 0.01, "CONTROL: no stamp draws as rules 2")
    }
}
