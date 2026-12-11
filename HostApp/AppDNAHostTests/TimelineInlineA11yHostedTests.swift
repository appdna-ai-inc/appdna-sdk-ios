import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// Runs INSIDE the host app, where a paywall's scrolling body is published to the accessibility tree (the SPM package
/// test host publishes only the pinned CTA and the close control, on every SDK version, so this claim cannot be read
/// there). `title_inline: true` on an icon-disc timeline reads to VoiceOver as ONE paragraph, "Today: Everything opens.";
/// THE CONTROL: unset, the title is a text of its own.
@MainActor
final class TimelineInlineA11yHostedTests: XCTestCase {
    /// Turns the accessibility runtime's automation switch on in this process, as a VoiceOver or XCUITest client does;
    /// with it off, nothing is published to read (the package suite's `A11yAutomation` does the same).
    private static func enableAccessibility() {
        typealias SetEnabled = @convention(c) (Int32) -> Void
        guard let lib = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
              let sym = dlsym(lib, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(sym, to: SetEnabled.self)(1)
    }

    private func labels(titleInline: Bool) throws -> [String] {
        Self.enableAccessibility()
        let extra = titleInline ? ##""title_inline": true,"## : ""
        let timeline = ##"{ "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "## + extra
            + ##" "items": [ { "title": "Today:", "subtitle": "Everything opens.", "icon": "lock" } ] } }"##
        let json = ##"{ "id": "pw_tl", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [ "##
            + timeline + ##", { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] }, "##
            + ##""cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }"##
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let host = UIHostingController(rootView: PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {},
                                                                 onDismiss: { _ in }).frame(width: 393, height: 852))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        var found: [String] = []
        let end = Date().addingTimeInterval(8)
        repeat {
            Self.enableAccessibility()
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            found = Self.tree(host.view).compactMap(\.accessibilityLabel)
        } while Date() < end && !found.contains(where: { $0.contains("Today") })
        return found
    }

    /// Every accessibility element under `root`, depth first.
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

    func testTitleInlineReadsAsOneParagraph() throws {
        let control = try labels(titleInline: false)
        XCTAssertTrue(control.contains("Today:"), "CONTROL: unset, the title is its own text: \(control)")
        let inline = try labels(titleInline: true)
        XCTAssertTrue(inline.contains { $0.contains("Today: Everything opens.") }, "one paragraph: \(inline)")
        XCTAssertFalse(inline.contains("Today:"), "the title is no longer a text of its own: \(inline)")
    }
}
