import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A `segmented_toggle`'s selected price line takes the section's authored price colour
/// (`style.elements.price.text_style.color`, the Style tab's Price colour), as Android and the console draw it. iOS drew
/// the page ink whatever the Style tab said.
///
/// The REAL `PaywallRenderer` in a window, plans in the section's `config.plans` (the published shape). Each count is the
/// difference between a long and a one-character price on the same page, so the counted ink is the price's alone.
/// Red control: with the price line drawn in `PaywallTextDefaults.readable(on:)` again, the two authored cases fail and
/// the controls (unauthored, and a colour on another element) still pass. Synthetic plans.
@MainActor
final class SegmentedPriceColourRenderTests: XCTestCase {
    private struct Ink { var red = 0, sky = 0, dark = 0, light = 0 }

    private func ink(page: String, price: String, style: String?) throws -> Ink {
        let sc = style.map { #","style":{"elements":\#($0)}"# } ?? ""
        let json = #"""
        {"id":"p","name":"seg","dismiss":{"allowed":false},
         "layout":{"type":"stack","background":{"type":"color","value":"\#(page)"},"sections":[
           {"id":"s","type":"plans","config":{"plan_display_style":"segmented_toggle","plans":[
             {"id":"m","product_id":"app.synthetic.m","label":"M","price_display":"\#(price)","use_store_price":false,"is_default":true},
             {"id":"y","product_id":"app.synthetic.y","label":"Y","price_display":"\#(price)","use_store_price":false}]}\#(sc)}]}}
        """#
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let host = UIHostingController(rootView: PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host; window.makeKeyAndVisible(); defer { window.isHidden = true }
        host.view.layoutIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: f).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var out = Ink()
        for i in stride(from: 0, to: px.count, by: 4) {
            let (r, g, b) = (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
            let l = 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)
            if r > 200 && g < 70 && b < 70 { out.red += 1 }
            if abs(r - 14) < 40 && abs(g - 165) < 40 && abs(b - 233) < 40 { out.sky += 1 }
            if l < 115 { out.dark += 1 }; if l > 190 { out.light += 1 }
        }
        NSLog("SEGPRICECOLOUR page=\(page) price=\(price) style=\(style ?? "-") \(out)")
        return out
    }

    /// A long price minus a one-character one, same page and style: the price's own ink.
    private func priceInk(page: String, style: String?, _ pick: (Ink) -> Int) throws -> Int {
        try pick(ink(page: page, price: "$888888888", style: style)) - pick(ink(page: page, price: ".", style: style))
    }

    private let redPrice = ##"{"price":{"text_style":{"color":"#FF0000"}}}"##

    func testAnAuthoredPriceColourWinsOnALightPage() throws {
        XCTAssertGreaterThan(try priceInk(page: "#FFFFFF", style: redPrice) { $0.red }, 150, "the price is not drawn in the authored #FF0000")
    }

    func testAnAuthoredPriceColourWinsOnADarkPage() throws {
        let sky = ##"{"price":{"text_style":{"color":"#0EA5E9"}}}"##
        XCTAssertGreaterThan(try priceInk(page: "#111827", style: sky) { $0.sky }, 150, "the price is not drawn in the authored #0EA5E9")
    }

    /// Control: unauthored, the price is the page ink (dark on white) and nothing red is drawn.
    func testControlUnauthoredThePriceIsThePageInk() throws {
        XCTAssertGreaterThan(try priceInk(page: "#FFFFFF", style: nil) { $0.dark }, 150, "harness: no dark price on a white page")
        XCTAssertLessThan(try priceInk(page: "#FFFFFF", style: nil) { $0.red }, 20)
    }

    /// Control: a colour on ANOTHER element (the plan names) does not paint the price.
    func testControlAColourOnTheLabelIsNotThePrice() throws {
        let label = ##"{"label":{"text_style":{"color":"#FF0000"}}}"##
        XCTAssertLessThan(try priceInk(page: "#FFFFFF", style: label) { $0.red }, 20, "the label's colour reached the price line")
        XCTAssertGreaterThan(try priceInk(page: "#FFFFFF", style: label) { $0.dark }, 150)
    }
}
