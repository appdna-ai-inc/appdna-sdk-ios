import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2433 — the onboarding / message `comparison_table` block inside the real `ContentBlockRendererView`: it draws the
 paywall's table from `field_config` (headers and feature rows, a text cell in its column). CONTROL: with no columns it
 draws nothing, as the paywall section does. Decode is pinned by `dto_parsing/comparison_table_block`.
*/
@MainActor
final class ComparisonTableBlockRenderTests: XCTestCase {
    private func host(_ fc: String) throws -> HostedStep {
        let json = #"[{ "id": "ct", "type": "comparison_table", "field_config": \#(fc) }]"#
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
        let h = HostedStep(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:])).padding(16))
        h.spin(0.5)
        return h
    }

    func testTheTableDrawsItsHeadersAndRows() throws {
        let h = try host(#"{ "table_columns": [ { "label": "Free" }, { "label": "Premium", "highlighted": true } ], "rows": [ { "feature": "Unlimited plans", "values": ["cross", "check"] }, { "feature": "Offline", "values": ["check", "Pro only"] } ] }"#)
        defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "Premium") }, "labels: \(h.labels())")
        let free = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "Free" }?.accessibilityFrame)
        let pro = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "Premium" }?.accessibilityFrame)
        let feature = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "Unlimited plans" }?.accessibilityFrame)
        let cell = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "Pro only" }?.accessibilityFrame)
        XCTAssertGreaterThan(pro.minX, free.maxX - 1)
        XCTAssertGreaterThan(feature.minY, free.maxY - 1)
        XCTAssertTrue(cell.midX > pro.minX && cell.midX < pro.maxX, "the text cell \(cell) sits under Premium \(pro)")
    }

    func testControlWithoutColumnsNothingIsDrawn() throws {
        let h = try host(#"{ "rows": [ { "feature": "Orphan row", "values": ["check"] } ] }"#)
        defer { h.close() }
        h.spin(0.5)
        XCTAssertFalse(h.has(label: "Orphan row"), "labels: \(h.labels())")
    }
}
