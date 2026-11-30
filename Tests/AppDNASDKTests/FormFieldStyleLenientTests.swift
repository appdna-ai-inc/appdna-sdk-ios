import XCTest
@testable import AppDNASDK

/*
 #2514 — the shape a production generation shipped (`field_style.font_weight: 600`) dropped the whole input_select on
 iOS. Decoded here through the real `ContentBlock`: the block, its options and the well-typed style keys survive; the
 weight reads as its digits; a key of the wrong type is nil. Mirrors `dto_parsing/form_field_style_lenient`.
*/
final class FormFieldStyleLenientTests: XCTestCase {
    private func block(_ fieldStyle: String) throws -> ContentBlock {
        let json = #"{ "id": "sel", "type": "input_select", "field_id": "pick", "field_style": STYLE,"#
            + #" "field_options": [ { "id": "a", "label": "First" }, { "id": "b", "label": "Second" } ] }"#
        return try JSONDecoder().decode(ContentBlock.self, from: Data(json.replacingOccurrences(of: "STYLE", with: fieldStyle).utf8))
    }

    func testANumericWeightKeepsTheBlockAndReadsAsDigits() throws {
        let b = try block(#"{ "font_weight": 600, "corner_radius": 16, "border_width": "wide" }"#)
        XCTAssertEqual(b.field_options?.count, 2)
        XCTAssertEqual(b.field_style?.font_weight, "600")
        XCTAssertEqual(b.field_style?.corner_radius, 16)
        XCTAssertNil(b.field_style?.border_width)
        XCTAssertEqual(fieldInputFontWeight(b), .semibold)
    }

    func testControlAWordWeightIsUnchanged() throws {
        let b = try block(#"{ "font_weight": "bold" }"#)
        XCTAssertEqual(b.field_style?.font_weight, "bold")
        XCTAssertEqual(fieldInputFontWeight(b), .bold)
    }

    func testAFieldStyleThatIsNotAnObjectCostsOnlyTheStyle() throws {
        let b = try block(#""big""#)
        XCTAssertNil(b.field_style)
        XCTAssertEqual(b.field_options?.count, 2)
    }
}
