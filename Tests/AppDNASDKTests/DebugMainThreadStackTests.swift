// DebugMainThreadStackTests.swift
//
// Every surface must render inside the main-thread stack a DEVICE gives an app: 1 MB. The Simulator's main thread has
// 8 MB, so a surface that needs more than a phone has still renders here, and every Simulator walk passes, while a
// Debug build on a real iPhone dies with "Thread stack size exceeded" the moment the surface opens. A Debug (-Onone)
// build keeps a stack slot for every temporary for the whole call, so a large SwiftUI builder (a switch with one arm
// per section, block or question type) has a frame of hundreds of KB, and nested builders add up.
//
// The instrument: the stack below this test is painted with a known pattern, the surface is rendered through its
// REAL renderer in a key window (synchronous layout plus a short run-loop spin, all on the main thread), and the
// lowest byte the render overwrote is the peak. That is a number, not a crash: a regression fails with how far over it
// went. `testTheInstrumentSeesAKnownStackUse` is the negative control: it proves the harness can see a known use.
// The peak includes the 16 KB left unpainted under the caller and SwiftUI's own frames, so it is an upper bound.
//
// Two limits per surface: 768 KB absolute (a device's 1 MB less 256 KB for the host app's own frames), and a ceiling
// of what the surface measured when fixed plus 10%, so a regression fails long before it can reach a phone's limit.
//
// These assertions only mean something in a Debug build, which is how `xcodebuild test` builds the package.
import XCTest
import SwiftUI
import UIKit
import Darwin
@testable import AppDNASDK

/// Peak main-thread stack used while a closure runs, measured by painting the free stack and reading back how much of
/// the paint was overwritten.
enum MainThreadStackProbe {
    private static let paint: UInt8 = 0xA5
    private static let paintWord: UInt64 = 0xA5A5_A5A5_A5A5_A5A5

    @inline(never)
    static func currentStackPointer() -> UInt {
        var marker: UInt8 = 0
        return withUnsafeMutablePointer(to: &marker) { UInt(bitPattern: $0) }
    }

    /// Bytes of stack `body` used below the caller's frame. Main thread only.
    @inline(never)
    static func peakBytes(during body: () -> Void) -> Int { measure(during: body).peak }

    /// The peak, and the deepest call chain the render left behind in the stack it used: every word in the used region
    /// that is a code address in a loaded image, as (depth below the caller, symbol), deepest first. Stale words can
    /// appear too, so this is a diagnostic map, not a backtrace; the distance between two return addresses of one chain
    /// is roughly the frame of the function between them.
    @inline(never)
    static func measure(during body: () -> Void) -> (peak: Int, map: [(depth: Int, symbol: String)]) {
        precondition(Thread.isMainThread, "the probe measures the main thread's stack")
        let thread = pthread_self()
        let top = UInt(bitPattern: pthread_get_stackaddr_np(thread))
        let size = UInt(pthread_get_stacksize_np(thread))
        let floor = (top - size + 64 * 1024 + 7) & ~UInt(7)         // keep clear of the guard page
        let start = currentStackPointer()
        let paintTop = (start - 16 * 1024) & ~UInt(7)                 // below this frame and memset's own
        precondition(paintTop > floor, "no free stack to paint")
        memset(UnsafeMutableRawPointer(bitPattern: floor)!, Int32(paint), Int(paintTop - floor))
        body()
        var p = floor
        while p < paintTop, UnsafePointer<UInt64>(bitPattern: p)!.pointee == paintWord { p += 8 }
        var map: [(depth: Int, symbol: String)] = []
        var q = p
        while q < paintTop {
            let v = UInt(UnsafePointer<UInt64>(bitPattern: q)!.pointee)
            if v > 0x1_0000_0000, let ptr = UnsafeRawPointer(bitPattern: v) {
                var info = Dl_info()
                if dladdr(ptr, &info) != 0, let sname = info.dli_sname, let base = info.dli_saddr,
                   v > UInt(bitPattern: base), v - UInt(bitPattern: base) < 64 * 1024 {
                    let image = info.dli_fname.map { String(cString: $0).split(separator: "/").last.map(String.init) ?? "" } ?? ""
                    let name = image + " " + String(cString: sname)
                    if map.last?.symbol != name { map.append((Int(start - q), name)) }
                }
            }
            q += 8
        }
        return (Int(start - p), map)
    }

    /// The whole stack this thread has: 8 MB on the Simulator's main thread, 1 MB on a device's.
    static var threadStackSize: Int { Int(pthread_get_stacksize_np(pthread_self())) }

    /// Uses about `levels` KB of stack, each level touching its own 1000-byte buffer (stack-allocated: <= 1 KB).
    @inline(never)
    static func burn(_ levels: Int) -> Int {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 1000) { buf in
            buf.initialize(repeating: UInt8(truncatingIfNeeded: levels))
            return levels == 0 ? Int(buf[0]) : burn(levels - 1) &+ Int(buf[999])
        }
    }
}

@MainActor
final class DebugMainThreadStackTests: XCTestCase {

    /// A device main thread has 1 MB. Each surface must render in 768 KB of it: the other 256 KB is for the host app's
    /// own frames below the render (UIApplicationMain, the run loop, a Core Animation commit, its own wrapper views).
    static let budget = 768 * 1024

    /// And no surface may grow past what it measures today, plus 10% for SwiftUI / Xcode drift: a regression fails here
    /// long before it reaches the device limit. Measured on the fixed tree (iOS 26.2 Simulator, Xcode Debug, arm64);
    /// the unfixed tree measured screen 1,946 KB, message 732 KB, onboarding 739 KB, paywall 509 KB, survey 234 KB.
    /// Lower a ceiling when a surface gets cheaper; raising one needs the reason in the commit.
    static let ceilings: [String: Int] = [
        "screen": 326 * 1024 * 11 / 10,      // measured 326 KB
        "message": 335 * 1024 * 11 / 10,     // measured 335 KB
        "onboarding": 654 * 1024 * 11 / 10,  // measured 654 KB; flat 642 KB: OnboardingFlowHost's own floor, not nesting
        "paywall": 509 * 1024 * 11 / 10,     // measured 509 KB
        "survey": 234 * 1024 * 11 / 10,      // measured 234 KB
    ]

    /// The share of the last measured render's pixels that differ from its top-left pixel: a blank surface is ~0.
    private var lastInk: Double = 0

    static func inkFraction(_ image: UIImage) -> Double {
        guard let cg = image.cgImage else { return 0 }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let (r0, g0, b0) = (px[0], px[1], px[2])
        var n = 0
        // Typed steps, not one abs(…) + abs(…) + abs(…) expression: Xcode 16 times out type-checking that.
        let (rr, gg, bb): (Int, Int, Int) = (Int(r0), Int(g0), Int(b0))
        for i in stride(from: 0, to: px.count, by: 4) {
            let dr: Int = abs(Int(px[i]) - rr)
            let dg: Int = abs(Int(px[i + 1]) - gg)
            let db: Int = abs(Int(px[i + 2]) - bb)
            if dr + dg + db > 60 { n += 1 }
        }
        return Double(n) / Double(w * h)
    }

    override func setUp() {
        super.setUp()
        SectionRegistry.shared.registerBuiltInSections()
    }

    /// Renders `view` in a key window and returns the peak stack the render used, plus what it drew.
    private func measure<V: View>(_ name: String, _ view: V, ready: [String] = []) -> (peak: Int, labels: [String]) {
        var hosted: HostedStep?
        var labels: [String] = []
        let (peak, map) = MainThreadStackProbe.measure {
            let h = HostedStep(view.environment(\.colorScheme, .light))
            // Inside the measured window: what the surface draws once it has settled is part of what it costs.
            _ = h.wait(6) { !h.labels().isEmpty && (ready.isEmpty || h.labels().contains { l in ready.contains { l.contains($0) } }) }
            h.spin(0.3)
            labels = h.labels()
            hosted = h
        }
        let image = hosted.map { SettledRender.image(of: $0.host.view, size: CGSize(width: 393, height: 852), minimum: 0.1, timeout: 1) }
        lastInk = image.map(Self.inkFraction) ?? 0
        hosted?.close()
        // The SDK's share of the deepest chain: its frames, by depth (diagnostic, for the next regression's reader).
        let sdk = map.filter { $0.symbol.contains("$s9AppDNASDK") }
        // Where the rest of the stack goes, by library: the deepest depth at which each library appears and how many of
        // its return addresses the used region holds.
        var byImage: [String: (count: Int, deepest: Int)] = [:]
        for e in map {
            let image = String(e.symbol.split(separator: " ").first ?? "")
            let cur = byImage[image] ?? (0, 0)
            byImage[image] = (cur.count + 1, max(cur.deepest, e.depth))
        }
        for (image, v) in byImage.sorted(by: { $0.value.count > $1.value.count }).prefix(12) {
            print("[debug-stack] \(name) lib \(image) returns=\(v.count) deepest=\(v.deepest / 1024) KB")
        }
        print("[debug-stack] \(name) map: \(sdk.count) SDK return addresses in the used stack (deepest first):")
        for e in sdk.prefix(60) {
            let demangled = e.symbol.replacingOccurrences(of: "$s9AppDNASDK", with: "")
            print("[debug-stack]   \(e.depth / 1024) KB  \(demangled.prefix(140))")
        }
        print("[debug-stack] \(name) peak=\(peak) B (\(peak / 1024) KB) budget=\(Self.budget / 1024) KB ceiling=\((Self.ceilings[name] ?? 0) / 1024) KB "
            + "threadStack=\(MainThreadStackProbe.threadStackSize / 1024) KB labels=\(labels.count) ink=\(String(format: "%.3f", lastInk))")
        return (peak, labels)
    }

    /// The same render with the accessibility runtime OFF while it is measured: an app on a phone without VoiceOver
    /// never builds the accessibility tree, and `HostedStep` turns it on (simulator-wide) to read labels. Printed
    /// beside the measured peak so each number says what it includes. Turned back on afterwards.
    private func peakWithoutAccessibility<V: View>(_ name: String, _ view: V) -> Int {
        typealias SetEnabled = @convention(c) (Int32) -> Void
        let set = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW).flatMap { dlsym($0, "_AXSSetAutomationEnabled") }
            .map { unsafeBitCast($0, to: SetEnabled.self) }
        set?(0)
        defer { set?(1) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        let size = CGSize(width: 393, height: 852)
        var window: UIWindow?
        let (peak, _) = MainThreadStackProbe.measure {
            let host = UIHostingController(rootView: view.environment(\.colorScheme, .light).frame(width: size.width, height: size.height))
            let w = UIWindow(frame: CGRect(origin: .zero, size: size))
            w.rootViewController = host
            w.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            window = w
        }
        window?.isHidden = true
        print("[debug-stack] \(name) peak-without-a11y=\(peak) B (\(peak / 1024) KB)")
        return peak
    }

    private func assertFits(_ name: String, _ r: (peak: Int, labels: [String]), drew mustDraw: [String],
                            file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThan(r.peak, Self.budget,
                          "\(name) used \(r.peak / 1024) KB of main-thread stack in a Debug build; a device has 1024 KB "
                          + "and the budget is \(Self.budget / 1024) KB", file: file, line: line)
        // The ceilings were measured with the CI toolchain (Swift 6.2+). An older compiler (the publish job's Xcode 16.4,
        // Swift 6.1) lays out Debug frames differently (survey measured 260 KB there against a 257 KB ceiling), so it is
        // held to the device budget only; the per-surface ratchet stays on the toolchain it was measured with.
        #if compiler(>=6.2)
        let ceiling = Self.ceilings[name] ?? Self.budget
        #else
        let ceiling = Self.budget
        #endif
        XCTAssertLessThanOrEqual(r.peak, ceiling,
                                 "\(name) used \(r.peak / 1024) KB of main-thread stack in a Debug build, past its ceiling of "
                                 + "\(ceiling / 1024) KB (what it measured when fixed, plus 10%)", file: file, line: line)
        XCTAssertGreaterThan(lastInk, 0.01, "\(name) drew next to nothing (\(lastInk))", file: file, line: line)
        for s in mustDraw {
            XCTAssertTrue(r.labels.contains { $0.contains(s) }, "\(name) did not draw '\(s)': \(r.labels)", file: file, line: line)
        }
    }

    // MARK: - Negative control

    func testTheInstrumentSeesAKnownStackUse() {
        var sink = 0
        let quiet = MainThreadStackProbe.peakBytes { sink &+= 1 }
        let peak = MainThreadStackProbe.peakBytes { sink &+= MainThreadStackProbe.burn(300) }
        print("[debug-stack] control quiet=\(quiet) burn300=\(peak) sink=\(sink)")
        XCTAssertGreaterThan(peak, 300 * 1000, "the probe must see 300 levels of 1000-byte buffers")
        XCTAssertLessThan(peak, 2 * 1024 * 1024, "and not wildly more")
        XCTAssertLessThan(quiet, 32 * 1024, "a closure that does nothing uses next to no stack")
    }

    // MARK: - Nested blocks, shared by the surfaces that draw content blocks

    /// Four container levels — a stack holding a row holding a stack holding a row — around the common blocks.
    private static let nestedBlocks = """
    [
      {"id":"st1","type":"stack","stack_children":[
        {"id":"rw1","type":"row","row_direction":"vertical","spacing":8,"children":[
          {"id":"st2","type":"stack","stack_children":[
            {"id":"rw2","type":"row","row_direction":"horizontal","spacing":8,"children":[
              {"id":"hd","type":"heading","text":"Nested heading","level":2},
              {"id":"bd","type":"badge","badge_text":"Deep badge"}]}]},
          {"id":"tx","type":"text","text":"Body copy under the heading"},
          {"id":"ls","type":"list","items":["First point","Second point"]},
          {"id":"bt","type":"button","text":"Nested continue","action":"next"}]}]},
      {"id":"dv","type":"divider"},
      {"id":"in","type":"input_text","field_id":"name","label":"Your name","placeholder":"Type here"},
      {"id":"tg","type":"toggle","text":"Remind me","field_id":"remind"},
      {"id":"pb","type":"progress_bar","progress":0.4}
    ]
    """

    // MARK: - Calibration (printed, not asserted): what the harness and SwiftUI cost without the SDK's builders

    func testCalibrationPlainSwiftUIAndAFlatOnboardingStep() throws {
        let plain = measure("calibration-plain-swiftui", VStack { Text("Plain text"); Button("Plain button") {} }, ready: ["Plain button"])
        let flatJSON = """
        {"id":"f","name":"f","version":1,"settings":{"show_progress":true},"steps":[{"id":"s","type":"custom",
         "layout":{"background":{"type":"color","color":"#FFFFFF"},"content_blocks":[
           {"id":"hd","type":"heading","text":"Flat heading","level":2},
           {"id":"bt","type":"button","text":"Flat continue","action":"next","zone":"bottom"}]}}]}
        """
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(flatJSON.utf8))
        let flat = measure("calibration-flat-onboarding", OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil,
            onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }), ready: ["Flat continue"])
        // The value sizes a Debug build copies whole into a frame for every temporary of these types.
        print("[debug-stack] sizes OnboardingFlowHost=\(MemoryLayout<OnboardingFlowHost>.size) "
            + "OnboardingStepRouter=\(MemoryLayout<OnboardingStepRouter>.size) PaywallRenderer=\(MemoryLayout<PaywallRenderer>.size) "
            + "ContentBlockRendererView=\(MemoryLayout<ContentBlockRendererView>.size) ContentBlock=\(MemoryLayout<ContentBlock>.size) "
            + "StepConfig=\(MemoryLayout<StepConfig>.size) PaywallSectionData=\(MemoryLayout<PaywallSectionData>.size) "
            + "PaywallSection=\(MemoryLayout<PaywallSection>.size) MessageContent=\(MemoryLayout<MessageContent>.size) "
            + "SurveyContainerView=\(MemoryLayout<SurveyContainerView>.size)")
        _ = peakWithoutAccessibility("calibration-plain-swiftui", VStack { Text("Plain text"); Button("Plain button") {} })
        _ = peakWithoutAccessibility("calibration-flat-onboarding", OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil,
            onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }))
        XCTAssertTrue(plain.labels.contains("Plain button"))
        XCTAssertTrue(flat.labels.contains("Flat continue"))
    }

    // MARK: - Surfaces

    /// A server-driven screen with paywall, survey, message and onboarding sections, the onboarding one holding the
    /// nested blocks. Was ~1.9 MB for `PaywallSectionWrapperImpl.render` alone.
    func testAServerDrivenScreenWithNestedSectionsFits() throws {
        let json = """
        {"id":"scr_stack","name":"stack","sections":[
          {"id":"s1","type":"paywall_header","data":{"title":"Screen header","subtitle":"A subtitle"}},
          {"id":"s2","type":"paywall_features","data":{"features":["Feature one","Feature two"]}},
          {"id":"s3","type":"paywall_plans","data":{"plans":[
            {"id":"annual","product_id":"premium_annual","label":"Annual","price_display":"39.99/year","is_default":true,"sort_order":0},
            {"id":"monthly","product_id":"premium_monthly","label":"Monthly","price_display":"6.99/month","sort_order":1}]}},
          {"id":"s4","type":"paywall_guarantee","data":{"guarantee_text":"Cancel any time"}},
          {"id":"s5","type":"onboarding_step","data":{"content_blocks":\(Self.nestedBlocks)}},
          {"id":"s6","type":"survey_nps","data":{"text":"How likely are you to recommend us?"}},
          {"id":"s7","type":"message_modal","data":{"title":"A message title","body":"A message body"}},
          {"id":"s8","type":"paywall_cta","data":{"cta_text":"Screen continue"}},
          {"id":"s9","type":"paywall_legal","data":{"text":"Terms apply"}}
        ]}
        """
        let config = try JSONDecoder().decode(ScreenConfig.self, from: Data(json.utf8))
        let holder = ScreenContextHolder(context: SectionContext(screenId: "scr_stack", onAction: { _ in }))
        let r = measure("screen", ScreenRenderer(config: config, context: holder))
        // A Screen publishes no accessibility labels to this harness; that it drew is the ink check, and what it drew is
        // `DebugStackSurfacesWalkTests` (opt-in walk: every section read and operated).
        _ = peakWithoutAccessibility("screen", ScreenRenderer(config: config, context: holder))
        assertFits("screen", r, drew: [])
    }

    /// An onboarding step drawn by the real `OnboardingFlowHost`, its blocks four containers deep.
    func testAnOnboardingStepWithNestedBlocksFits() throws {
        let json = """
        {"id":"f","name":"f","version":1,"settings":{"show_progress":true},"steps":[{"id":"s","type":"custom",
         "layout":{"background":{"type":"color","color":"#FFFFFF"},"content_blocks":\(Self.nestedBlocks.dropLast(2))
           ,{"id":"pc","type":"button","text":"Pinned continue","action":"next","zone":"bottom"}]}}]}
        """
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in },
                                      onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                      onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
        // A package test's accessibility tree publishes an onboarding step's pinned zone, not its scroll view
        // (StepViewDriverTests), so the label read is the pinned button; the nested blocks are the ink and the walk.
        let r = measure("onboarding", view, ready: ["Pinned continue"])
        _ = peakWithoutAccessibility("onboarding", view)
        assertFits("onboarding", r, drew: ["Pinned continue"])
    }

    /// A survey whose questions of every type share one screen, so every arm of the question switch is drawn at once.
    func testASurveyWithEveryQuestionTypeOnOneScreenFits() throws {
        let types = [
            #""type": "single_choice", "options": [ { "id": "a", "text": "Morning" }, { "id": "b", "text": "Evening" } ]"#,
            #""type": "multi_choice", "options": [ { "id": "a", "text": "Strength" }, { "id": "b", "text": "Cardio" } ]"#,
            #""type": "nps", "nps_config": { "low_label": "Not likely", "high_label": "Very likely" }"#,
            #""type": "rating", "rating_config": { "max_rating": 5, "style": "stars" }"#,
            #""type": "likert", "likert_config": { "scale_min": 1, "scale_max": 5 }"#,
            #""type": "yes_no""#,
            #""type": "csat""#,
            #""type": "emoji_scale""#,
            #""type": "info""#,
            #""type": "free_text""#,
        ]
        let qs = types.enumerated().map { i, t in
            #"{ "id": "q\#(i)", \#(t), "text": "Question number \#(i)", "required": false, "page": 1 }"#
        }.joined(separator: ",")
        let json = """
        { "id": "s", "name": "synthetic", "survey_type": "custom", "questions": [ \(qs) ],
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "show_progress": true } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let r = measure("survey", SurveyContainerView(config: config, completion: { _ in }), ready: ["Submit"])
        _ = peakWithoutAccessibility("survey", SurveyContainerView(config: config, completion: { _ in }))
        assertFits("survey", r, drew: ["Submit"])
    }

    /// A modal message with the nested blocks.
    func testAMessageWithNestedBlocksFits() throws {
        let json = """
        { "name": "synthetic", "message_type": "modal", "trigger_rules": { "event": "e" },
          "content": { "title": "Message title", "body": "Message body", "cta_text": "Message action",
                       "content_blocks": \(Self.nestedBlocks) } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        let r = measure("message", MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: {}), ready: ["Nested continue"])
        _ = peakWithoutAccessibility("message", MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: {}))
        assertFits("message", r, drew: ["Nested continue", "Message action"])
    }

    /// A paywall with plans, a pinned CTA and the sections around them (the path release 3 fixed, kept fixed).
    func testAPaywallFits() throws {
        let json = """
        {
          "id": "pw_stack", "name": "stack",
          "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "id": "h", "type": "header", "config": { "title": "Paywall title", "subtitle": "A subtitle" } },
              { "id": "f", "type": "features", "config": { "items": [{ "title": "A feature row" }, { "title": "Another row" }] } },
              { "id": "p", "type": "plans", "config": {} },
              { "id": "t", "type": "testimonial", "config": { "quote": "A short quote", "author_name": "A reader" } },
              { "id": "c", "type": "cta", "config": { "show_restore": true, "restore_text": "Restore" } },
              { "id": "lg", "type": "legal", "config": { "text": "Terms apply" } }
            ] },
          "plans": [
            { "id": "annual", "product_id": "premium_annual", "label": "Annual",
              "price_display": "39.99/year", "is_default": true, "sort_order": 0 },
            { "id": "monthly", "product_id": "premium_monthly", "label": "Monthly",
              "price_display": "6.99/month", "is_default": false, "sort_order": 1 }
          ],
          "cta": { "text": "Continue" },
          "dismiss": { "allowed": true, "style": "x_button" }
        }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let view = PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
        let r = measure("paywall", view, ready: ["Restore"])
        _ = peakWithoutAccessibility("paywall", view)
        assertFits("paywall", r, drew: ["Restore", "Terms apply"])
    }
}
