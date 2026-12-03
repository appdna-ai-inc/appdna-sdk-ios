import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 flows10 v9n looks, RENDERED through the real `ContentBlockRendererView` and read back as pixels. Every test keeps a
 control in the same test: the same block with nothing authored draws what it always drew, so a harness that cannot
 see the colour under test fails rather than passes. Synthetic data only. Mirrors Android `Flows10V9nRenderTest`.
*/
@MainActor
final class Flows10V9nRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 400)

    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels<V: View>(_ view: V) throws -> Pixels {
        var image: UIImage?
        let done = expectation(description: "snapshot")
        let strategy = Snapshotting<AnyView, UIImage>.image(
            layout: .fixed(width: size.width, height: size.height),
            traits: .init(userInterfaceStyle: .light)
        )
        strategy.snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            let ctx = CGContext(
                data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    private func render(_ raw: [[String: Any]], values: [String: Any] = [:]) throws -> some View {
        let data = try JSONSerialization.data(withJSONObject: raw)
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: data)
        return VStack {
            Spacer()
            ContentBlockRendererView(
                blocks: blocks, onAction: { _, _ in },
                toggleValues: .constant([:]), inputValues: .constant(values)
            )
            .padding(24)
            Spacer()
        }
        .frame(width: size.width, height: size.height)
        .background(Color.white)
    }

    /// The bounding box, in points, of the pixels matching `match` (r, g, b).
    private func box(_ r: Pixels, _ match: (UInt8, UInt8, UInt8) -> Bool) -> CGRect? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<r.h {
            for x in 0..<r.w {
                let i = (y * r.w + x) * 4
                if match(r.px[i], r.px[i + 1], r.px[i + 2]) {
                    minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
                }
            }
        }
        guard maxX >= 0 else { return nil }
        let w = CGFloat(maxX - minX + 1) / r.scale
        let h = CGFloat(maxY - minY + 1) / r.scale
        return CGRect(x: CGFloat(minX) / r.scale, y: CGFloat(minY) / r.scale, width: w, height: h)
    }

    /// Whether the pixel at (x, y) points matches.
    private func at(_ r: Pixels, _ x: CGFloat, _ y: CGFloat, _ match: (UInt8, UInt8, UInt8) -> Bool) -> Bool {
        let px = Int(x * r.scale), py = Int(y * r.scale)
        guard px >= 0, px < r.w, py >= 0, py < r.h else { return false }
        let i = (py * r.w + px) * 4
        return match(r.px[i], r.px[i + 1], r.px[i + 2])
    }

    private let magenta: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r > 220 && g < 50 && b > 220 }

    // MARK: radio_unselected_fill_color

    private func select(_ extra: [String: Any]) -> [String: Any] {
        var fc: [String: Any] = ["display_style": "stacked"]
        extra.forEach { fc[$0.key] = $0.value }
        return [
            "id": "s", "type": "input_select", "field_id": "kit", "field_config": fc,
            "field_options": [["id": "a", "label": "Alpha", "value": "a"]],
        ]
    }

    func testAnUnselectedRadioIsASolidDiscInTheAuthoredColour() throws {
        let control = try pixels(render([select([:])]))
        XCTAssertNil(box(control, magenta), "control: nothing magenta without the key")
        let r = try pixels(render([select(["radio_unselected_fill_color": "#FF00FF"])]))
        let disc = try XCTUnwrap(box(r, magenta), "the disc is drawn")
        NSLog("[disc] \(disc)")
        XCTAssertEqual(disc.width, 22, accuracy: 2)
        XCTAssertEqual(disc.height, 22, accuracy: 2)
        XCTAssertTrue(at(r, disc.midX, disc.midY, magenta), "the centre is filled, not a ring")
    }

    // MARK: input_text_align

    private func field(_ type: String, _ extra: [String: Any]) -> [String: Any] {
        var fc: [String: Any] = ["show_prefix_icon": false]
        extra.forEach { fc[$0.key] = $0.value }
        return [
            "id": "f", "type": type, "field_id": "town", "field_placeholder": "Town",
            "field_style": ["placeholder_color": "#FF00FF", "font_size": 20],
            "field_config": fc,
        ]
    }

    func testACentredLocationPlaceholderSitsInTheMiddleOfTheField() throws {
        let control = try XCTUnwrap(box(try pixels(render([field("input_location", [:])])), magenta), "harness: the placeholder is visible")
        XCTAssertLessThan(control.maxX, size.width / 2, "control: the placeholder starts at the leading side")
        let r = try pixels(render([field("input_location", ["input_text_align": "center"])]))
        let centred = try XCTUnwrap(box(r, magenta), "the placeholder is drawn")
        NSLog("[align] control=\(control) centred=\(centred)")
        XCTAssertEqual(centred.midX, size.width / 2, accuracy: 6)
    }

    func testARightAlignedTextPlaceholderEndsAtTheTrailingSide() throws {
        let r = try pixels(render([field("input_text", ["input_text_align": "right"])]))
        let right = try XCTUnwrap(box(r, magenta), "the placeholder is drawn")
        XCTAssertGreaterThan(right.minX, size.width / 2, "right-aligned sits in the trailing half")
    }

    // MARK: orbiting_icons — still orbit, progress line

    func testOrbitLookResolvesStillAndTheLine() {
        XCTAssertEqual(OrbitLook.resolve([:]), .init(still: false, progressLine: false), "control: rotating, no line")
        XCTAssertEqual(OrbitLook.resolve(["orbit_duration_ms": 0]).still, true)
        XCTAssertEqual(OrbitLook.resolve(["show_progress_line": true]).progressLine, true)
    }

    private func orbit(_ extra: [String: Any]) -> [String: Any] {
        var fc: [String: Any] = [
            "size": 260, "orbit_radius": 100, "central_size": 24, "central_bg_color": "#0000FF",
            "ring_color": "#FF00FF", "ring_opacity": 1,
        ]
        extra.forEach { fc[$0.key] = $0.value }
        return [
            "id": "o", "type": "animated_loading", "loading_variant": "orbiting_icons", "text": "",
            "auto_advance": false, "total_duration_ms": 60000, "progress_color": "#00FF00",
            "loading_items": [["label": "Working", "icon_bg_color": "#0000FF", "icon_size": 40, "icon_orbit_angle": 0, "duration_ms": 60000]],
            "field_config": fc,
        ]
    }

    func testAProgressLineIsDrawnAboveTheOrbitOnlyWhenAsked() throws {
        // The ring is magenta too, so the line is told apart by its shape: a 2pt band wider than the 200pt ring.
        let control = try XCTUnwrap(box(try pixels(render([orbit([:])])), magenta), "harness: the magenta ring is visible")
        XCTAssertLessThan(control.width, 230, "control: only the ring, no line")
        let r = try pixels(render([orbit(["show_progress_line": true, "orbit_duration_ms": 0])]))
        let all = try XCTUnwrap(box(r, magenta))
        NSLog("[orbit-line] control=\(control) with=\(all)")
        XCTAssertGreaterThan(all.width, 300, "the line spans the loader's width")
        XCTAssertLessThan(all.minY, control.minY - 10, "…above the orbit")
    }

    // MARK: #2830 orbiting_icons — the line-to-orbit gap (progress_line_gap)

    /// The hub's centre (blue) minus the line's top (magenta), in points, for a loader with a 2pt magenta line, an
    /// invisible ring (ring_opacity 0) and a yellow icon.
    private func lineToHub(_ extra: [String: Any]) throws -> CGFloat {
        var fc: [String: Any] = ["size": 200, "orbit_radius": 80, "central_size": 24, "central_bg_color": "#0000FF",
                                 "ring_color": "#FF00FF", "ring_opacity": 0, "show_progress_line": true, "orbit_duration_ms": 0]
        extra.forEach { fc[$0.key] = $0.value }
        let block: [String: Any] = [
            "id": "o", "type": "animated_loading", "loading_variant": "orbiting_icons", "text": "",
            "auto_advance": false, "total_duration_ms": 60000, "progress_color": "#00FF00",
            "loading_items": [["label": "Working", "icon_bg_color": "#FFFF00", "icon_size": 30, "icon_orbit_angle": 0, "duration_ms": 60000]],
            "field_config": fc,
        ]
        let r = try pixels(render([block]))
        let line = try XCTUnwrap(box(r, magenta), "harness: the magenta line is visible")
        let hub = try XCTUnwrap(box(r, { r, g, b in b > 220 && r < 40 && g < 40 }), "harness: the blue hub is visible")
        return hub.midY - line.minY
    }

    func testProgressLineGapMovesTheOrbitAwayFromTheLine() throws {
        let control = try lineToHub([:])
        // 2pt line + 20pt spacing + half the 200pt box.
        XCTAssertEqual(control, 122, accuracy: 3, "control: the default 20pt gap")
        let gapped = try lineToHub(["progress_line_gap": 58])
        XCTAssertEqual(gapped - control, 38, accuracy: 2, "the gap adds 38pt between the line and the orbit")
    }

    // MARK: social_login — an envelope on the email provider

    private func social(_ email: [String: Any]) -> [String: Any] {
        var p: [String: Any] = ["type": "email", "label": "Continue with Email", "enabled": true, "text_color": "#FF00FF"]
        email.forEach { p[$0.key] = $0.value }
        return ["id": "sl", "type": "social_login", "button_style": "outlined", "providers": [p]]
    }

    func testTheEmailProviderDrawsAnEnvelopeOnlyWhenAsked() throws {
        let control = try XCTUnwrap(box(try pixels(render([social([:])])), magenta), "harness: the magenta label is visible")
        let r = try pixels(render([social(["show_icon": true])]))
        let with = try XCTUnwrap(box(r, magenta))
        NSLog("[email-mark] control=\(control) with=\(with)")
        // The envelope (≈20pt + 10pt spacing) leads the centred label, so the magenta run starts further left.
        XCTAssertLessThan(with.minX, control.minX - 10, "the envelope is drawn before the label")
        XCTAssertEqual(SocialProviderGlyph.resolve(type: "email", showIcon: nil), "none", "control: email has no glyph by default")
    }

    // MARK: cta_unmet_display — hidden until a pick

    private func gated(_ extra: [String: Any]) -> [[String: Any]] {
        var fc: [String: Any] = ["cta_dependencies": [["block_id": "s", "condition": "answered"]]]
        extra.forEach { fc[$0.key] = $0.value }
        return [
            [
                "id": "s", "type": "input_select", "field_id": "kit",
                "field_config": ["display_style": "stacked", "selection_indicator": "none"],
                "field_options": [["id": "a", "label": "Alpha", "value": "a"]],
            ],
            ["id": "go", "type": "button", "text": "Continue", "bg_color": "#FF00FF", "text_color": "#FFFFFF", "field_config": fc],
        ]
    }

    private let magentaCast: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in Int(r) - Int(g) > 40 && Int(b) - Int(g) > 40 }

    func testAHiddenUntilMetButtonIsNotDrawnUntilThePick() throws {
        let control = try XCTUnwrap(box(try pixels(render(gated([:]))), magentaCast), "control: the inactive button is drawn")
        NSLog("[cta-hidden] control=\(control)")
        XCTAssertNil(box(try pixels(render(gated(["cta_unmet_display": "hidden"]))), magentaCast), "hidden: nothing of it is drawn")
        let picked = try pixels(render(gated(["cta_unmet_display": "hidden"]), values: ["kit": "a"]))
        XCTAssertNotNil(box(picked, magenta), "picked: the button is drawn, active")
    }

    // MARK: cta_disabled_text_color — the inactive label's ink

    /// A grey disabled fill and a white label; the disabled ink is magenta, so it is the only magenta on screen.
    private func greyGated(_ extra: [String: Any]) -> [[String: Any]] {
        var raw = gated(["cta_disabled_bg_color": "#808080"].merging(extra) { $1 })
        raw[1]["bg_color"] = "#202020"
        return raw
    }

    func testAnInactiveButtonDrawsItsLabelInTheDisabledInkUntilThePick() throws {
        XCTAssertNil(box(try pixels(render(greyGated([:]))), magenta), "control: unset, the label keeps its own (white) colour")
        let inked = try XCTUnwrap(box(try pixels(render(greyGated(["cta_disabled_text_color": "#FF00FF"]))), magenta),
                                  "inactive: the label is drawn in the disabled ink")
        NSLog("[cta-disabled-ink] label box=\(inked)")
        XCTAssertNil(box(try pixels(render(greyGated(["cta_disabled_text_color": "#FF00FF"]), values: ["kit": "a"])), magenta),
                     "picked: active again, the label is back in its own colour")
    }

    // MARK: social_login — provider_layout icon_row

    private func socialRow(_ fc: [String: Any]) -> [String: Any] {
        [
            "id": "sr", "type": "social_login", "button_style": "filled", "spacing": 16, "field_config": fc,
            "providers": [
                ["type": "facebook", "label": "Facebook", "enabled": true, "bg_color": "#FF00FF"],
                ["type": "google", "label": "Google", "enabled": true, "bg_color": "#FF00FF"],
            ],
        ]
    }

    func testAnIconRowDrawsRoundIconOnlyButtonsSideBySide() throws {
        let control = try XCTUnwrap(box(try pixels(render([socialRow([:])])), magenta), "harness: the magenta buttons are visible")
        XCTAssertGreaterThan(control.width, 300, "control: full-width buttons")
        let r = try pixels(render([socialRow(["provider_layout": "icon_row", "icon_button_size": 48])]))
        let row = try XCTUnwrap(box(r, magenta), "the icon buttons are drawn")
        NSLog("[icon-row] control=\(control) row=\(row)")
        XCTAssertEqual(row.height, 48, accuracy: 2, "48pt circles")
        XCTAssertEqual(row.width, 48 * 2 + 16, accuracy: 3, "two circles 16pt apart")
        XCTAssertEqual(row.midX, size.width / 2, accuracy: 3, "centred")
        XCTAssertFalse(at(r, row.minX + 2, row.minY + 2, magenta), "round: the bounding box corner is outside the circle")
    }
}

