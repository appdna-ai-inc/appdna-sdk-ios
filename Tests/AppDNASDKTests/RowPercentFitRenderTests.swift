import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2750 — RENDERED, through the real `ContentBlockRendererView`: a padded result row of a 32px icon, a `36%` label
 and a `52%` value (the shape a generated summary step writes) stays inside the step. It used to resolve the
 percentages against the step column, so the row was wider than the step and pushed the whole step left: the heading
 above it started off-screen ("lex's plan"). THE CONTROL: the same heading with no row starts at the step's padding,
 so a harness that could not see the heading fails the control, not the assertion.
*/
/*
 🔴 KNOWN LIMIT (G11, 8 Dec 2026): this harness does NOT reproduce #2750. Run against the launch tip 8d873f0255 (without
 the fix) both layout tests PASS, because the fixed `.frame(width:)` around the renderer hides the overflow. Two
 replacements were tried on the Mac: the step's ScrollView container (one-pass snapshot and a settled key-window
 render) reads the heading at 0.0 on the launch tip AND on the fix, while the device walk of the same flow shows the
 fix keeps the step inside the screen. The #2750 iOS proof is that device before/after
 (scratch-keep/launch/paid-1207/g11/fix2750/s15-before-after.png); a discriminating render test needs the real step
 container: that is `RowPercentStepRenderTests` (#3154), which renders the real `OnboardingFlowHost` and goes red on the
 launch tip. These tests stay as regression checks of the shared rule and of the fixed-width case.
*/
@MainActor
final class RowPercentFitRenderTests: XCTestCase {
    private let size = CGSize(width: 330, height: 260)

    private func leftmostInk(_ blocks: [[String: Any]]) throws -> CGFloat {
        let decoded = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: blocks))
        let view = ContentBlockRendererView(blocks: decoded, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16).frame(width: size.width, height: size.height, alignment: .top).background(Color.white)
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = CGFloat(cg.width) / size.width
        // the heading band: the top 50pt (the heading is the first block)
        let band = Int(50 * scale)
        var minX = cg.width
        for y in 0..<min(band, cg.height) {
            for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if px[i] < 90 && px[i + 1] < 90 && px[i + 2] < 90 { minX = min(minX, x); break }
            }
        }
        return CGFloat(minX) / scale
    }

    private let heading: [String: Any] = ["id": "h", "type": "heading", "text": "Your plan is ready", "style": ["color": "#000000"]]
    private let row: [String: Any] = [
        "id": "r", "type": "row", "row_child_fill": false, "row_distribution": "start",
        "block_style": ["background_color": "#F3F7F5", "border_radius": 16, "padding_top": 16, "padding_bottom": 16, "padding_left": 16, "padding_right": 16],
        "children": [
            ["id": "i", "type": "icon", "icon_ref": ["library": "lucide", "name": "users", "color": "#1E6B4E"], "icon_size": 24, "element_width": "32px"],
            ["id": "l", "type": "text", "text": "Household costs", "element_width": "36%", "style": ["color": "#58655F"]],
            ["id": "v", "type": "text", "text": "Just me, My partner", "element_width": "52%", "style": ["color": "#58655F", "alignment": "right"]],
        ],
    ]

    func testAPercentageRowStaysInsideTheStep() throws {
        let control = try leftmostInk([heading])
        XCTAssertEqual(control, 16, accuracy: 3, "control: the heading alone starts at the step padding (the harness sees it)")
        let withRow = try leftmostInk([heading, row])
        XCTAssertEqual(withRow, control, accuracy: 1.5, "the row pushed the step sideways: heading starts at \(withRow) vs \(control)")
    }

    /// G11 run 4, screen 15 (8 Dec 2026): the generated plan-summary row. A 100% row of element_height 72 with 16 padding,
    /// a 48px icon padded 12, and an 80% two-paragraph rich text with margin_left 12. 48 + 12 + 80% + 32 of padding
    /// overflows the row; on iOS the step went wide ("lex's plan") and the answer line was not on screen.
    private let summaryRow: [String: Any] = [
        "id": "s", "type": "row", "row_child_fill": false, "row_distribution": "start", "vertical_align": "center",
        "element_width": "100%", "element_height": "72",
        "block_style": ["background_color": "#F3F7F5", "border_radius": 16, "padding_top": 16, "padding_bottom": 16, "padding_left": 16, "padding_right": 16],
        "children": [
            ["id": "si", "type": "icon", "icon_ref": ["library": "lucide", "name": "flag", "color": "#1E6B4E"], "icon_size": 24, "element_width": "48px",
             "block_style": ["padding_top": 12, "padding_bottom": 12, "padding_left": 12, "padding_right": 12, "background_color": "#E6F0EB", "border_radius": 24]],
            ["id": "st", "type": "rich_text", "element_width": "80%", "block_style": ["margin_left": 12],
             "markdown_content": "Synthetic label\n\n**Synthetic answer**", "style": ["color": "#000000", "font_size": 15, "line_height": 1.3]],
        ],
    ]

    func testTheGeneratedSummaryRowStaysInsideTheStep() throws {
        let control = try leftmostInk([heading])
        XCTAssertEqual(control, 16, accuracy: 3, "control: the heading alone starts at the step padding (the harness sees it)")
        let withRow = try leftmostInk([heading, summaryRow])
        NSLog("[row-percent] summary row: heading starts at \(withRow) (control \(control))")
        XCTAssertEqual(withRow, control, accuracy: 1.5, "the summary row pushed the step sideways: heading starts at \(withRow) vs \(control)")
    }

    func testTheSharedRuleShrinksPercentagesThatDoNotFit() {
        // 0.36 + 0.52 of 330 plus 48 reserved does not fit: both shrink by one factor and fill the rest exactly
        let c = rowPercentContainer(inner: 330, reserved: 48, fractionSum: 0.88)
        XCTAssertEqual(0.36 * c + 0.52 * c + 48, 330, accuracy: 0.01)
        XCTAssertEqual(rowPercentContainer(inner: 500, reserved: 48, fractionSum: 0.88), 500)
        XCTAssertEqual(rowPercentContainer(inner: 0, reserved: 48, fractionSum: 0.88), 0)
    }
}
