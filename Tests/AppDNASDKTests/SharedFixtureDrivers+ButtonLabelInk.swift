import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {
    // resolve_button_label_ink REAL: the lenient `[ContentBlock]` decode → `ButtonLabelColour.label`, the
    // colour the button's label is drawn in. The fill is the block's `bg_color`, else the default accent
    // (the runner sets no brand accent), as the renderer computes it with no CTA-state colours.
    func runButtonLabelInk(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_button_label_ink needs action.cases")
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
        h.state["results"] = cases.map { c -> Any in
            guard let raw = c.objectValue?["block"]?.foundation as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["content_blocks": [raw]]),
                  let block = (try? JSONDecoder().decode(Holder.self, from: data))?.content_blocks?.first else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            return ButtonLabelColour.label(
                textColor: block.text_color, styleColor: block.style?.color,
                variant: block.variant ?? "primary", fillHex: block.bg_color ?? "#6366F1")
        }
    }

    // resolve_button_label_weight REAL: the lenient decode → `ButtonLabelFont.resolve`, the weight the label is
    // drawn at; nil (nothing authored) is the `.body` semibold the renderer falls back to.
    func runButtonLabelWeight(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_button_label_weight needs action.cases")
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
        h.state["results"] = cases.map { c -> Any in
            guard let raw = c.objectValue?["block"]?.foundation as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["content_blocks": [raw]]),
                  let block = (try? JSONDecoder().decode(Holder.self, from: data))?.content_blocks?.first else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            return ButtonLabelFont.resolve(style: block.style, fontSize: block.font_size)?.weight ?? 600
        }
    }

    // resolve_form_field_label_weight REAL: the lenient decode → `FormFieldLabelWeight.numeric`, the system-font
    // weight a form field's label is drawn at.
    func runFormFieldLabelWeight(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_form_field_label_weight needs action.cases")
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
        h.state["results"] = cases.map { c -> Any in
            guard let raw = c.objectValue?["block"]?.foundation as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["content_blocks": [raw]]),
                  let block = (try? JSONDecoder().decode(Holder.self, from: data))?.content_blocks?.first else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            return FormFieldLabelWeight.numeric(block.field_style?.label_font_weight)
        }
    }

    // resolve_step_horizontal_inset REAL: `BlockFullBleed.stepHorizontalInset`, the step's side inset for the width
    // of its column, to two decimals as the fixture states it.
    func runStepHorizontalInset(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_step_horizontal_inset needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let w = c.objectValue?["width"]?.foundation as? NSNumber else {
                XCTFail("[\(f.id)] a case has no width")
                return NSNull()
            }
            return (BlockFullBleed.stepHorizontalInset(screenWidth: w.doubleValue) * 100).rounded() / 100
        }
    }
}
