import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 RENDERED in the phone-shaped host: a two-line title that iOS wraps unevenly (a long first line, a short second one) comes
 out balanced with `text_wrap: "balance"`, on the onboarding heading, a survey question title and a modal message title.
 Read off the pixels: each ink band is one line, and its horizontal extent is that line's width.

 THE CONTROL is the same title, same width, with no `text_wrap`. iOS's own line breaking already moves a lone last word's
 neighbour down with it ("Take control of / every dollar" at every width from 206 to 344), so a title of five words never
 shows an orphan there and cannot be the control. The test searches several titles and widths for a wrap that IS uneven:
 exactly two lines, the second under 55% of the first. It needs three titles at two widths each, so one lucky case proves
 nothing; with fewer it fails as a harness failure rather than passing.
*/
@MainActor
class BalancedWrapHarness: XCTestCase {
    /// Titles whose last two or three words are short, so some width leaves them on a line of their own.
    let titles = ["Take control of every dollar you earn", "Plan every single meal in one go",
                  "Everything you love to read in one app", "Understand your money in a day or so",
                  "Learn something brand new as you go", "Beautiful mornings start at six am",
                  "Sleep better every night of it all", "Finish what you started by the end"]

    /// One line of drawn text: its rows and its horizontal extent, in points.
    struct Line {
        let top: Int
        let bottom: Int
        let minX: CGFloat
        let maxX: CGFloat
        var width: CGFloat { maxX - minX }
    }

    /// The lines of dark ink in `view` drawn `width` points wide at the top left of the phone frame.
    func lines(_ view: AnyView, width: CGFloat) throws -> [Line] {
        let framed = VStack(alignment: .leading, spacing: 0) {
            view.frame(width: width)
            Spacer(minLength: 0)
        }
        .frame(width: PhoneFrameHost.size.width, height: PhoneFrameHost.size.height, alignment: .topLeading)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        let phone = PhoneFrameHost(framed)
        let image = SettledRender.image(of: phone.host.view, size: PhoneFrameHost.size, minimum: 0.2, timeout: 0.3)
        phone.close()
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, h = cg.height
        let scale = CGFloat(w) / PhoneFrameHost.size.width
        var px = [UInt8](repeating: 0, count: w * h * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var found: [Line] = []
        var bandTop = -1, bandMin = Int.max, bandMax = -1, gap = 0
        for y in 0..<h {
            var rowMin = Int.max, rowMax = -1
            for x in 0..<w {
                let i = (y * w + x) * 4
                if px[i] < 100 && px[i + 1] < 100 && px[i + 2] < 100 {
                    rowMin = min(rowMin, x)
                    rowMax = max(rowMax, x)
                }
            }
            if rowMax >= 0 {
                if bandTop < 0 { bandTop = y }
                bandMin = min(bandMin, rowMin)
                bandMax = max(bandMax, rowMax)
                gap = 0
            } else if bandTop >= 0 {
                gap += 1
                // A blank pixel row ends the line: inside one line some glyph always reaches every row, and with the
                // exact line spacing the lines of a large title can sit closer than 3 pt apart.
                if gap >= 1, bandMax - bandMin < Int(24 * scale) {
                    // Not a line of a title: a mark narrower than any word pair (a card's corner, a glyph of its own).
                    bandTop = -1; bandMin = Int.max; bandMax = -1; gap = 0
                } else if gap >= 1 {
                    let x0: CGFloat = CGFloat(bandMin) / scale
                    let x1: CGFloat = CGFloat(bandMax) / scale
                    found.append(Line(top: bandTop, bottom: y - gap, minX: x0, maxX: x1))
                    bandTop = -1; bandMin = Int.max; bandMax = -1; gap = 0
                }
            }
        }
        if bandTop >= 0 {
            let x0: CGFloat = CGFloat(bandMin) / scale
            let x1: CGFloat = CGFloat(bandMax) / scale
            found.append(Line(top: bandTop, bottom: h - 1, minX: x0, maxX: x1))
        }
        return found
    }

    /// The narrowest-last-line ratio of the first two lines.
    func ratio(_ ls: [Line]) -> CGFloat {
        guard ls.count >= 2, ls[0].width > 0 else { return 1 }
        return ls[1].width / ls[0].width
    }

    struct Uneven { let title: String; let width: CGFloat; let plain: [Line] }

    /// Titles and widths at which iOS's own wrap is two uneven lines: up to two widths a title, three titles. The red
    /// control lives here.
    func unevenWraps(_ make: (String, Bool) throws -> AnyView, label: String) throws -> [Uneven] {
        var found: [Uneven] = []
        for title in titles {
            var mine: [Uneven] = []
            var width: CGFloat = 390
            while width >= 220 && mine.count < 2 {
                let plain = try lines(try make(title, false), width: width)
                NSLog("[balanced-wrap-scan] \(label) '\(title)' w=\(Int(width)) widths=\(plain.map { Int($0.width) })")
                if plain.count == 2 && ratio(plain) < 0.55 {
                    mine.append(Uneven(title: title, width: width, plain: plain))
                    width -= 10   // the second width is at least 20 points away
                }
                width -= 10
            }
            if mine.count == 2 { found += mine }
            if found.count == 6 { return found }
        }
        XCTFail("harness: \(label) has \(found.count) uneven two-line wraps, not 6 (three titles at two widths), so the control is too thin")
        return found
    }

    func assertBalances(_ make: (String, Bool) throws -> AnyView, label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        for c in try unevenWraps(make, label: label) {
            let balanced = try lines(try make(c.title, true), width: c.width)
            let before = ratio(c.plain), after = ratio(balanced)
            let what = "\(label) '\(c.title)' at \(Int(c.width)): \(c.plain.map { Int($0.width) }) -> \(balanced.map { Int($0.width) })"
            NSLog("[balanced-wrap] \(what)")
            XCTAssertEqual(balanced.count, 2, "it keeps two lines: \(what)", file: file, line: line)
            XCTAssertGreaterThan(after, 0.6, "its last line is close to its first: \(what)", file: file, line: line)
            XCTAssertGreaterThan(after, before + 0.1, "it is more even than the unset one: \(what)", file: file, line: line)
        }
    }
}

/// The onboarding heading (`field_config.text_wrap`). Decodes from JSON only, so it also runs, red, on the code before.
@MainActor
final class BalancedHeadingWrapRenderTests: BalancedWrapHarness {
    func testAnOnboardingHeadingBalancesItsTwoLines() throws {
        try assertBalances({ title, balanced in
            var raw: [String: Any] = ["id": "h", "type": "heading", "text": title, "level": 1,
                                      "style": ["font_size": 28, "font_weight": 700, "color": "#000000", "alignment": "center"] as [String: Any]]
            if balanced { raw["field_config"] = ["text_wrap": "balance"] }
            let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
            return AnyView(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:])))
        }, label: "heading")
    }
}
