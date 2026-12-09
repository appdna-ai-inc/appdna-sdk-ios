import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

extension SharedFixtureTests {
    // measure_block_margin REAL: the lenient `[ContentBlock]` decode → the REAL `ContentBlockRendererView`, drawn in a key
    // window `column_width` points wide and `top_inset` below its top. Block `a` is filled #00FFFF and block `t` #FF00FF;
    // the top of each fill is read from the rendered pixels (`t` is drawn after `a`, so it stays visible where it
    // overlaps), and compared with the same block in case `none`. Asserts `a_top_delta` / `t_top_delta` within `tolerance`.
    @MainActor
    func runBlockMargin(_ f: Fixture, _ h: Harness) async {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] measure_block_margin needs action.cases")
            return
        }
        let width = CGFloat(f.action.raw["column_width"]?.doubleValue ?? 393)
        let inset = CGFloat(f.action.raw["top_inset"]?.doubleValue ?? 60)
        let tol = CGFloat(f.action.raw["tolerance"]?.doubleValue ?? 1)
        struct Holder: Decodable {
            let content_blocks: [ContentBlock]?
            enum CodingKeys: String, CodingKey { case content_blocks }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                content_blocks = try c.decodeLenientArray(ContentBlock.self, forKey: .content_blocks, in: "fixture")
            }
        }
        var tops: [String: (CGFloat, CGFloat)] = [:]
        for c in cases {
            let o = c.objectValue ?? [:]
            let name = o["name"]?.stringValue ?? "?"
            guard let raw = o["content_blocks"]?.foundation,
                  let data = try? JSONSerialization.data(withJSONObject: ["content_blocks": raw]),
                  let blocks = (try? JSONDecoder().decode(Holder.self, from: data))?.content_blocks, !blocks.isEmpty else {
                NSLog("[block-margin] \(name) undecodable")
                continue
            }
            let size = CGSize(width: width, height: 400)
            let view = ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(.top, inset)
                .frame(width: size.width, height: size.height, alignment: .top)
                .background(Color.white)
                .transaction { $0.animation = nil; $0.disablesAnimations = true }
            let host = UIHostingController(rootView: view)
            let window = UIWindow(frame: CGRect(origin: .zero, size: size))
            window.overrideUserInterfaceStyle = .light
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: 250_000_000)
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(size: size).image { ctx in host.view.layer.render(in: ctx.cgContext) }
            window.isHidden = true
            guard let cg = image.cgImage else { continue }
            var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            _ = px.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            let scale = CGFloat(cg.width) / size.width
            // The first row holding a run of at least 20 pixels of the fill (a few anti-aliased glyph pixels are not a fill).
            func firstRow(_ match: (UInt8, UInt8, UInt8) -> Bool) -> CGFloat? {
                for y in 0..<cg.height {
                    var run = 0
                    for x in 0..<cg.width {
                        let i = y * cg.width * 4 + x * 4
                        if match(px[i], px[i + 1], px[i + 2]) { run += 1; if run >= 20 { return CGFloat(y) / scale } } else { run = 0 }
                    }
                }
                return nil
            }
            let a = firstRow { r, g, b in r < 20 && g > 240 && b > 240 }
            let t = firstRow { r, g, b in r > 240 && g < 20 && b > 240 }
            if let a, let t { tops[name] = (a, t) }
            NSLog("[block-margin] \(name) a_top=\(a.map { "\($0)" } ?? "nil") t_top=\(t.map { "\($0)" } ?? "nil")")
        }
        guard let base = tops["none"] else { XCTFail("[\(f.id)] case none did not render"); return }
        var results: [Any] = []
        var failures: [String] = []
        for c in cases {
            let o = c.objectValue ?? [:]
            let name = o["name"]?.stringValue ?? "?"
            let e = o["expect"]?.objectValue ?? [:]
            guard let got = tops[name] else { failures.append("\(name) did not render"); continue }
            let da = got.0 - base.0, dt = got.1 - base.1
            NSLog("[block-margin] \(name) a_top_delta=\(da) t_top_delta=\(dt)")
            results.append(["name": name, "a_top_delta": Double(da), "t_top_delta": Double(dt)])
            if let want = e["a_top_delta"]?.doubleValue, abs(da - CGFloat(want)) > tol { failures.append("\(name) a_top_delta expected=\(want) got=\(da)") }
            if let want = e["t_top_delta"]?.doubleValue, abs(dt - CGFloat(want)) > tol { failures.append("\(name) t_top_delta expected=\(want) got=\(dt)") }
        }
        for f in failures { NSLog("[block-margin] FAIL \(f)") }
        XCTAssertTrue(failures.isEmpty, "[\(f.id)] \(failures.count) case(s) differ from the fixture: \(failures)")
        h.state["results"] = results
    }
}
