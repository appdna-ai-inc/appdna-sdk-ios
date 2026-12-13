import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 RENDERED in the phone-shaped host: a two-line title that the greedy wrap leaves with one word alone on its
 second line comes out balanced with `text_wrap: "balance"`, on the onboarding heading, a survey question title and a
 modal message title. Read off the pixels: each ink band is one line, and its horizontal extent is that line's width.

 THE CONTROL is the same title, same width, with no `text_wrap`: the test first searches for a width at which the
 greedy wrap gives exactly two lines and a last line under 40% of the first (the orphan the issue describes). If the
 harness cannot produce that orphan, it fails as a harness failure rather than passing on a title that never wrapped.
*/
@MainActor
class BalancedWrapHarness: XCTestCase {
    let title = "Take control of every dollar"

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
                if gap >= 1 {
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

    /// A width at which the GREEDY title is two lines with an orphaned last word. The red control lives here.
    func orphanWidth(_ make: (Bool) throws -> AnyView, label: String) throws -> CGFloat {
        var width: CGFloat = 390
        while width >= 160 {
            let greedy = try lines(try make(false), width: width)
            if greedy.count == 2 && ratio(greedy) < 0.4 {
                NSLog("[balanced-wrap] \(label) greedy at \(width): \(greedy.map { Int($0.width) })")
                return width
            }
            width -= 6
        }
        // What the scan saw, so a harness miss says why.
        for w in stride(from: 390, through: 160, by: -46) {
            let ls = (try? lines(try make(false), width: CGFloat(w))) ?? []
            NSLog("[balanced-wrap-scan] \(label) w=\(w) lines=\(ls.count) widths=\(ls.map { Int($0.width) })")
        }
        XCTFail("harness: no width between 160 and 390 gave \(label) a greedy orphan, so the control cannot be shown")
        return 0
    }

    func assertBalances(_ make: (Bool) throws -> AnyView, label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let width = try orphanWidth(make, label: label)
        guard width > 0 else { return }
        let greedy = try lines(try make(false), width: width)
        let balanced = try lines(try make(true), width: width)
        NSLog("[balanced-wrap] \(label) width=\(width) greedy=\(greedy.map { Int($0.width) }) balanced=\(balanced.map { Int($0.width) })")
        XCTAssertLessThan(ratio(greedy), 0.4, "control: the greedy \(label) leaves one word alone", file: file, line: line)
        XCTAssertEqual(balanced.count, 2, "the balanced \(label) keeps two lines", file: file, line: line)
        XCTAssertGreaterThan(ratio(balanced), 0.6, "the balanced \(label)'s last line is close to its first", file: file, line: line)
    }
}

/// The onboarding heading (`field_config.text_wrap`). Decodes from JSON only, so it also runs, red, on the code before.
@MainActor
final class BalancedHeadingWrapRenderTests: BalancedWrapHarness {
    func testAnOnboardingHeadingBalancesItsTwoLines() throws {
        try assertBalances({ balanced in
            var raw: [String: Any] = ["id": "h", "type": "heading", "text": title, "level": 1,
                                      "style": ["font_size": 28, "font_weight": 700, "color": "#000000", "alignment": "center"] as [String: Any]]
            if balanced { raw["field_config"] = ["text_wrap": "balance"] }
            let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
            return AnyView(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:])))
        }, label: "heading")
    }
}
