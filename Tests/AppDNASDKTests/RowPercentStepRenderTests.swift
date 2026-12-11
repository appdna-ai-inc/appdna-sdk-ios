// RowPercentStepRenderTests.swift
//
// The row-widens-the-step defect, REPRODUCED IN THE REAL STEP CONTAINER.
//
// A generated plan-summary row (a 48px padded icon and an 80% rich text, inside a padded 100% row) resolved its
// percentage against the step column, so the row was wider than the step and the whole step went wide: the heading above
// it started off-screen. `RowPercentFitRenderTests` renders the bare renderer under a fixed frame and cannot see this.
// This test renders what the device renders: the REAL `OnboardingFlowHost` → `ThreeZoneStepLayout` in a key
// window at phone size, settled, and reads the tree.
//
//   - CONTROL: the same step with no rows puts the heading at the step's side inset, and the harness sees it.
//   - the step with the rows puts the heading at the same place, and every row inside the window.
//
// All content is synthetic (`PlanSummaryStepShape`).
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class RowPercentStepRenderTests: XCTestCase {

    private typealias Host = TwoScreenLayoutRenderTests.Host

    override func tearDown() {
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    private func onboarding(_ flow: OnboardingFlowConfig) -> AnyView {
        AnyView(OnboardingFlowHost(
            flow: flow, delegate: nil, eventTracker: nil,
            onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
        ))
    }

    /// The heading's ink box (blue) and the row's painted box (magenta), settled.
    private func layout(rows: Int) throws -> (heading: CGRect, rows: [CGRect], width: CGFloat) {
        var o = PlanSummaryStepShape.Options()
        o.rows = rows   // 0 = the control: heading, subtitle and the bottom zone
        o.animate = false
        // Both are read off the render: the step's scroll content is not published to the accessibility tree here.
        o.lastRowFill = "#FF00FF"
        o.headingColor = "#0000FF"
        let flow = try PlanSummaryStepShape.flow(o)
        let h = Host(onboarding(flow), TwoScreenLayoutRenderTests.phone)
        defer { h.close() }
        h.spin(0.8)
        h.settle()
        let headingFrame = try XCTUnwrap(h.colourBox("#0000FF", tolerance: 40), "rows=\(rows): CONTROL the blue heading is not in the render")
        var rowFrames: [CGRect] = []
        if rows > 0 {
            rowFrames.append(try XCTUnwrap(h.colourBox("#FF00FF", tolerance: 12), "rows=\(rows): CONTROL the magenta row is not in the render"))
        }
        func f(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
        NSLog("%@", "[3154] rows=\(rows) heading x=\(f(headingFrame.minX))..\(f(headingFrame.maxX)) row x=\(rowFrames.map { "\(f($0.minX))..\(f($0.maxX))" }.joined(separator: " ")) window=\(f(h.window.bounds.width))")
        return (headingFrame, rowFrames, h.window.bounds.width)
    }

    func testAPlanSummaryRowKeepsTheStepInsideTheScreen() throws {
        let control = try layout(rows: 0)
        let inset = CGFloat(BlockFullBleed.stepHorizontalInset(screenWidth: Double(control.width)))
        XCTAssertEqual(control.heading.minX, inset, accuracy: 3, "CONTROL: with no rows the heading starts at the step inset \(inset)")
        XCTAssertTrue(control.rows.isEmpty)

        let shaped = try layout(rows: 1)
        XCTAssertEqual(shaped.heading.minX, control.heading.minX, accuracy: 1.5,
                       "the summary row pushed the step sideways: the heading starts at \(shaped.heading.minX), not \(control.heading.minX)")
        let row = try XCTUnwrap(shaped.rows.first)
        XCTAssertGreaterThanOrEqual(row.minX, inset - 1, "the row starts left of the step inset: \(row.minX)")
        XCTAssertLessThanOrEqual(row.maxX, shaped.width - inset + 1, "the row runs past the step's trailing inset: \(row.maxX) of \(shaped.width)")
    }
}
