import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// Runs INSIDE the host app, as a VoiceOver user meets it: a `carousel_cards` paywall with page dots off (the default)
/// still exposes its page control ("Plan", "n of m"), and an increment, VoiceOver's swipe up, pages the cards.
/// THE CONTROL: with `show_page_dots: true` the drawn dots are that control.
@MainActor
final class CardPagerVoiceOverHostedTests: XCTestCase {
    private static func enableAccessibility() {
        typealias SetEnabled = @convention(c) (Int32) -> Void
        guard let lib = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
              let sym = dlsym(lib, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(sym, to: SetEnabled.self)(1)
    }

    private static func tree(_ root: NSObject) -> [NSObject] {
        var out: [NSObject] = [], seen = Set<ObjectIdentifier>()
        func walk(_ o: NSObject, _ depth: Int) {
            guard depth < 200, seen.insert(ObjectIdentifier(o)).inserted else { return }
            out.append(o)
            let n = o.accessibilityElementCount()
            if n != NSNotFound, n > 0 { for i in 0..<n { if let e = o.accessibilityElement(at: i) as? NSObject { walk(e, depth + 1) } } }
            for e in o.accessibilityElements ?? [] { if let e = e as? NSObject { walk(e, depth + 1) } }
            if let v = o as? UIView { for s in v.subviews { walk(s, depth + 1) } }
        }
        walk(root, 0)
        return out
    }

    private func pager(dots: Bool) throws -> (UIWindow, () -> NSObject?) {
        Self.enableAccessibility()
        let d = dots ? ##""show_page_dots": true,"## : ""
        let json = ##"{ "id": "pw_pager", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [ { "id": "p", "type": "plans", "config": { "plan_display_style": "carousel_cards", "## + d
            + ##" "plans": [ { "id": "a", "product_id": "s.a", "label": "Plan One", "price_display": "$1", "is_default": true, "use_store_price": false }, { "id": "b", "product_id": "s.b", "label": "Plan Two", "price_display": "$2", "use_store_price": false }, { "id": "c", "product_id": "s.c", "label": "Plan Three", "price_display": "$3", "use_store_price": false } ] } }, { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] }, "cta": { "text": "Continue" } }"##
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let host = UIHostingController(rootView: PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {},
                                                                 onDismiss: { _ in }).frame(width: 393, height: 852))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window.rootViewController = host
        window.makeKeyAndVisible()
        let find = { () -> NSObject? in
            Self.tree(host.view).first { ($0 as? UIAccessibilityIdentification)?.accessibilityIdentifier == "paywall.plans.card_pager" || ($0.accessibilityLabel == "Plan" && ($0.accessibilityValue ?? "").contains(" of ")) }
        }
        return (window, find)
    }

    private func wait(_ cond: () -> Bool) {
        let end = Date().addingTimeInterval(8)
        while Date() < end && !cond() { Self.enableAccessibility(); RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
    }

    private func pages(dots: Bool) throws -> [String] {
        let (window, find) = try pager(dots: dots)
        defer { window.isHidden = true }
        wait { find() != nil }
        let control = try XCTUnwrap(find(), "dots \(dots): the page control is published to VoiceOver")
        var values = [control.accessibilityValue ?? ""]
        control.accessibilityIncrement()
        wait { (find()?.accessibilityValue ?? "") != values[0] }
        values.append(find()?.accessibilityValue ?? "")
        find()?.accessibilityIncrement()
        wait { (find()?.accessibilityValue ?? "") != values[1] }
        values.append(find()?.accessibilityValue ?? "")
        find()?.accessibilityDecrement()
        wait { (find()?.accessibilityValue ?? "") != values[2] }
        values.append(find()?.accessibilityValue ?? "")
        NSLog("[g10-pager-vo] dots=\(dots) values=\(values)")
        return values
    }

    func testVoiceOverPagesTheCardsWithTheDotsOff() throws {
        XCTAssertEqual(try pages(dots: true), ["1 of 3", "2 of 3", "3 of 3", "2 of 3"], "CONTROL: the drawn dots are the page control")
        XCTAssertEqual(try pages(dots: false), ["1 of 3", "2 of 3", "3 of 3", "2 of 3"], "dots off: the page control is still there and pages the cards")
    }
}
