import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 Full-flow rebuild walk (opt-in): every `<KEY>.json` in `.walk-cov/flows10/` (next to this package) is `{ surface, device }`
 (plus an optional `locale` the frames are drawn in),
 where `device` is the DEVICE copy the console's sync writes for a hand-authored onboarding flow or paywall. It is decoded
 as the SDK decodes the synced entry and drawn by the production renderer in a 393x852 key window. An onboarding flow is
 drawn once per step, inside the real `OnboardingFlowHost` opened at that step (progress, back chevron and chrome as a
 user who walked there sees them): `.walk-cov/flows10/ios/<KEY>-<NN>.png`. A paywall is `.walk-cov/flows10/ios/<KEY>.png`.
 Skips when the directory is absent. Synthetic content only.
*/
@MainActor
final class FlowsWalkTests: XCTestCase {
    private var dir: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".walk-cov/flows10")
    }

    /// The locale a walk file asks its frames to be drawn in: its optional top-level `locale` (`"en_US"`), else the
    /// Mac's. Both SDKs order a date wheel's columns by locale (shared fixture `date_wheel_model`), so a rebuilt
    /// screen whose original was captured in another region than the Mac's drew its wheel in the wrong order. The
    /// value lives in the walk file, next to the flow it describes, so no flow is named here.
    static func walkLocale(_ obj: [String: Any]) -> Locale? {
        guard let id = obj["locale"] as? String, !id.isEmpty else { return nil }
        return Locale(identifier: id)
    }

    private func shoot(_ view: AnyView, locale: Locale?, to url: URL) throws -> [String] {
        let framed = view.environment(\.colorScheme, .light)
        let hosted = PhoneFrameHost(locale.map { AnyView(framed.environment(\.locale, $0)) } ?? AnyView(framed))
        // 1.0 s + at most 0.3 s to settle: past entry animations, inside the shortest auto_advance (1.5 s) of a rebuilt
        // flow, so an auto-advancing step is captured as itself rather than as the step after it.
        hosted.spin(1.0)
        let image = SettledRender.image(of: hosted.host.view, size: PhoneFrameHost.size, minimum: 0.2, timeout: 0.3)
        try image.pngData()?.write(to: url)
        let labels = Array(hosted.labels().prefix(20))
        hosted.close()
        return labels
    }

    func testRenderEveryFlowStep() throws {
        guard FileManager.default.fileExists(atPath: dir.path) else { throw XCTSkip("[flows10] no \(dir.path)") }
        let out = dir.appendingPathComponent("ios")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".json") }.sorted()
        for file in files {
            let key = String(file.dropLast(5))
            let raw = try Data(contentsOf: dir.appendingPathComponent(file))
            guard let obj = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
                  let surface = obj["surface"] as? String, let device = obj["device"] else { continue }
            let data = try JSONSerialization.data(withJSONObject: device)
            let locale = Self.walkLocale(obj)
            switch surface {
            case "paywall":
                let config = try JSONDecoder().decode(PaywallConfig.self, from: data)
                let presentation = ResolvedSurfacePresentation.resolve(config.layout?.presentation, dismissible: config.dismiss?.allowed ?? true)
                let labels = try shoot(AnyView(PresentedSurface(presentation: presentation, greedy: true, fill: .white, onDismiss: {}) {
                    PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
                }), locale: locale, to: out.appendingPathComponent("\(key).png"))
                print("[flows10] \(key) paywall labels=\(labels)")
            case "onboarding":
                let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: data)
                for index in 0..<flow.steps.count {
                    let view = AnyView(OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, initialStepIndex: index,
                                                          onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                                          onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }))
                    let labels = try shoot(view, locale: locale, to: out.appendingPathComponent(String(format: "%@-%02d.png", key, index + 1)))
                    print("[flows10] \(key) step \(index + 1)/\(flow.steps.count) labels=\(labels)")
                }
            default:
                continue
            }
        }
    }

    // MARK: the walk locale reaches the date wheel

    /// The x of the wheel column whose accessibility label is `name`, in a phone-framed step drawn in `locale`.
    private func columnX(_ name: String, locale: Locale?) throws -> CGFloat? {
        let json = #"""
        {"id":"probe","name":"probe","version":1,"settings":{"show_progress":false,"allow_back":false,"dismiss_allowed":false},
         "steps":[{"id":"s1","type":"custom","layout":{"content_blocks":[
           {"id":"d","type":"date_wheel_picker","field_id":"d","picker_mode":"date","default_date_value":"1995-02-18",
            "min_date":"1920-01-01","max_date":"2012-12-31","field_config":{"picker_variant":"wheel"}}]}}]}
        """#
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let host = AnyView(OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, initialStepIndex: 0,
                                              onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                              onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }))
        let framed = host.environment(\.colorScheme, .light)
        let phone = PhoneFrameHost(locale.map { AnyView(framed.environment(\.locale, $0)) } ?? AnyView(framed))
        phone.spin(1.0)
        let match = phone.elements().first { ($0.accessibilityLabel ?? "") == name }
        // The column is a UIView: in a package test (no UIApplication) UIKit leaves its accessibilityFrame at zero, so
        // its place is read from the view itself; a SwiftUI node answers its accessibilityFrame.
        let x = (match as? UIView).map { $0.convert($0.bounds, to: nil).minX } ?? match?.accessibilityFrame.minX
        phone.close()
        return x
    }

    /// A walk file's `locale` orders the date wheel: en_US draws Month left of Day, en_GB draws Day left of Month.
    /// THE CONTROL is en_GB: a harness whose locale never reached the wheel would draw both in the Mac's one order.
    func testTheWalkLocaleOrdersTheDateWheel() throws {
        XCTAssertEqual(Self.walkLocale(["locale": "en_US"])?.identifier, "en_US")
        XCTAssertNil(Self.walkLocale(["locale": ""]), "blank: the Mac's locale")
        XCTAssertNil(Self.walkLocale([:]), "absent: the Mac's locale")
        let us = Locale(identifier: "en_US"), gb = Locale(identifier: "en_GB")
        let usMonth = try XCTUnwrap(try columnX("Month", locale: us), "en_US: the month column is drawn")
        let usDay = try XCTUnwrap(try columnX("Day", locale: us), "en_US: the day column is drawn")
        let gbMonth = try XCTUnwrap(try columnX("Month", locale: gb), "en_GB: the month column is drawn")
        let gbDay = try XCTUnwrap(try columnX("Day", locale: gb), "en_GB: the day column is drawn")
        NSLog("[walk-locale] us month=\(usMonth) day=\(usDay) gb month=\(gbMonth) day=\(gbDay)")
        XCTAssertLessThan(usMonth, usDay, "en_US: month/day/year")
        XCTAssertLessThan(gbDay, gbMonth, "control: en_GB is day/month/year")
    }
}

/**
 A phone-shaped host for whole-screen frames: an iPhone 17 Pro window (402 x 874 pt) whose content sees the phone's
 safe area (59 pt status bar, 34 pt home indicator), as an app's full-screen presentation does.

 `HostedStep` is a bare 393 x 852 window with NO safe area, built for reading a step's controls. Used for
 whole-screen frames it drew every step flush to the top edge, and a step pinned to the bottom (a CTA zone) was
 laid out against a height the captured image did not have, so the CTA came out cut in half at the frame's foot.
 The same flow walked on a simulator in the real host app draws the status-bar inset and the whole CTA above
 the home indicator, so that was the harness, not the SDK. `PhoneFrameHostTests` holds this host to it.
*/
@MainActor
final class PhoneFrameHost {
    static let size = CGSize(width: 402, height: 874)
    static let insets = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
    let host: UIHostingController<AnyView>
    let window: UIWindow

    init<V: View>(_ view: V) {
        _ = A11yAutomation.enabled
        let host = UIHostingController(rootView: AnyView(view))
        let window = UIWindow(frame: CGRect(origin: .zero, size: Self.size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        // A bare test window reports no safe area; add the phone's, minus whatever the window already reports.
        let have = window.safeAreaInsets
        host.additionalSafeAreaInsets = UIEdgeInsets(top: max(0, Self.insets.top - have.top), left: 0,
                                                     bottom: max(0, Self.insets.bottom - have.bottom), right: 0)
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        self.host = host
        self.window = window
        spin(0.4)
    }

    func close() { window.isHidden = true }
    func spin(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
    func elements() -> [NSObject] { A11yTree.read([host.view]) }
    func labels() -> [String] { elements().compactMap(\.accessibilityLabel) }
}

/**
 The phone host draws what a device draws: the content clears the status bar, and a CTA pinned to the bottom sits
 wholly inside the screen and above the home indicator. Red control: the same step in the bare `HostedStep`
 reports where its CTA lands, so the cause of the old cut-off frames is measured, not assumed.
*/
@MainActor
final class PhoneFrameHostTests: XCTestCase {
    private func pinnedStepFlow() throws -> OnboardingFlowConfig {
        let json = #"""
        {"id":"probe","name":"probe","version":1,"settings":{"show_progress":false,"allow_back":false,"dismiss_allowed":false},
         "steps":[{"id":"s1","type":"custom","layout":{"background":{"type":"color","color":"#FFFFFF"},"content_blocks":[
           {"id":"h","type":"heading","text":"Probe heading","style":{"color":"#FF0000","font_size":28}},
           {"id":"cta","type":"button","text":"Probe continue","action":"next","variant":"primary","button_height":56,"zone":"bottom"}]}}]}
        """#
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    private func host(_ flow: OnboardingFlowConfig) -> AnyView {
        AnyView(OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, initialStepIndex: 0,
                                   onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                   onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }).environment(\.colorScheme, .light))
    }

    private func frame(of label: String, in elements: [NSObject]) -> CGRect? {
        // Contains, not equals: SwiftUI may fold a trait word or a sibling into the published label.
        elements.first { ($0.accessibilityLabel ?? "").localizedCaseInsensitiveContains(label) }?.accessibilityFrame
    }

    /// The vertical extent (in points) of pure-red pixels in a render of `view`.
    static func redRows(in view: UIView) -> CGRect? {
        let size = PhoneFrameHost.size
        let img = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { ctx in view.layer.render(in: ctx.cgContext) }
        guard let cg = img.cgImage, let data = cg.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return nil }
        let bpr = cg.bytesPerRow, bpp = cg.bitsPerPixel / 8
        // 32-bit little-endian is BGRA in memory; otherwise RGBA.
        let bgra = cg.bitmapInfo.contains(.byteOrder32Little)
        let (ri, bi) = bgra ? (2, 0) : (0, 2)
        var minY = Int.max, maxY = -1
        for y in 0..<cg.height { for x in 0..<cg.width {
            let i = y * bpr + x * bpp
            if p[i + ri] > 200 && p[i + 1] < 60 && p[i + bi] < 60 { minY = min(minY, y); maxY = max(maxY, y) }
        } }
        guard maxY >= 0 else { return nil }
        return CGRect(x: 0, y: CGFloat(minY), width: size.width, height: CGFloat(maxY - minY + 1))
    }

    func testAPinnedCTASitsAboveTheHomeIndicatorAndTheHeadingClearsTheStatusBar() throws {
        let flow = try pinnedStepFlow()
        let phone = PhoneFrameHost(host(flow))
        phone.spin(1.0)
        let els = phone.elements()
        let cta = try XCTUnwrap(frame(of: "Probe continue", in: els), "CTA not in the tree: \(els.compactMap(\.accessibilityLabel))")
        // The heading is read from its pixels (pure red), not the accessibility tree: a bare test window does not
        // always publish static text, while a device does (a real-host walk's snapshot lists every heading).
        let heading = try XCTUnwrap(Self.redRows(in: phone.host.view), "the red heading is drawn")
        print("[phone-frame] window=\(phone.window.bounds) safe=\(phone.host.view.safeAreaInsets) cta=\(cta) heading=\(heading) screen=\(UIScreen.main.bounds)")
        XCTAssertLessThanOrEqual(cta.maxY, PhoneFrameHost.size.height - PhoneFrameHost.insets.bottom + 0.5, "the CTA reaches into the home indicator or past the screen")
        XCTAssertGreaterThanOrEqual(heading.minY, PhoneFrameHost.insets.top - 0.5, "the heading draws under the status bar")
        phone.close()

        // The old whole-screen host, measured: where its CTA lands against the 852-pt image it captured.
        let bare = HostedStep(host(flow))
        bare.spin(1.0)
        let bareEls = bare.elements()
        let bareCta = frame(of: "Probe continue", in: bareEls)
        print("[phone-frame] bare window=\(bare.window.bounds) safe=\(bare.host.view.safeAreaInsets) cta=\(String(describing: bareCta)) windowScene=\(bare.window.windowScene != nil)")
        bare.close()
    }
}

