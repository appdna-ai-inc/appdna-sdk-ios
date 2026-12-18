// HostedStep.swift
//
// Hosts a SwiftUI view in a real key window and reads or taps it through the accessibility tree. In a file of its own
// because the host app's test bundle (HostApp, AppDNAHostTests) compiles it too.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// Turns on the accessibility runtime so SwiftUI publishes its element tree to a hosted view, as the
/// accessibility-snapshot tools do; the tree is otherwise empty in a unit test.
///
/// 🔴 The switch is SIMULATOR-WIDE, not per process: it is `AutomationEnabled` in the simulator's
/// `com.apple.Accessibility` domain. Another process on the same simulator — an XCUITest runner opening
/// or closing its session — can turn it off in the middle of a test, and SwiftUI then stops publishing
/// the tree: every label read comes back `[]` and a render test fails as "no button for Continue".
/// Turning it on once per process was not enough, so it is re-asserted before every read
/// (`HostedStep.elements()`), and `enabled` re-asserts on every access.
enum A11yAutomation {
    private typealias SetEnabled = @convention(c) (Int32) -> Void
    private typealias GetEnabled = @convention(c) () -> UInt8
    private static let lib = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW)
    private static let setter: SetEnabled? = lib.flatMap { dlsym($0, "_AXSSetAutomationEnabled") }
        .map { unsafeBitCast($0, to: SetEnabled.self) }
    private static let getter: GetEnabled? = lib.flatMap { dlsym($0, "_AXSAutomationEnabled") }
        .map { unsafeBitCast($0, to: GetEnabled.self) }

    /// How often a read found the switch OFF and turned it back on, in this process — named in the
    /// failure message, so an empty tree reads as what it is rather than as a render regression.
    static var timesFoundOff = 0

    /// The switch as this process sees it; nil when the runtime cannot be reached.
    static var isOn: Bool? { getter.map { $0() != 0 } }

    /// Turns the switch on (again). Returns false only when the runtime cannot be reached.
    @discardableResult
    static func ensure() -> Bool {
        guard let setter else { return false }
        setter(1)
        return true
    }

    /// Kept for the call sites that turn it on before hosting their own view. Re-asserts on every access.
    static var enabled: Bool { ensure() }
}

/// The one walk every render test reads a hosted view's accessibility tree with. Called on the main thread,
/// like every render test; not isolated, so a test class that is not `@MainActor` can call it as it walked before.
enum A11yTree {
    /// Every accessibility element under `roots`, depth first, each once — the tree as it is published right now,
    /// with no re-assert and no wait.
    static func raw(_ roots: [NSObject], maxDepth: Int = 60) -> [NSObject] {
        var out: [NSObject] = []
        var seen = Set<ObjectIdentifier>()
        func walk(_ o: NSObject, _ depth: Int) {
            guard depth < maxDepth, seen.insert(ObjectIdentifier(o)).inserted else { return }
            out.append(o)
            let n = o.accessibilityElementCount()
            if n != NSNotFound, n > 0 {
                for i in 0..<n { if let e = o.accessibilityElement(at: i) as? NSObject { walk(e, depth + 1) } }
            }
            for e in o.accessibilityElements ?? [] { if let e = e as? NSObject { walk(e, depth + 1) } }
            if let v = o as? UIView { for s in v.subviews { walk(s, depth + 1) } }
        }
        roots.forEach { walk($0, 0) }
        return out
    }

    /// An element's accessibility identifier. SwiftUI's nodes answer the getter without conforming to
    /// `UIAccessibilityIdentification` in Swift, so an `as?` cast to the protocol is nil for every one of them.
    static func identifier(_ o: NSObject) -> String? {
        let sel = NSSelectorFromString("accessibilityIdentifier")
        guard o.responds(to: sel) else { return nil }
        return o.perform(sel)?.takeUnretainedValue() as? String
    }

    /// A tree with at least one label — what every hosted step publishes when the runtime is on.
    static func hasALabel(_ elements: [NSObject]) -> Bool { elements.contains { $0.accessibilityLabel != nil } }

    /// The tree under `roots`, read the way a test means to read it: the accessibility runtime is re-asserted first,
    /// and when `ready` does not hold — by default, no label at all — it is re-read for up to `timeout` while SwiftUI
    /// publishes the tree. Returns the last read either way; the caller's assertion judges it.
    ///
    /// Why the wait: on a shared simulator, a full-suite run once read EMPTY trees (`labels []`) in tests that pass
    /// alone. That has not been reproduced: not by turning the accessibility automation switch off in-process (the
    /// tree still published its labels), not with another XCUITest runner snapshotting the same simulator, not under
    /// heavy CPU load. So each read that is not ready prints `A11Y-NOT-READY` with the state that could explain it.
    static func read(_ roots: [NSObject], maxDepth: Int = 60, timeout: TimeInterval = 6,
                     until ready: ([NSObject]) -> Bool = A11yTree.hasALabel) -> [NSObject] {
        if A11yAutomation.isOn == false {
            A11yAutomation.timesFoundOff += 1
            // Another process turned the simulator-wide switch off: say so every time, so a run's log counts it.
            print("A11Y-SWITCH-FOUND-OFF before a read (\(A11yAutomation.timesFoundOff) in this process); turned back on")
        }
        A11yAutomation.ensure()
        var out = raw(roots, maxDepth: maxDepth)
        guard !ready(out) else { return out }
        let first = state(roots, out)
        let start = Date()
        let end = start.addingTimeInterval(timeout)
        while Date() < end {
            if A11yAutomation.isOn == false { A11yAutomation.timesFoundOff += 1 }
            A11yAutomation.ensure()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            out = raw(roots, maxDepth: maxDepth)
            if ready(out) { break }
        }
        // Every read that was not ready, with the state that could explain it — read by a person looking at a run on
        // a busy simulator, where another process can take the switch, the key window or the foreground.
        print("A11Y-NOT-READY first[\(first)] then[\(state(roots, out))] recovered=\(ready(out)) "
            + "after=\(Int(Date().timeIntervalSince(start) * 1000))ms")
        return out
    }

    /// The state of the read: the switch, the hosting window (key, hidden), its scene, the app, and the tree's size.
    static func state(_ roots: [NSObject], _ elements: [NSObject]) -> String {
        let window = (roots.first as? UIView)?.window
        let scene = window?.windowScene.map { "\($0.activationState.rawValue)" } ?? "none"
        return "switch=\(A11yAutomation.isOn.map { $0 ? "on" : "OFF" } ?? "?") key=\(window?.isKeyWindow ?? false) "
            + "hidden=\(window?.isHidden ?? true) inWindow=\(window != nil) scene=\(scene) "
            + "app=\(UIApplication.shared.applicationState.rawValue) elements=\(elements.count) "
            + "labels=\(elements.filter { $0.accessibilityLabel != nil }.count)"
    }

    /// Says so when a read came back with no label, with the state of the read, so an empty tree does not read as a
    /// render regression; "" otherwise.
    static func diagnosis(_ elements: [NSObject], roots: [NSObject] = []) -> String {
        guard !hasALabel(elements) else { return "" }
        return " — the accessibility tree has NO label (\(state(roots, elements)); the switch was found off "
            + "\(A11yAutomation.timesFoundOff) time(s) in this process). A render that passes alone and reads empty here "
            + "is the hosting environment, not the view: see the A11Y-NOT-READY lines in the log"
    }
}

@MainActor
final class HostedStep {
    let host: UIViewController
    let window: UIWindow

    /// `size` is the window's: a view framed smaller than the window is centred in it, so a render read from the top-left
    /// corner at the smaller size misses its foot. A test of another phone size passes that size here.
    init<V: View>(_ view: V, size: CGSize = CGSize(width: 393, height: 852)) {
        _ = A11yAutomation.enabled
        let host = UIHostingController(rootView: view.frame(width: size.width, height: size.height))
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        self.host = host
        self.window = window
        spin(0.4)
    }

    func close() { window.isHidden = true }

    /// How long a lookup waits for the element it expects.
    static let lookupTimeout: TimeInterval = 8

    func spin(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// Spins the run loop until `cond` holds, or `timeout` passes.
    @discardableResult
    func wait(_ timeout: TimeInterval = 4, until cond: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if cond() { return true }
            spin(0.05)
        }
        return cond()
    }

    /// Every accessibility element under the host, depth first.
    ///
    /// Re-asserts the accessibility runtime first, and when the tree comes back with no label at all,
    /// waits, bounded, for SwiftUI to publish it. A hosted step always draws some text, so a tree
    /// with no label is never the answer a test means to read.
    func elements() -> [NSObject] { A11yTree.read([host.view]) }

    func labels() -> [String] { elements().compactMap(\.accessibilityLabel) }

    /// Names the cause when the tree is empty, so it does not read as a render regression.
    func treeDiagnosis() -> String { A11yTree.diagnosis(elements(), roots: [host.view]) }

    func has(label: String) -> Bool { labels().contains(label) }

    /// Taps the first element whose label satisfies `match` and that is a button.
    @discardableResult
    func tap(_ what: String, where match: (String) -> Bool) -> Bool {
        // wait for the button, not only for SOME label: on a loaded simulator the tree is published in parts, and
        // a tree with a heading but not yet its button is not the one this tap means to read.
        var hit: NSObject?
        let end = Date().addingTimeInterval(Self.lookupTimeout)
        while true {
            hit = elements().first(where: { e in
                guard let l = e.accessibilityLabel, match(l) else { return false }
                return e.accessibilityTraits.contains(.button)
            })
            if hit != nil || Date() >= end { break }
            spin(0.05)
        }
        guard let e = hit else {
            XCTFail("no button for \(what); labels: \(labels())\(treeDiagnosis())")
            return false
        }
        let ok = e.accessibilityActivate()
        spin(0.2)
        return ok
    }

    /// Types `text` into the first UIKit text field, as a keystroke does: the text, then the
    /// field's own `editingChanged` action.
    func type(_ text: String) {
        func find(_ v: UIView) -> UITextField? {
            if let tf = v as? UITextField { return tf }
            for s in v.subviews { if let f = find(s) { return f } }
            return nil
        }
        guard let tf = find(host.view) else { return XCTFail("no text field") }
        tf.text = text
        // A package test runs with no UIApplication, so `sendActions` dispatches nothing: the field's
        // own editingChanged targets are invoked directly instead.
        for target in tf.allTargets {
            for action in tf.actions(forTarget: target, forControlEvent: .editingChanged) ?? [] {
                _ = (target as NSObject).perform(Selector(action), with: tf)
            }
        }
        spin(0.1)
    }
}
