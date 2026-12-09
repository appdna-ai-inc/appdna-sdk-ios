// PlanSummaryBottomZoneReachRenderTests.swift
//
// #3155 — THE LAST ROW OF A GENERATED PLAN SUMMARY SCROLLS CLEAR OF THE PINNED BOTTOM ZONE.
//
// Found on a device walk (G11, 8 Dec 2026): a plan-summary step of five rows had its fifth row under the pinned bottom
// zone (a short text and a full-width CTA), and swiping the list changed nothing. Android scrolls the row into view.
//
// What is drawn: the REAL `OnboardingFlowHost` in a real key window at phone size, with the device's safe area (status
// bar and home indicator) and without it. The step is `PlanSummaryStepShape` — the generated shape, synthetic text —
// whose last row is filled magenta so the render shows where it ends. For each case the step's scroll view is driven to
// its real bottom (the offset a finger reaches) and read back:
//   - CONTROL: the magenta row is in the pixels, and the CTA is in the tree;
//   - the magenta row ends above the bottom zone's top (the bridge text's top, else the CTA's).
// Variants take one property of the shape away at a time, so a failure names what triggers it.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class PlanSummaryBottomZoneReachRenderTests: XCTestCase {

    private typealias Host = TwoScreenLayoutRenderTests.Host
    private static let magenta = "#FF00FF"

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

    private func allScrolls(_ v: UIView) -> [UIScrollView] {
        var out: [UIScrollView] = []
        if let s = v as? UIScrollView { out.append(s) }
        for sub in v.subviews { out += allScrolls(sub) }
        return out
    }

    private struct Reading {
        let zoneTop: CGFloat
        let rowBottom: CGFloat
        let detail: String
    }

    /// Renders the shape, scrolls the step to its real bottom, and reads where the last row ends against the zone.
    private func read(_ name: String, _ o: PlanSummaryStepShape.Options, safeArea: Bool) throws -> Reading {
        var opts = o
        opts.lastRowFill = Self.magenta
        let h = Host(onboarding(try PlanSummaryStepShape.flow(opts)), TwoScreenLayoutRenderTests.phone)
        defer { h.close() }
        if safeArea {
            // An iPhone's insets: the status bar and the home indicator.
            h.host.additionalSafeAreaInsets = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
            h.host.view.setNeedsLayout(); h.host.view.layoutIfNeeded()
        }
        h.spin(1.2)   // past the rows' entrance animations
        h.settle()
        let cta = try XCTUnwrap(h.button(PlanSummaryStepShape.ctaText), "\(name): CONTROL the CTA is not in the tree; labels \(h.labels())")
        let ctaFrame = h.frame(cta)
        let bridgeTop = o.bridgeText ? h.element(containing: PlanSummaryStepShape.bridgeText).map { h.frame($0).minY } : nil
        let zoneTop = min(ctaFrame.minY, bridgeTop ?? .greatestFiniteMagnitude)

        let scrolls = allScrolls(h.host.view).filter { $0.bounds.height > 200 && $0.bounds.width > 200 }
        let scroll = try XCTUnwrap(scrolls.first, "\(name): no step scroll view")
        func f(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
        func describe(_ s: UIScrollView) -> String {
            let fr = s.convert(s.bounds, to: h.window)
            return "frame(y=\(f(fr.minY)) h=\(f(fr.height))) content=\(f(s.contentSize.height)) inset(top=\(f(s.adjustedContentInset.top)) bottom=\(f(s.adjustedContentInset.bottom))) offset=\(f(s.contentOffset.y)) scrollEnabled=\(s.isScrollEnabled)"
        }
        let before = describe(scroll)
        let maxY = max(-scroll.adjustedContentInset.top,
                       scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.setContentOffset(CGPoint(x: 0, y: maxY), animated: false)
        h.spin(0.4)
        h.settle()
        let magenta = try XCTUnwrap(h.colourBox(Self.magenta, tolerance: 12), "\(name): CONTROL the magenta last row was not found in the render")
        let detail = "[3155] \(name) safe=\(safeArea) zoneTop=\(f(zoneTop)) (cta \(f(ctaFrame.minY)) bridge \(bridgeTop.map(f) ?? "-")) magenta(y=\(f(magenta.minY))..\(f(magenta.maxY))) "
            + "scrolls=\(scrolls.count) before{\(before)} after{\(describe(scroll))}"
        NSLog("%@", detail)
        return Reading(zoneTop: zoneTop, rowBottom: magenta.maxY, detail: detail)
    }

    private func check(_ name: String, _ o: PlanSummaryStepShape.Options, safeArea: Bool, file: StaticString = #filePath, line: UInt = #line) throws {
        let r = try read(name, o, safeArea: safeArea)
        XCTAssertLessThanOrEqual(r.rowBottom, r.zoneTop + 1,
                                 "\(name): at the bottom of its scroll the last row ends at \(Int(r.rowBottom)), under the bottom zone at \(Int(r.zoneTop))\n\(r.detail)",
                                 file: file, line: line)
    }

    /// The generated shape on a phone with its safe area: the case the device walk found.
    func testTheLastPlanRowScrollsClearOfTheBottomZone() throws {
        try check("shape", .init(), safeArea: true)
    }

    func testTheLastPlanRowScrollsClearWithoutASafeArea() throws {
        try check("shape-nosafe", .init(), safeArea: false)
    }

    /// One property at a time, so a failure names what triggers it.
    func testVariantsNameTheTrigger() throws {
        var noAnim = PlanSummaryStepShape.Options(); noAnim.animate = false
        var topZone = PlanSummaryStepShape.Options(); topZone.rowAlign = nil
        var noHeight = PlanSummaryStepShape.Options(); noHeight.rowHeight = nil
        var ctaOnly = PlanSummaryStepShape.Options(); ctaOnly.bridgeText = false
        var centreOnly = PlanSummaryStepShape.Options(); centreOnly.heading = false
        var six = PlanSummaryStepShape.Options(); six.rows = 6
        for (n, o) in [("no-animation", noAnim), ("rows-top-zone", topZone), ("no-row-height", noHeight),
                       ("cta-only", ctaOnly), ("centre-only", centreOnly), ("six-rows", six)] {
            try check(n, o, safeArea: true)
        }
    }
}
