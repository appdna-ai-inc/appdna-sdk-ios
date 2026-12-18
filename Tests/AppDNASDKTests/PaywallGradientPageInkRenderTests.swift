import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// #3501: a paywall painted with a GRADIENT, through the REAL `PaywallRenderer` (which paints the gradient itself). A
/// painted page was read as unknown and unknown takes light ink, so on a pale gradient the unauthored header title and
/// the segmented price were white on near-white. A gradient whose every stop is light is now read as its darkest stop
/// (`PaywallPageInk`), so both are dark; one with a dark stop keeps light ink.
/// Each figure is the difference between two renders of the same page that differ only in the length of the title and
/// the price, so the counted ink is that text's alone. RED before: the pale gradient gave 0 extra dark pixels.
/// THE CONTROLS: a white flat page gives dark ink (the harness sees dark text), and a dark gradient keeps light ink.
/// Android twin `PaywallGradientPageInkRenderTest`; rule pinned by `dto_parsing/paywall_page_ink_on_gradient`.
@MainActor
final class PaywallGradientPageInkRenderTests: XCTestCase {
    private struct Ink { var dark = 0, light = 0 }

    private static func gradient(_ a: String, _ b: String) -> String {
        #"{"type":"gradient","gradient":{"type":"linear","angle":180,"stops":[{"color":"\#(a)","position":0},{"color":"\#(b)","position":100}]}}"#
    }

    private func ink(background: String, text: String) throws -> Ink {
        let json = #"""
        {"id":"p","name":"grad","dismiss":{"allowed":false},
         "layout":{"type":"stack","background":\#(background),"sections":[
           {"id":"h","type":"header","config":{"title":"\#(text)"}},
           {"id":"s","type":"plans","config":{"plan_display_style":"segmented_toggle","plans":[
             {"id":"m","product_id":"app.synthetic.m","label":"M","price_display":"\#(text)","use_store_price":false,"is_default":true},
             {"id":"y","product_id":"app.synthetic.y","label":"Y","price_display":"\#(text)","use_store_price":false}]}}]}}
        """#
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let size = CGSize(width: 390, height: 844)
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }), size: size)
        defer { h.close() }
        h.window.overrideUserInterfaceStyle = .light
        h.spin(0.8)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var out = Ink()
        for i in stride(from: 0, to: px.count, by: 4) {
            let l = 0.2126 * Double(px[i]) + 0.7152 * Double(px[i + 1]) + 0.0722 * Double(px[i + 2])
            if l < 90 { out.dark += 1 }; if l > 252 { out.light += 1 }
        }
        NSLog("GRADINK bg=\(background) text=\(text) \(out)")
        return out
    }

    /// Extra (dark, light) pixels a long title and price add over a one-character one, on the same page.
    private func textInk(_ background: String) throws -> (dark: Int, light: Int) {
        let long = try ink(background: background, text: "88888888"), short = try ink(background: background, text: ".")
        let d = (long.dark - short.dark, long.light - short.light)
        NSLog("[gradient-page-ink] ios bg=\(background) extra dark=\(d.0) light=\(d.1)")
        return d
    }

    func testAPaleGradientDrawsUnauthoredTextDark() throws {
        XCTAssertGreaterThan(try textInk(Self.gradient("#F0FDF4", "#DCFCE7")).dark, 150)
    }

    func testAPaleLegacyColorsGradientDrawsUnauthoredTextDark() throws {
        XCTAssertGreaterThan(try textInk(#"{"type":"gradient","colors":["#FFFFFF","#F3F4F6"]}"#).dark, 150)
    }

    func testControlAWhiteFlatPageDrawsDarkInk() throws {
        XCTAssertGreaterThan(try textInk(#"{"type":"color","value":"#FFFFFF"}"#).dark, 150)
    }

    func testControlADarkGradientKeepsLightInk() throws {
        let d = try textInk(Self.gradient("#1E1B4B", "#4C1D95"))
        XCTAssertGreaterThan(d.light, 150)
        XCTAssertLessThan(d.dark, 50)
    }
}
