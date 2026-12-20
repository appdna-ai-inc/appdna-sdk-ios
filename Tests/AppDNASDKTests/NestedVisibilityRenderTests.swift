import XCTest
import SwiftUI
@testable import AppDNASDK

/// a block inside a container follows its `visibility_condition` under placement rules 4, drawn by the REAL
/// `ContentBlockRendererView` in a key window and read back from its pixels: each variant is a badge of its own pure colour,
/// and the test reports which colours were drawn.
///
/// RED CONTROLS: the same document under rules 3 must draw EVERY colour (a harness that cannot see a variant, or a renderer that
/// hides by mistake, cannot pass both), and the no-answer case must draw the `when_empty` badge alone.
@MainActor
final class NestedVisibilityRenderTests: XCTestCase {

    private let size = CGSize(width: 393, height: 700)
    private let colours: [(name: String, hex: String, rgb: (UInt8, UInt8, UInt8))] = [
        ("red", "#FF0000", (255, 0, 0)), ("green", "#00FF00", (0, 255, 0)), ("blue", "#0000FF", (0, 0, 255)), ("magenta", "#FF00FF", (255, 0, 255)),
    ]

    private func badge(_ id: String, _ hex: String, _ cond: String) -> String {
        #"{"id":"\#(id)","type":"badge","badge_text":"Variant \#(id)","badge_bg_color":"\#(hex)","badge_text_color":"\#(hex)","visibility_condition":\#(cond)}"#
    }
    private func eq(_ v: String) -> String { #"{"type":"when_equals","variable":"responses.s_pick.sign","value":"\#(v)"}"# }
    private let empty = #"{"type":"when_empty","variable":"responses.s_pick.sign"}"#

    /// A vertical row (red a, green b, blue c, magenta none), the shape the generated "your reading" step carried.
    private var row: [ContentBlock] {
        let json = #"[{"id":"col","type":"row","row_direction":"vertical","children":["# +
            [badge("a", "#FF0000", eq("a")), badge("b", "#00FF00", eq("b")), badge("c", "#0000FF", eq("c")), badge("none", "#FF00FF", empty)].joined(separator: ",") + "]}]"
        return try! JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
    }
    /// A carousel whose pages are the same variants: only the first page drawn is on screen.
    private var carousel: [ContentBlock] {
        let json = #"[{"id":"car","type":"carousel","height":120,"children":["# +
            [badge("a", "#FF0000", eq("a")), badge("b", "#00FF00", eq("b")), badge("none", "#FF00FF", empty)].joined(separator: ",") + "]}]"
        return try! JSONDecoder().decode([ContentBlock].self, from: Data(json.utf8))
    }

    private func drawn(_ blocks: [ContentBlock], rules: Int, sign: String?) -> Set<String> {
        let responses: [String: Any] = sign.map { ["s_pick": ["sign": $0]] } ?? [:]
        let view = ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]),
                                            responses: responses, inputValues: .constant([:]), stepId: "s_reveal")
            .environment(\.appdnaPlacementRules, rules)
            .frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .transaction { $0.animation = nil; $0.disablesAnimations = true }
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = .light
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        host.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        window.isHidden = true
        guard let cg = image.cgImage else { return [] }
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var counts = [String: Int]()
        for i in stride(from: 0, to: px.count, by: 4) {
            for c in colours where abs(Int(px[i]) - Int(c.rgb.0)) < 12 && abs(Int(px[i + 1]) - Int(c.rgb.1)) < 12 && abs(Int(px[i + 2]) - Int(c.rgb.2)) < 12 {
                counts[c.name, default: 0] += 1
            }
        }
        // A badge is hundreds of pixels; a stray anti-aliased edge is a handful.
        return Set(counts.filter { $0.value > 100 }.keys)
    }

    func testARowDrawsEveryVariantUnderRules3() {
        XCTAssertEqual(drawn(row, rules: 3, sign: "b"), ["red", "green", "blue", "magenta"],
                       "rules 3 (every released SDK): a container draws every child, and this harness sees every colour")
    }

    func testARowDrawsOneVariantPerAnswerUnderRules4() {
        XCTAssertEqual(drawn(row, rules: 4, sign: "a"), ["red"], "rules 4, first answer")
        XCTAssertEqual(drawn(row, rules: 4, sign: "b"), ["green"], "rules 4, middle answer")
        XCTAssertEqual(drawn(row, rules: 4, sign: "c"), ["blue"], "rules 4, last answer")
        XCTAssertEqual(drawn(row, rules: 4, sign: nil), ["magenta"], "rules 4, no answer: only the when_empty child")
    }

    func testACarouselPageFollowsItsConditionUnderRules4() {
        // Rules 3 keeps the pages it always had, so the answer's page is NOT moved to the front. (Below rules 4 a page's own renderer
        // is handed no answers, so a `when_equals` page draws blank there, as it always has on this SDK: not asserted, not changed.)
        XCTAssertFalse(drawn(carousel, rules: 3, sign: "b").contains("green"), "rules 3: the pages are not filtered, the first page stays first")
        XCTAssertEqual(drawn(carousel, rules: 4, sign: "b"), ["green"], "rules 4: the hidden first page is no page; the answer's page is first")
        XCTAssertEqual(drawn(carousel, rules: 4, sign: nil), ["magenta"], "rules 4, no answer: the when_empty page")
    }
}
