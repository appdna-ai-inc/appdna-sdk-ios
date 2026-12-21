import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

extension SharedFixtureTests {
    // measure_block_placement REAL, under BOTH placement rules: the lenient `[ContentBlock]` decode → the
    // REAL `ContentBlockRendererView` with `appdnaPlacementRules` set as a flow's `settings.placement_rules` sets it, drawn
    // in a key window `column_width` points wide. The target's own frame is found by its #FF00FF block background in the
    // rendered pixels and classified by `placementClass` (the classification every runner uses). Every case is printed
    // (`r1` / `r2`). A case with `expect` is asserted (`rules_1.ios`, and `rules_2` unless `rules_2_on.ios` names this
    // surface's reason); the authored-alignment controls are asserted in both modes, so a harness that measured the
    // wrong thing cannot pass them.
    @MainActor
    func runBlockPlacement(_ f: Fixture, _ h: Harness) async {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] measure_block_placement needs action.cases")
            return
        }
        let width = CGFloat(f.action.raw["column_width"]?.doubleValue ?? 393)
        struct Holder: Decodable {
            let content_blocks: [ContentBlock]?
            enum CodingKeys: String, CodingKey { case content_blocks }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                content_blocks = try c.decodeLenientArray(ContentBlock.self, forKey: .content_blocks, in: "fixture")
            }
        }
        // 🔴 The fixture's images live at `example.invalid`, a host that never resolves, so the image ends in its FAILURE
        // placeholder. On iOS 27 an unreachable host never ends the load: measured on the 27.2 simulator, `AsyncImage`'s
        // phase stayed `.empty` (the loading spinner) for 10 s for `example.invalid` and for a refused loopback port alike,
        // while a 404 from a loopback server reached `.failure` in 0.14 s. So every `image|offset_only` case read `fill`
        // instead of `leading` with the layout unchanged. The same path is answered 404 by `LoopbackHTTPServer` instead,
        // which ends the load in failure on every release, as the unreachable host did on iOS 26.
        let unreachable = LoopbackHTTPServer { _ in .init(status: 404, headers: [:], body: "") }
        defer { unreachable?.stop() }
        func failingLoads(_ value: Any) -> Any {
            if let s = value as? String, let server = unreachable, s.hasPrefix("https://example.invalid/") {
                return "http://127.0.0.1:\(server.port)" + s.dropFirst("https://example.invalid".count)
            }
            if let d = value as? [String: Any] { return d.mapValues(failingLoads) }
            if let a = value as? [Any] { return a.map(failingLoads) }
            return value
        }
        var results: [Any] = []
        var controlsSeen = 0
        var asserted = 0
        var failures: [String] = []
        func expected(_ o: [String: AnyJSON], _ rules: Int) -> String? {
            guard let e = o["expect"]?.objectValue else { return nil }
            if rules == 1 { return e["rules_1"]?.objectValue?["ios"]?.stringValue }
            return e["rules_2_on"]?.objectValue?["ios"]?.stringValue ?? e["rules_2"]?.stringValue
        }
        // rules 3 places a block as rules 2 does: run wherever a rule 2 value is asserted for a case iOS changed, and for the controls
        let hasThird: Bool = (f.action.raw["rules"]?.arrayValue ?? []).contains { $0.doubleValue == 3 }
        // One render per (case, rules), in fixture order. Each render needs its window to sit in the run loop for a while
        // before it is read: 250 ms, or 1 s when it loads from the loopback server. ~2,460 renders one after another spent
        // ~20 min of CI waiting (run 50478161592: block_placement=1194.6 s of the suite's 1250 s), so the renders are
        // hosted in BATCHES: every window of a batch is on screen at once, the batch waits ONCE for the longest wait any
        // of its renders needs, and each render is then read in order. Every window still gets at least the wait it had
        // when it was alone, and every case is measured, classified, printed and asserted exactly as before.
        struct Job {
            let o: [String: AnyJSON]
            let rules: Int
            let name: String
            let nudge: CGFloat
            let size: CGSize
            let host: UIViewController?   // the UIHostingController, kept as its view controller (no AnyView wrapper)
            let window: UIWindow?
            let loads: Bool
        }
        func check(_ o: [String: AnyJSON], _ rules: Int, _ name: String, _ result: String, _ detail: String) {
            if let want = expected(o, rules) {
                asserted += 1
                if want != result { failures.append("r\(rules) \(name) expected=\(want) got=\(result) \(detail)") }
            }
        }
        var pending: [(o: [String: AnyJSON], rules: Int)] = []
        for c in cases { for rules in [1, 2, 3] {
            let o = c.objectValue ?? [:]
            if rules == 3 {
                let differs: Bool = expected(o, 1) != expected(o, 2)
                if !hasThird || !(differs || o["control"]?.stringValue != nil) { continue }
            }
            pending.append((o, rules))
        } }
        let batchSize = 16
        var next = 0
        while next < pending.count {
            let slice = pending[next..<min(next + batchSize, pending.count)]
            next += slice.count
            var jobs: [Job] = []
            for (o, rules) in slice {
                let name = o["name"]?.stringValue ?? "?"
                let nudge = CGFloat(o["nudge"]?.doubleValue ?? 0)
                let size = CGSize(width: width, height: 600)
                guard let raw = o["content_blocks"]?.foundation,
                      let data = try? JSONSerialization.data(withJSONObject: ["content_blocks": failingLoads(raw)]),
                      let blocks = (try? JSONDecoder().decode(Holder.self, from: data))?.content_blocks, !blocks.isEmpty else {
                    jobs.append(Job(o: o, rules: rules, name: name, nudge: nudge, size: size, host: nil, window: nil, loads: false))
                    continue
                }
                let view = ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                    .environment(\.appdnaPlacementRules, rules)
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .background(Color.white)
                    .transaction { $0.animation = nil; $0.disablesAnimations = true }
                let host: UIViewController = UIHostingController(rootView: view)
                let window = UIWindow(frame: CGRect(origin: .zero, size: size))
                window.overrideUserInterfaceStyle = .light
                window.rootViewController = host
                window.makeKeyAndVisible()
                host.view.layoutIfNeeded()
                // A case that loads from the loopback server waits for that load to END (measured 0.14 s; slack for a busy host).
                let loads = (try? JSONSerialization.data(withJSONObject: failingLoads(raw))).flatMap { String(data: $0, encoding: .utf8) }?
                    .contains("127.0.0.1") == true
                jobs.append(Job(o: o, rules: rules, name: name, nudge: nudge, size: size, host: host, window: window, loads: loads))
            }
            // The longest wait any render of this batch needs, once, for all of them at the same time.
            if jobs.contains(where: { $0.host != nil }) {
                try? await Task.sleep(nanoseconds: jobs.contains(where: \.loads) ? 1_000_000_000 : 250_000_000)
            }
            for job in jobs {
                let o = job.o, rules = job.rules, name = job.name, size = job.size
                guard let host = job.host, let window = job.window else {
                    NSLog("[block-placement] r\(rules) \(name) undecodable")
                    check(o, rules, name, "undecodable", "")
                    results.append(["name": name, "rules": rules, "result": "undecodable"])
                    continue
                }
                host.view.layoutIfNeeded()
                let image = UIGraphicsImageRenderer(size: size).image { ctx in host.view.layer.render(in: ctx.cgContext) }
                window.isHidden = true
                guard let cg = image.cgImage else { check(o, rules, name, "unmeasured", ""); results.append(["name": name, "rules": rules, "result": "unmeasured"]); continue }
                var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
                _ = px.withUnsafeMutableBytes { buf in
                    CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                        .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
                }
                // The same test on every pixel, read through a buffer pointer: an Array subscript in a Debug test build
                // costs a uniqueness and bounds check per byte, ~2 M pixels a render.
                var minX = Int.max, maxX = -1
                px.withUnsafeBufferPointer { p in
                    let w = cg.width
                    for y in 0..<cg.height { for x in 0..<w {
                        let i = y * w * 4 + x * 4
                        if p[i] > 240, p[i + 1] < 20, p[i + 2] > 240 { minX = min(minX, x); maxX = max(maxX, x) }
                    } }
                }
                let result: String
                var detail = ""
                if maxX < 0 {
                    result = "unmeasured"
                } else {
                    let scale = CGFloat(cg.width) / size.width
                    let left: CGFloat = CGFloat(minX) / scale
                    let right: CGFloat = size.width - CGFloat(maxX + 1) / scale
                    let w: CGFloat = CGFloat(maxX - minX + 1) / scale
                    detail = String(format: "left=%.1f right=%.1f width=%.1f column=%.1f", left, right, w, size.width)
                    result = placementClass(left: left, right: right, width: w, column: size.width, nudge: job.nudge)
                }
                NSLog("[block-placement] r\(rules) \(name) \(result) \(detail)")
                check(o, rules, name, result, detail)
                if let control = o["control"]?.stringValue {
                    if o["control_strict"]?.boolValue == true, result != "unmeasured" {
                        controlsSeen += 1
                        XCTAssertEqual(result, control, "[\(f.id)] control \(name) (rules \(rules)): an authored alignment must read \(control)")
                    } else if result != control {
                        NSLog("[block-placement] CONTROL-MISMATCH r\(rules) \(name) expected=\(control) got=\(result)")
                    }
                }
                results.append(["name": name, "rules": rules, "result": result])
            }
        }
        for f in failures { NSLog("[block-placement] FAIL \(f)") }
        NSLog("[block-placement] SUMMARY ios asserted=\(asserted) failures=\(failures.count) controls=\(controlsSeen)")
        XCTAssertTrue(failures.isEmpty, "[\(f.id)] \(failures.count) case(s) placed differently from the fixture: \(failures.prefix(12))")
        XCTAssertGreaterThanOrEqual(controlsSeen, 6, "[\(f.id)] control: at least six authored-alignment controls were measured and read as authored")
        h.state["results"] = results
    }
}

/// Placement rules: the one classification every placement runner uses (iOS, Android, the preview). `nudge` is the target's
/// authored `horizontal_offset`: the block is placed by the rule and then moved by it.
func placementClass(left: CGFloat, right: CGFloat, width: CGFloat, column: CGFloat, nudge: CGFloat) -> String {
    if width <= 0 { return "unmeasured" }
    if width >= column - 4 - abs(nudge) { return "fill" }
    let l = left - nudge, r = right + nudge
    if abs(l - r) <= 4 { return "center" }
    return l < r ? "leading" : "trailing"
}
