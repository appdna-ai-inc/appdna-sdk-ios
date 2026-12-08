import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {
    // resolve_row_child_width (#3147) REAL: the lenient `[ContentBlock]` decode, then each row child's width through
    // `SizeValue.parse`, the parser `rowBlock`'s `applyRelativeSizing(width:)` frames the child with. A px width is a
    // fixed frame ("fixed:<n>"), a % width a fraction of what the row leaves ("fraction:<f>").
    // IconTextRowRenderTests proves the rendered row draws the text.
    func runRowChildWidth(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_row_child_width needs action.cases")
            return
        }
        struct Holder: Decodable {
            let content_blocks: [ContentBlock]?
            enum CodingKeys: String, CodingKey { case content_blocks }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                content_blocks = try c.decodeLenientArray(ContentBlock.self, forKey: .content_blocks, in: "fixture")
            }
        }
        func num(_ v: CGFloat) -> String {
            let r = (Double(v) * 1000).rounded() / 1000
            return r == r.rounded() ? String(Int(r)) : String(r)
        }
        h.state["results"] = cases.map { c -> Any in
            guard let raw = c.objectValue?["block"]?.foundation as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["content_blocks": [raw]]),
                  let row = (try? JSONDecoder().decode(Holder.self, from: data))?.content_blocks?.first else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            return (row.children ?? row.stack_children ?? []).map { ch -> String in
                switch SizeValue.parse(ch.element_width) {
                case .px(let v): return "fixed:\(num(v))"
                case .percent(let p): return "fraction:\(num(p))"
                case .fill: return "fill"
                case .auto_, .none: return "wrap"
                }
            }
        }
    }
}
