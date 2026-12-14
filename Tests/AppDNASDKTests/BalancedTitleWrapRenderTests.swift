import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 the survey question title (`theme.text_wrap`) and the modal message title (`content.text_wrap`), rendered through
 the same harness and its uneven-wrap control (`BalancedWrapHarness`), plus each surface's decode of the key.
*/
@MainActor
final class BalancedTitleWrapRenderTests: BalancedWrapHarness {
    func testASurveyQuestionTitleBalancesItsTwoLines() throws {
        try assertBalances({ text, balanced in
            var chrome = SurveyChrome.fallback
            chrome.questionFont = .system(size: 28, weight: .bold)
            chrome.questionAlignment = .center
            chrome.balancedTitle = balanced
            return AnyView(SurveyQuestionTitle(text: text, required: false).foregroundColor(.black).environment(\.surveyChrome, chrome))
        }, label: "survey title")
    }

    func testAModalMessageTitleBalancesItsTwoLines() throws {
        try assertBalances({ text, balanced in
            // 18, not the 28 of the other two: the card leaves the title about 244 points, where the same titles take three
            // lines at 28 and the control (two uneven lines) does not exist.
            let content = MessageContent(title: text, background_color: "#FFFFFF", text_color: "#000000", title_font_size: 18,
                                         dismiss_allowed: false, text_wrap: balanced ? "balance" : nil)
            return AnyView(ModalView(content: content, onCTATap: {}, onDismiss: {}))
        }, label: "message title")
    }

    /// The shared rule, on every surface's decoded config.
    func testEachSurfaceDecodesTheKey() throws {
        let block = try JSONDecoder().decode(ContentBlock.self, from: Data(#"{"id":"h","type":"heading","field_config":{"text_wrap":" Balance "}}"#.utf8))
        XCTAssertTrue(TextWrap.isBalanced(block.textWrap))
        let theme = try JSONDecoder().decode(SurveyTheme.self, from: Data(#"{"text_wrap":"balance"}"#.utf8))
        XCTAssertTrue(TextWrap.isBalanced(theme.merged(onto: SurveyTheme()).text_wrap), "the dark merge keeps it")
        let content = try JSONDecoder().decode(MessageContent.self, from: Data(#"{"title":"t","text_wrap":"balance"}"#.utf8))
        XCTAssertTrue(content.balancedTitle)
        XCTAssertTrue(content.resolved(for: .dark).balancedTitle, "the dark resolve keeps it")
        let plain = try JSONDecoder().decode(MessageContent.self, from: Data(#"{"title":"t"}"#.utf8))
        XCTAssertFalse(plain.balancedTitle, "control: unset is greedy")
        XCTAssertFalse(TextWrap.isBalanced("greedy"))
    }
}
