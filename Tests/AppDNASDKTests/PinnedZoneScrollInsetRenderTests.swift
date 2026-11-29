// PinnedZoneScrollInsetRenderTests.swift
//
// A STEP'S BODY CAN ALWAYS BE SCROLLED CLEAR OF ITS PINNED BOTTOM ZONE (#2396).
//
// The report: when an onboarding step's body was taller than the space above the pinned bottom zone
// by LESS than the zone's own height, its last block sat under the pinned button and could not be
// scrolled into view. This pins the layout half of that: the scroll view's bottom inset is the zone's
// height, so its scroll range always reaches the body's end above the zone.
//
// RED CONTROL (run by hand, not kept): pinning the zone with `.overlay(alignment: .bottom)` instead of
// `.safeAreaInset(edge: .bottom)` in `ThreeZoneStepLayout` leaves a 12-point inset, and both sweeps fail
// with the last block ending at 840 against a zone starting at 776 / 655.
//
// What is drawn: the REAL `OnboardingFlowHost` in a real key window at phone size. The step is a
// heading, a spacer of height `H`, and a last text block on a magenta card; the bottom zone is a
// cyan CTA (plus, in the second sweep, two text links, the shape a generated offer screen has).
// `H` is swept across a range wide enough that some samples overflow by less than the zone's
// height, which is the band the defect lived in.
//
// For every sample the scroll view is driven to its real bottom (the same `contentOffset` a finger
// reaches) and the render is read back:
//   - CONTROL: the magenta card is found in the pixels at all — a harness that cannot see the last
//     block would pass the main assertion for the wrong reason — and at least one sample overflows;
//   - no magenta pixel is painted below the CTA's top. The CTA hugs its label (`auto` width), so a
//     card running under the pinned zone still shows beside the button and is caught.
//
// All content is synthetic.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class PinnedZoneScrollInsetRenderTests: XCTestCase {

    private typealias Host = TwoScreenLayoutRenderTests.Host
    private static let magenta = "#FF00FF"
    private static let cyan = "#00FFFF"
    private static let lastText = "Final synthetic line of the body"
    private static let ctaText = "Pinned synthetic action"

    override func tearDown() {
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    private func flow(spacer: Int, links: Bool) throws -> OnboardingFlowConfig {
        let m = Self.magenta, c = Self.cyan, last = Self.lastText, cta = Self.ctaText
        let body = [
            ##"{"id":"h","type":"heading","text":"A synthetic result heading","style":{"font_size":28,"font_weight":700}}"##,
            ##"{"id":"gap","type":"spacer","spacer_height":\##(spacer)}"##,
            ##"{"id":"last","type":"text","text":"\##(last). It runs over a few lines so the card is a realistic height.","style":{"font_size":16,"line_height":1.5,"color":"#000000"},"block_style":{"padding_top":16,"padding_bottom":16,"padding_left":16,"padding_right":16,"border_radius":14,"background_color":"\##(m)"}}"##,
            ##"{"id":"cta","type":"button","text":"\##(cta)","action":"next","zone":"bottom","vertical_align":"bottom","variant":"primary","bg_color":"\##(c)","text_color":"#000000","button_height":56,"element_width":"auto","button_corner_radius":14}"##,
            links ? ##"{"id":"l1","type":"button","text":"Synthetic link one","action":"none","zone":"bottom","vertical_align":"bottom","variant":"text","text_color":"#0000FF"}"## : "",
            links ? ##"{"id":"l2","type":"button","text":"Synthetic link two","action":"none","zone":"bottom","vertical_align":"bottom","variant":"text","text_color":"#0000FF"}"## : "",
        ].filter { !$0.isEmpty }.joined(separator: ",")
        let json = ##"{"id":"inset_probe","name":"Inset probe","version":1,"steps":[{"id":"s_body","type":"custom","config":{"background":{"type":"color","value":"#FFFFFF"},"content_blocks":["##
            + body + #"]}},{"id":"s_end","type":"welcome","config":{"title":"End"}}]}"#
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    private func onboarding(_ flow: OnboardingFlowConfig) -> AnyView {
        AnyView(OnboardingFlowHost(
            flow: flow, delegate: nil, eventTracker: nil,
            onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
        ))
    }

    /// The step's vertical scroll view (scrollable or not — a body that "fits" is the failing case).
    private func stepScroll(_ host: Host) -> UIScrollView? {
        func find(_ v: UIView) -> UIScrollView? {
            if let s = v as? UIScrollView, s.bounds.height > 200, s.bounds.width > 200 { return s }
            for sub in v.subviews { if let f = find(sub) { return f } }
            return nil
        }
        return find(host.host.view)
    }

    private struct Sample {
        let spacer: Int
        let overflow: CGFloat      // body height minus the scroll view's visible height above the zone
        let zoneTop: CGFloat       // the CTA's top, window points
        let magentaBottom: CGFloat // the lowest magenta pixel, window points
    }

    /// Renders one sample, scrolls to the real bottom, and reads it back. Nil fields fail the control.
    private func sample(spacer: Int, links: Bool) throws -> Sample {
        let host = Host(onboarding(try flow(spacer: spacer, links: links)), TwoScreenLayoutRenderTests.phone)
        defer { host.close() }
        let cta = try XCTUnwrap(host.button(Self.ctaText), "H=\(spacer): the pinned CTA is not in the tree; labels \(host.labels())")
        let scroll = try XCTUnwrap(stepScroll(host), "H=\(spacer): no step scroll view")
        // The real bottom a finger reaches: the content's end plus the bottom inset UIKit applies.
        let maxY = max(-scroll.adjustedContentInset.top,
                       scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.setContentOffset(CGPoint(x: 0, y: maxY), animated: false)
        host.spin(0.3)
        host.settle()
        let ctaFrame = host.frame(cta)
        // CONTROL: the harness can SEE the last block's card in the pixels. The CTA hugs its label, so a
        // card that runs under the pinned zone still shows beside it, and its lowest pixel says where it ends.
        let magenta = try XCTUnwrap(host.colourBox(Self.magenta, tolerance: 12),
                                    "CONTROL H=\(spacer): the magenta last block was not found in the render")
        let visible = scroll.bounds.height - scroll.adjustedContentInset.top - scroll.adjustedContentInset.bottom
        let s = Sample(spacer: spacer, overflow: scroll.contentSize.height - visible, zoneTop: ctaFrame.minY,
                       magentaBottom: magenta.maxY)
        NSLog("[2396] links=%d H=%d content=%.1f bounds=%.1f inset(top=%.1f bottom=%.1f) safe(bottom=%.1f) offset=%.1f overflow=%.1f ctaTop=%.1f magentaBottom=%.1f",
              links ? 1 : 0, spacer, scroll.contentSize.height, scroll.bounds.height, scroll.adjustedContentInset.top,
              scroll.adjustedContentInset.bottom, scroll.safeAreaInsets.bottom, scroll.contentOffset.y, s.overflow,
              s.zoneTop, s.magentaBottom)
        return s
    }

    private func sweep(links: Bool, spacers: StrideThrough<Int>) throws {
        var bad: [String] = []
        var inBand = 0
        for h in spacers {
            let s = try sample(spacer: h, links: links)
            if s.overflow > 0 { inBand += 1 }
            if s.magentaBottom > s.zoneTop + 1 {
                bad.append("H=\(h): last block ends at \(Int(s.magentaBottom)), the pinned zone starts at \(Int(s.zoneTop)) (overflow \(Int(s.overflow)))")
            }
        }
        XCTAssertGreaterThan(inBand, 0, "CONTROL: the sweep never made the body overflow, so it proves nothing")
        XCTAssertTrue(bad.isEmpty, "the body's last block is under the pinned zone at the bottom of its scroll:\n" + bad.joined(separator: "\n"))
    }

    /// A single pinned CTA, the result-screen shape.
    func testTheLastBlockScrollsClearOfAPinnedCTA() throws {
        try sweep(links: false, spacers: stride(from: 360, through: 640, by: 20))
    }

    /// A CTA and two text links, the offer-screen shape: a taller zone.
    func testTheLastBlockScrollsClearOfAPinnedCTAAndLinks() throws {
        try sweep(links: true, spacers: stride(from: 300, through: 600, by: 30))
    }
}
