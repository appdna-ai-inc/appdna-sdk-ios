import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A `segmented_toggle` draws the selected plan's price on the PAGE, under the control. iOS left it the system label
/// colour, so a dark page on a phone in light mode drew it dark on dark. Synthetic plans; whole-frame pixel counts of
/// two renders that differ in one thing.
@MainActor
final class SegmentedPriceInkRenderTests: XCTestCase {
    private struct Ink { var dark = 0, light = 0, red = 0, blue = 0, total = 0 }

    private func ink(page: String, price: String = "$9.99", planColor: String? = nil, styleColor: String? = nil,
                     appearance: UIUserInterfaceStyle) throws -> Ink {
        let pc = planColor.map { #","price_color":"\#($0)""# } ?? ""
        let sc = styleColor.map { #","style":{"elements":{"price":{"text_style":{"color":"\#($0)"}}}}"# } ?? ""
        let json = #"""
        {"id":"p","name":"seg","dismiss":{"allowed":false},
         "layout":{"type":"stack","background":{"type":"color","value":"\#(page)"},"sections":[
           {"id":"s","type":"plans","config":{"plan_display_style":"segmented_toggle","plans":[
             {"id":"m","product_id":"app.synthetic.m","label":"M","price_display":"\#(price)","use_store_price":false,"is_default":true\#(pc)},
             {"id":"y","product_id":"app.synthetic.y","label":"Y","price_display":"\#(price)","use_store_price":false}]}\#(sc)}]}}
        """#
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        // Hosted and read as every page render test is (`HostedStep` + `SettledRender`): a window's `drawHierarchy` in the package
        // test gave an all-dark frame, every pixel of it, whatever the page. The phone's appearance is the window's.
        let size = CGSize(width: 390, height: 844)
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }), size: size)
        defer { h.close() }
        h.window.overrideUserInterfaceStyle = appearance
        h.spin(0.8)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var out = Ink(); out.total = px.count / 4
        for i in stride(from: 0, to: px.count, by: 4) {
            let (r, g, b) = (Int(px[i]), Int(px[i + 1]), Int(px[i + 2])); let l = 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)
            if l < 115 { out.dark += 1 }; if l > 190 { out.light += 1 }
            if r > 200 && g < 70 && b < 70 { out.red += 1 }; if b > 200 && r < 70 && g < 70 { out.blue += 1 }
        }
        NSLog("SEGPRICE page=\(page) price=\(price) plan=\(planColor ?? "-") style=\(styleColor ?? "-") appearance=\(appearance.rawValue) \(out)")
        return out
    }

    /// A short and a long price on the same page: the extra ink is the price's alone.
    private func priceInk(page: String, appearance: UIUserInterfaceStyle, _ pick: (Ink) -> Int) throws -> Int {
        try pick(ink(page: page, price: "$888888888", appearance: appearance)) - pick(ink(page: page, price: ".", appearance: appearance))
    }

    /// The harness itself: a white page reads as light and a dark one as dark. Without it, a blank frame passes nothing and fails
    /// everything for the wrong reason.
    func testControlThePageIsWhatWasAuthored() throws {
        let white = try ink(page: "#FFFFFF", appearance: .light), dark = try ink(page: "#111827", appearance: .light)
        XCTAssertGreaterThan(white.light, white.total / 2, "a white page is mostly light")
        XCTAssertGreaterThan(dark.dark, dark.total / 2, "a dark page is mostly dark")
    }

    func testALightPageOnADarkPhoneDrawsThePriceInDarkInk() throws {
        XCTAssertGreaterThan(try priceInk(page: "#FFFFFF", appearance: .dark) { $0.dark }, 150)
    }

    func testADarkPageOnALightPhoneDrawsThePriceInLightInk() throws {
        XCTAssertGreaterThan(try priceInk(page: "#111827", appearance: .light) { $0.light }, 150)
    }

    func testALightPageOnALightPhone() throws {
        XCTAssertGreaterThan(try priceInk(page: "#FFFFFF", appearance: .light) { $0.dark }, 150)
    }
}
