import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A `segmented_toggle` plans section with `segment_contents: "full"`, RENDERED through the real `PaywallRenderer` in a key
 window (`HostedStep`) and OPERATED (activate = a VoiceOver double-tap, the same action a touch runs): each plan is a
 segment card holding its name, struck original price, price, trial and savings; no price line is drawn under the
 control; tapping a segment selects it, and the CTA buys the segment that was tapped. Pixels too: the authored selected
 fill (#00C853, a green nothing else on the page uses) is drawn on the selected card.
 RED before: the key was not read, so the native picker drew the names only and the selected price under it.
 CONTROL (same file): unset draws no segment card, no trial or savings, and keeps the price line.
 Android twin: `PaywallSegmentContentsRenderTest`; the rule is pinned by `dto_parsing/paywall_segment_contents`.
 Synthetic content only.
*/
@MainActor
final class PaywallSegmentContentsRenderTests: XCTestCase {
    private final class Calls { var bought: [String] = [] }

    private func identifierOf(_ o: NSObject) -> String? {
        let sel = NSSelectorFromString("accessibilityIdentifier")
        guard o.responds(to: sel) else { return nil }
        return o.perform(sel)?.takeUnretainedValue() as? String
    }
    private func segments(_ h: HostedStep) -> [NSObject] {
        h.elements().filter { (identifierOf($0) ?? "").hasPrefix("paywall.plans.segment.") }
    }

    private func paywall(_ extra: String) throws -> (HostedStep, Calls) {
        let json = """
        { "id": "pw_seg", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plan_display_style": "segmented_toggle", "show_savings": true, \(extra) "plans": [
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99", "period": "month",
                "use_store_price": false, "is_default": false, "trial": { "duration_days": 7, "label": "7-day free trial" } },
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99", "period": "year",
                "use_store_price": false, "is_default": true, "original_price_display": "$119.88", "savings_text": "Save 50%" } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let calls = Calls()
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { plan, _ in calls.bought.append(plan.id) },
                                           onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        return (h, calls)
    }

    private func pixels(in h: HostedStep, r: Int, g: Int, b: Int) -> Int {
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var n = 0
        for i in stride(from: 0, to: buf.count, by: 4)
        where abs(Int(buf[i]) - r) < 8 && abs(Int(buf[i + 1]) - g) < 8 && abs(Int(buf[i + 2]) - b) < 8 { n += 1 }
        return n
    }

    func testFullSegmentsHoldPriceTrialAndSavingsAndSelect() throws {
        let (h, calls) = try paywall(##""segment_contents": "full", "selected_bg_color": "#00C853","##)
        defer { h.close() }
        _ = h.wait(HostedStep.lookupTimeout) { self.segments(h).count == 2 }
        let segs = segments(h)
        let text = segs.map { $0.accessibilityLabel ?? "" }
        print("[segment-contents] full segments: \(text)")
        XCTAssertEqual(segs.count, 2, "a card per plan: \(h.labels())")
        XCTAssertTrue(text.contains { $0.contains("Monthly") && $0.contains("$9.99") && $0.contains("7-day free trial") }, "\(text)")
        XCTAssertTrue(text.contains { $0.contains("Annual") && $0.contains("$119.88") && $0.contains("$59.99") && $0.contains("Save 50%") }, "\(text)")
        XCTAssertFalse(h.labels().contains { $0.contains("/ year") }, "no price line under the control: \(h.labels())")
        XCTAssertTrue(segs.contains { $0.accessibilityTraits.contains(.selected) && ($0.accessibilityLabel ?? "").contains("Annual") })
        XCTAssertGreaterThan(pixels(in: h, r: 0x00, g: 0xC8, b: 0x53), 300, "the selected card's authored fill is drawn")
        _ = segs.first { ($0.accessibilityLabel ?? "").contains("Monthly") }?.accessibilityActivate()
        h.spin(0.5)
        XCTAssertTrue(segments(h).contains { $0.accessibilityTraits.contains(.selected) && ($0.accessibilityLabel ?? "").contains("Monthly") },
                      "the tapped segment is selected")
        // The CTA found as `PaywallPurchaseElementsRenderTests` finds it: by its label, a button first, else any element
        // carrying it (an exact label + button trait found nothing on the first iOS hold, so the tap never ran).
        let isCTA: (NSObject) -> Bool = { ($0.accessibilityLabel ?? "").contains("Continue") }
        _ = h.wait(HostedStep.lookupTimeout) { h.elements().contains(where: isCTA) }
        let cta = h.elements().first { isCTA($0) && $0.accessibilityTraits.contains(.button) } ?? h.elements().first(where: isCTA)
        print("[segment-contents] cta found=\(cta != nil) label=\(cta?.accessibilityLabel ?? "-")")
        _ = cta?.accessibilityActivate(); h.spin(0.5)
        _ = h.wait(2) { !calls.bought.isEmpty }
        XCTAssertEqual(calls.bought.last, "m", "the CTA buys the tapped segment's plan")
    }

    func testControlUnsetKeepsTheNamesAndThePriceLine() throws {
        let (h, _) = try paywall("")
        defer { h.close() }
        h.spin(0.5)
        print("[segment-contents] unset labels: \(h.labels())")
        XCTAssertTrue(segments(h).isEmpty, "no segment cards without the opt-in")
        XCTAssertFalse(h.labels().contains { $0.contains("Save 50%") || $0.contains("7-day free trial") }, "\(h.labels())")
        XCTAssertTrue(h.labels().contains { $0.contains("$59.99") }, "the selected price line stays: \(h.labels())")
    }
}
