import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// #3470: the pinned group degrades ONE step per measurement of the group it measured. A synthetic paywall whose
/// level-0 group (three tall plans + CTA + an after-CTA trust line + legal) is over the cap, while its level-1 group (the
/// trust line + CTA + legal) is well under it, must settle at level 1: the trust line stays pinned just above the CTA.
/// Before the fix the level-0 group reported its height once more after the step to 1, that stale height stepped the
/// level again to 2, and the trust line went back to the end of the scroll body (the console's review frame, which
/// measures after layout, stayed at 1). NEGATIVE CONTROL: the same trust line authored BEFORE the CTA is returned to
/// the body by level 1, so the "pinned above the CTA" assertion fails for it. All content is synthetic.
@MainActor
final class PinnedDegradeLatchRenderTests: XCTestCase {
    private func json(trustAfterCta: Bool) -> String {
        let plan = { (id: String, label: String) in
            ##"{"id":"\##(id)","product_id":"\##(id)","label":"\##(label)","price_display":"$9.99","subtitle":"A synthetic second line","features":["One","Two"]}"##
        }
        let features = (1...8).map { ##"{"title":"Synthetic feature \##($0)","icon":"check"}"## }.joined(separator: ",")
        let trust = ##"{"id":"trust","type":"guarantee","zone":"bottom","config":{"text":"Synthetic trust line"}}"##
        let cta = ##"{"id":"cta","type":"cta","zone":"bottom","config":{}}"##
        let legal = ##"{"id":"legal","type":"legal","zone":"bottom","config":{"text":"Synthetic legal line."}}"##
        let plans = ##"{"id":"plans","type":"plans","zone":"bottom","config":{"plan_display_style":"vertical_stack","card_padding":28,"plans":["## + plan("a", "Alpha") + "," + plan("b", "Beta") + "," + plan("c", "Gamma") + "]}}"
        let foot = trustAfterCta ? [plans, cta, trust, legal] : [plans, trust, cta, legal]
        return ##"{"id":"pw_degrade","layout":{"type":"stack","background":{"type":"color","value":"#FFFFFF"},"sections":[{"id":"hdr","type":"header","config":{"title":"A synthetic headline"}},{"id":"f","type":"features","config":{"items":["## + features + "]}}," + foot.joined(separator: ",") + ##"]},"cta":{"text":"Start now"}}"##
    }

    private func frames(trustAfterCta: Bool) throws -> (trust: CGRect?, cta: CGRect?) {
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json(trustAfterCta: trustAfterCta).utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(1.5)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Start now") } }
        func f(_ s: String) -> CGRect? { h.elements().first { ($0.accessibilityLabel ?? "").contains(s) }?.accessibilityFrame }
        let r = (f("Synthetic trust line"), f("Start now"))
        NSLog("[degrade-latch] trustAfterCta=\(trustAfterCta) trust=\(String(describing: r.0)) cta=\(String(describing: r.1))")
        return r
    }

    /// Non-throwing, so the control can run it under XCTExpectFailure.
    private func assertPinnedAboveCta(_ fr: (trust: CGRect?, cta: CGRect?), _ label: String) {
        guard let t = fr.trust, let c = fr.cta else { return XCTFail("\(label): trust \(String(describing: fr.trust)) cta \(String(describing: fr.cta))") }
        XCTAssertLessThanOrEqual(t.maxY, c.minY + 1, "\(label): the trust line is not above the CTA (\(t) vs \(c))")
        XCTAssertLessThan(c.minY - t.maxY, 60, "\(label): the trust line is not pinned beside the CTA (\(t) vs \(c))")
    }

    func testAnAfterCtaLineStaysPinnedWhenOneStepIsEnough() throws {
        assertPinnedAboveCta(try frames(trustAfterCta: true), "after-CTA trust line")
    }

    func testControl_aBeforeCtaLineGoesBackToTheBody() throws {
        let fr = try frames(trustAfterCta: false)
        XCTExpectFailure("level 1 returns a before-CTA section to the body") { assertPinnedAboveCta(fr, "before-CTA trust line") }
    }
}
