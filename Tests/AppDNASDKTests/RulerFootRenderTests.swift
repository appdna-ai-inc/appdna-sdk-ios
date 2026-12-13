import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 The measurement ruler as the console's `MRuler` draws it. The band (`ruler_fill_color`, green) is
 max(56, major tick (+16 with numbers), needle) tall; the ticks (magenta) stand on its foot; the needle (blue) hangs from
 its top; the selected column's centre is under the needle, so no tick line stands beside it. Rendered in a live window
 (the tape scrolls to its value on appear) and read as pixels. The authored shape is the walked one: tick 1 x 30 / 50,
 pitch 9, needle 2 x 70, no numbers.
*/
@MainActor
final class RulerFootRenderTests: G10RenderCase {
    private let frameSize = CGSize(width: 393, height: 400)

    private func live(_ fc: [String: Any]) throws -> Pixels {
        let raw: [[String: Any]] = [["id": "w", "type": "wheel_picker", "field_id": "weight", "highlight_color": "#0000FF", "field_config": fc]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        let host = UIHostingController(rootView: ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .frame(width: frameSize.width, height: frameSize.height).background(Color.white)
            .environment(\.colorScheme, .light))
        let window = UIWindow(frame: CGRect(origin: .zero, size: frameSize))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        defer { window.isHidden = true }
        let image = UIGraphicsImageRenderer(size: frameSize).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / frameSize.width)
    }

    private func walked(_ extra: [String: Any] = [:]) -> [String: Any] {
        var fc: [String: Any] = [
            "measurement_type": "weight", "measurement_style": "ruler", "measurement_default": 77, "unit_default": "kg",
            "units": [["id": "kg", "label": "kg", "min": 30, "max": 200, "step": 0.1, "decimals": 1, "factor": 1, "offset": 0]],
            "ruler_labels": false, "tick_color": "#FF00FF", "major_tick_color": "#FF00FF", "needle_color": "#0000FF",
            "ruler_fill_color": "#00FF00", "tick_width": 1, "tick_height": 30, "major_tick_height": 50, "major_tick_interval": 10,
            "tick_spacing": 9, "needle_width": 2, "needle_height": 70,
        ]
        extra.forEach { fc[$0.key] = $0.value }
        return fc
    }

    private let green: Match = { r, g, b in r < 40 && g > 200 && b < 40 }
    private let blue: Match = { r, g, b in r < 40 && g < 40 && b > 200 }
    /// A tick over the white half or the green half (1pt ticks antialias, so a loose magenta cast).
    private let tickInk: Match = { r, g, b in Int(r) - Int(g) > 60 && Int(b) - Int(g) > 60 }

    func testTicksStandOnTheFootAndTheNeedleHangsFromTheTop() throws {
        let r = try live(walked())
        let band = try XCTUnwrap(box(r, green), "control: the band is drawn")
        let ticks = try XCTUnwrap(box(r, within: band.insetBy(dx: 0, dy: -30), tickInk), "control: the ticks are drawn")
        // The band's rows across the whole width (the shade stops at the needle, so its own box does not hold it).
        let rows = CGRect(x: 0, y: band.minY, width: frameSize.width, height: band.height)
        let needle = try XCTUnwrap(box(r, within: rows, blue), "control: the needle is drawn")
        NSLog("[g10-ruler] band=\(band) ticks=\(ticks) needle=\(needle)")
        XCTAssertEqual(band.height, 70, accuracy: 1.5, "the band is as tall as the needle (max(56, 50, 70))")
        XCTAssertEqual(ticks.maxY, band.maxY, accuracy: 1.5, "the ticks stand on the band's foot")
        XCTAssertEqual(needle.minY, band.minY, accuracy: 1.5, "the needle hangs from the band's top")
        XCTAssertEqual(needle.height, 70, accuracy: 1.5, "the needle is its authored length")
    }

    func testNoTickStandsBesideTheNeedle() throws {
        let r = try live(walked())
        let band = try XCTUnwrap(box(r, green), "control: the band is drawn")
        let needle = try XCTUnwrap(box(r, within: CGRect(x: 0, y: band.minY, width: frameSize.width, height: band.height), blue), "control: the needle is drawn")
        // The pitch is 9: the nearest neighbour columns are 9pt either side. Inside 3pt of the needle, no tick ink.
        let near = count(r, within: CGRect(x: needle.midX - 3.5, y: band.minY, width: 7, height: band.height), tickInk)
        let neighbour = count(r, within: CGRect(x: needle.midX + 6, y: band.minY, width: 6, height: band.height), tickInk)
        NSLog("[g10-ruler-centre] needle=\(needle) near=\(near) neighbour=\(neighbour)")
        XCTAssertGreaterThan(neighbour, 10, "control: the next column's tick is seen 9pt away")
        XCTAssertLessThan(near, 4, "no tick line beside the needle")
    }

    // MARK: numbers on (the default)

    /// The short ticks and the numbers (`tick_color` cyan), also where they antialias into the white or the green.
    private let cyanInk: Match = { r, g, b in Int(b) - Int(r) > 90 && Int(g) - Int(r) > 90 }

    /// Default tick geometry. Long ticks magenta, short ticks and numbers cyan, selected tick and needle blue; the needle is
    /// only 20 tall, so below it the blue is the selected tick alone.
    private func labelled(unit: String, labels: Bool, fill: Bool) -> [String: Any] {
        var fc: [String: Any] = [
            "measurement_type": "weight", "measurement_style": "ruler", "measurement_default": unit == "kg" ? 70.0 : 156 / 2.20462,
            "unit_default": unit, "ruler_labels": labels, "tick_color": "#00FFFF", "major_tick_color": "#FF00FF",
            "needle_color": "#0000FF", "needle_height": 20,
            "units": [["id": "kg", "label": "kg", "min": 30, "max": 200, "step": 0.5, "decimals": 1, "factor": 1, "offset": 0],
                      ["id": "lbs", "label": "lbs", "min": 66, "max": 441, "step": 1, "decimals": 0, "factor": 2.20462, "offset": 0]],
        ]
        if fill { fc["ruler_fill_color"] = "#00FF00" }
        return fc
    }

    private func row(_ y: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: 0, y: y, width: frameSize.width, height: h) }

    /// All ticks stand on one foot, the numbers are below it with no tick among them, and the selected tick is under the
    /// needle. RED before: the row under a number was under the long ticks only, so the short ones stood 16 lower, beside
    /// the numbers, and a number widened its column, so the selected tick was 5pt right of the needle.
    func testEveryTickStandsOnOneFootAndTheSelectedOneUnderTheNeedle() throws {
        for unit in ["kg", "lbs"] {
            for labels in [true, false] {
                for fill in [false, true] {
                    let what = "\(unit) labels=\(labels) fill=\(fill)"
                    let r = try live(labelled(unit: unit, labels: labels, fill: fill))
                    let long = try XCTUnwrap(box(r, magenta), "control: the long ticks are drawn, \(what)")
                    let foot = long.maxY
                    XCTAssertEqual(long.height, 32, accuracy: 1, "control: one row of long ticks, \(what)")

                    // The rows just above the long ticks' foot hold the short ticks; the rows below it only numbers.
                    let short = try XCTUnwrap(box(r, within: row(foot - 25, 25 + 18), { r, g, b in r < 60 && g > 200 && b > 200 }), "control: short ticks, \(what)")
                    XCTAssertEqual(short.minY, foot - 18, accuracy: 1, "the short ticks are 18 above the long ticks' foot, \(what)")
                    let selected = try XCTUnwrap(box(r, within: row(foot - 12, 10), blue), "control: the selected tick, \(what)")
                    // Between two long ticks, where no number reaches: any ink below the foot is a short tick.
                    var strays = 0, columns = 0
                    // The selected tick is a long one too, drawn in the accent, and has its own number.
                    let longXs = (centres(r, row(foot - 30, 4), magenta) + [selected.midX]).sorted()
                    for (a, b) in zip(longXs, longXs.dropFirst()) where b - a > 50 {
                        strays += count(r, within: CGRect(x: a + 18, y: foot + 1, width: b - a - 36, height: 16), cyanInk)
                        columns += count(r, within: CGRect(x: a + 18, y: foot - 12, width: b - a - 36, height: 10), cyanInk)
                    }
                    XCTAssertGreaterThan(columns, 50, "control: short ticks stand between the long ones, \(what)")
                    XCTAssertEqual(strays, 0, "a short tick stands below the long ticks' foot, \(what)")
                    let numbers = count(r, within: row(foot + 2, 14), cyanInk)
                    if labels { XCTAssertGreaterThan(numbers, 100, "control: the numbers are drawn, \(what)") }
                    else { XCTAssertEqual(numbers, 0, "control: no numbers, \(what)") }

                    if fill {
                        let shade = try XCTUnwrap(box(r, green), "control: the shade is drawn, \(what)")
                        XCTAssertEqual(shade.maxY, foot + (labels ? 16 : 0), accuracy: 1, "the shade covers the numbers' row too, \(what)")
                        XCTAssertEqual(shade.height, 56, accuracy: 1, "the shade is the whole band, \(what)")
                    }

                    let needle = try XCTUnwrap(box(r, within: row(foot - (labels ? 40 : 56), 6), blue), "control: the needle, \(what)")
                    print("[ruler-foot] \(what): long foot=\(foot) short top=\(short.minY) strays=\(strays) numbers=\(numbers) needle x=\(needle.midX) selected x=\(selected.midX)")
                    XCTAssertEqual(selected.midX, needle.midX, accuracy: 1, "the selected tick is under the needle, \(what)")
                }
            }
        }
    }

    /// With numbers on, a needle with no authored length stops clear of the number under it. Its length with numbers off,
    /// and an authored one, stay as they are. RED before: it ended on the number's top edge.
    func testAnUnsetNeedleStopsClearOfTheNumber() throws {
        func blueRun(_ extra: [String: Any], labels: Bool) throws -> (blue: CGRect, foot: CGFloat, r: Pixels) {
            var fc = labelled(unit: "kg", labels: labels, fill: false)
            fc["needle_height"] = nil
            extra.forEach { fc[$0.key] = $0.value }
            let r = try live(fc)
            let foot = try XCTUnwrap(box(r, magenta), "control: the long ticks are drawn").maxY
            // The needle and the selected tick are one blue line here; its end is the lower of the two.
            return (try XCTUnwrap(box(r, within: CGRect(x: frameSize.width / 2 - 4, y: foot - 56, width: 8, height: 80), blue)), foot, r)
        }
        let unset = try blueRun([:], labels: true)
        // Half the digits of "70.0" are left of the middle: look at the number beside the needle's own column.
        let number = try XCTUnwrap(box(unset.r, within: CGRect(x: frameSize.width / 2 - 16, y: unset.foot + 1, width: 32, height: 18), cyanInk), "control: the number is drawn")
        print("[ruler-needle] unset, numbers on: ends \(unset.blue.maxY), foot \(unset.foot), number from \(number.minY)")
        XCTAssertEqual(unset.blue.maxY, unset.foot, accuracy: 0.7, "it stops at the ticks' foot")
        XCTAssertGreaterThanOrEqual(number.minY - unset.blue.maxY, 2, "clear of the number")

        let authored = try blueRun(["needle_height": 46], labels: true)
        XCTAssertEqual(authored.blue.maxY, authored.foot + 6, accuracy: 0.7, "control: an authored length is drawn as authored")
        // Numbers off: the band is 56 and the unset needle 46, so it ends above the tick's foot and starts at the band's top.
        let bare = try blueRun([:], labels: false)
        XCTAssertEqual(bare.blue.minY, bare.foot - 56, accuracy: 0.7)
        XCTAssertEqual(bare.blue.maxY, bare.foot, accuracy: 0.7)
    }

    /// The centres of the separate ink columns in `area`, left to right.
    private func centres(_ r: Pixels, _ area: CGRect, _ match: Match) -> [CGFloat] {
        var out: [CGFloat] = [], start: CGFloat?
        for x in 0..<Int(area.width) {
            let hit = count(r, within: CGRect(x: area.minX + CGFloat(x), y: area.minY, width: 1, height: area.height), match) > 0
            if hit { if start == nil { start = CGFloat(x) } }
            else if let s = start { out.append(area.minX + (s + CGFloat(x)) / 2); start = nil }
        }
        return out
    }
}
