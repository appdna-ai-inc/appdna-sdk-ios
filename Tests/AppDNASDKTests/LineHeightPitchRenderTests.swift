import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// An authored `line_height` puts lines `line_height x size` apart, as the console (CSS) and Android (Compose) draw
/// them. RENDERED and read back as pixels: two lines of "H" in pure red on white, and the distance between the tops
/// of their ink is the line pitch. The old iOS spacing, `(lh - 1) x size` on top of the natural ~1.19 line, drew every
/// pitch ~0.19 x size too wide, and a paywall title authored tighter than natural could not be drawn at all.
@MainActor
final class LineHeightPitchRenderTests: XCTestCase {
    /// The top and bottom of each red ink band, top to bottom, in points.
    private func bands(_ view: some View, size: CGSize) throws -> [(top: CGFloat, bottom: CGFloat)] {
        let h = HostedStep(view.frame(width: size.width, height: size.height, alignment: .top).background(Color.white))
        defer { h.close() }
        h.spin(0.8)
        // The WHOLE hosted window: `HostedStep` centres this `size` frame in its 393 x 852 host, so a capture of only
        // `size` from the origin saw the top of the window and none of the text (hold 7: nonWhite=0). Only the distance
        // between bands is asserted, so where in the window they sit does not matter.
        let window = h.host.view.bounds.size
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: window, minimum: 0.6, timeout: 6).cgImage)
        let w = cg.width, hgt = cg.height, scale = CGFloat(w) / window.width
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        // harness diagnostics (hold 5b: no band found): how much non-white ink there is, and the first such pixel.
        var nonWhite = 0, firstInk = ""
        for i in stride(from: 0, to: buf.count, by: 4) where buf[i] < 240 || buf[i + 1] < 240 || buf[i + 2] < 240 {
            nonWhite += 1; if firstInk.isEmpty { firstInk = "\(buf[i]),\(buf[i + 1]),\(buf[i + 2]) at \((i / 4) % w),\((i / 4) / w)" }
        }
        NSLog("[lh-pitch-harness] image \(w)x\(hgt) nonWhite=\(nonWhite) first=\(firstInk)")
        var rows = [Bool](repeating: false, count: hgt)
        for y in 0..<hgt { for x in 0..<w { let i = (y * w + x) * 4
            if buf[i] > 200 && buf[i + 1] < 60 && buf[i + 2] < 60 { rows[y] = true; break } } }
        var out: [(CGFloat, CGFloat)] = []
        var start: Int?
        for y in 0...hgt {
            let on = y < hgt && rows[y]
            if on, start == nil { start = y }
            if !on, let s = start { out.append((CGFloat(s) / scale, CGFloat(y) / scale)); start = nil }
        }
        return out.map { (top: $0.0, bottom: $0.1) }
    }

    private func header(_ size: Double, _ lh: Double) throws -> some View {
        let data = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"""
        {"title":"H\nH","title_style":{"font_size":\#(size),"font_weight":700,"color":"#FF0000","alignment":"center","line_height":\#(lh)}}
        """#.utf8))
        return HeaderSection(data: data, loc: nil, sectionStyle: nil)
    }

    private func text(_ size: Double, _ lh: Double) throws -> some View {
        let style = try JSONDecoder().decode(TextStyleConfig.self, from: Data(##"{"font_size":\##(size),"color":"#FF0000","line_height":\##(lh)}"##.utf8))
        return Text("H\nH").applyTextStyle(style)
    }

    private func pitch(_ b: [(top: CGFloat, bottom: CGFloat)], _ what: String) throws -> CGFloat {
        XCTAssertEqual(b.count, 2, "control: \(what) draws two separate lines of ink (\(b))")
        guard b.count == 2 else { throw XCTSkip("no two bands") }
        XCTAssertEqual(b[0].bottom - b[0].top, b[1].bottom - b[1].top, accuracy: 0.7,
                       "\(what): the first line is drawn whole, not clipped at its top")
        return b[1].top - b[0].top
    }

    /// A display title authored TIGHTER than its font's natural line (1.03 x 30): 30.9 apart.
    func testAHeaderTitleBelowNaturalIsDrawnAtItsAuthoredPitch() throws {
        let p = try pitch(try bands(try header(30, 1.03), size: CGSize(width: 393, height: 300)), "header 30 @ 1.03")
        NSLog("[lh-pitch] header 30@1.03 pitch=\(p)")
        XCTAssertEqual(p, 30.9, accuracy: 1.0, "a header title at line_height 1.03 x 30 is 30.9 apart, as the console draws it")
    }

    /// About natural (1.2 x 26): 31.2 apart.
    func testAHeaderTitleAboutNaturalIsDrawnAtItsAuthoredPitch() throws {
        let p = try pitch(try bands(try header(26, 1.2), size: CGSize(width: 393, height: 300)), "header 26 @ 1.2")
        NSLog("[lh-pitch] header 26@1.2 pitch=\(p)")
        XCTAssertEqual(p, 31.2, accuracy: 1.0)
    }

    /// Above natural (1.5 x 40): 60 apart.
    func testAHeaderTitleAboveNaturalIsDrawnAtItsAuthoredPitch() throws {
        let p = try pitch(try bands(try header(40, 1.5), size: CGSize(width: 393, height: 400)), "header 40 @ 1.5")
        NSLog("[lh-pitch] header 40@1.5 pitch=\(p)")
        XCTAssertEqual(p, 60, accuracy: 1.0)
    }

    /// Body text above natural (1.5 x 16): 24 apart. The old spacing drew ~27.
    func testBodyTextAboveNaturalIsDrawnAtItsAuthoredPitch() throws {
        let p = try pitch(try bands(try text(16, 1.5), size: CGSize(width: 393, height: 200)), "text 16 @ 1.5")
        NSLog("[lh-pitch] text 16@1.5 pitch=\(p)")
        XCTAssertEqual(p, 24, accuracy: 1.0)
    }

    /// Body text below natural draws at natural: SwiftUI's Text cannot go tighter, and only header titles take the UIKit path.
    func testBodyTextBelowNaturalClampsToNatural() throws {
        let p = try pitch(try bands(try text(16, 1.0), size: CGSize(width: 393, height: 200)), "text 16 @ 1.0")
        NSLog("[lh-pitch] text 16@1.0 pitch=\(p)")
        XCTAssertEqual(p, UIFont.systemFont(ofSize: 16).lineHeight, accuracy: 1.0)
    }
}
