// PlanSummaryStepShape.swift
//
// The SHAPE of a generated plan-summary step, as JSON, for render tests that need the real step container
// (`OnboardingFlowHost` → `ThreeZoneStepLayout`): a heading and a subtitle in the top zone; N summary rows, each a
// 100% row of element_height 72 with 16 padding, a 48px padded icon and an 80% two-paragraph rich text with
// margin_left 12, aligned `center` (which places them in the CENTER zone) and sliding in; then a bottom zone holding
// a short text and a full-width primary CTA. All content is synthetic.
//
// © 2026 AppDNA AI, Inc.

import Foundation
@testable import AppDNASDK

enum PlanSummaryStepShape {
    struct Options {
        var rows = 5
        var heading = true
        var animate = true
        var rowAlign: String? = "center"
        var rowHeight: String? = "72"
        var bridgeText = true
        /// A colour for the LAST row's background, so a render can find where it ends.
        var lastRowFill = "#F3F7F5"
        /// The heading's ink, so a render can find where the heading starts.
        var headingColor = "#10231B"
    }

    static let ctaText = "Synthetic plan action"
    static let bridgeText = "Synthetic bridge line for the plan."
    static let headingText = "Synthetic summary heading"
    static func label(_ i: Int) -> String { "Synthetic label \(i)" }
    static func answer(_ i: Int) -> String { "Synthetic answer \(i)" }

    static func row(_ i: Int, _ o: Options, last: Bool) -> String {
        let fill = last ? o.lastRowFill : "#F3F7F5"
        let align = o.rowAlign.map { ##","vertical_align":"\##($0)""## } ?? ""
        let height = o.rowHeight.map { ##","element_height":"\##($0)""## } ?? ""
        let anim = o.animate ? ##","entrance_animation":{"type":"slide_up","easing":"ease_out","delay_ms":\##(50 * i),"duration_ms":400}"## : ""
        return ##"""
        {"id":"row\##(i)","type":"row","row_child_fill":false,"row_distribution":"start","horizontal_align":"left","element_width":"100%"\##(height)\##(align)\##(anim),
         "block_style":{"padding_top":16,"padding_bottom":16,"padding_left":16,"padding_right":16,"border_radius":16,"border_width":1,"border_color":"#DBDEDD","margin_bottom":12,"background_color":"\##(fill)"},
         "children":[
          {"id":"row\##(i)_icon","type":"icon","icon_ref":{"library":"lucide","name":"flag","color":"#1E6B4E"},"icon_size":24,"element_width":"48px","icon_alignment":"center",
           "block_style":{"padding_top":12,"padding_bottom":12,"padding_left":12,"padding_right":12,"border_radius":24,"background_color":"#E6F0EB"}},
          {"id":"row\##(i)_txt","type":"rich_text","element_width":"80%","block_style":{"margin_left":12},"link_color":"#1E6B4E",
           "style":{"color":"#10231B","alignment":"left","font_size":15,"line_height":1.3},
           "markdown_content":"\##(label(i))\n\n**\##(answer(i))**"}]}
        """##
    }

    static func flowJSON(_ o: Options = Options()) -> String {
        var blocks: [String] = []
        if o.heading {
            blocks.append(##"{"id":"h","type":"heading","text":"\##(headingText)","horizontal_align":"left","style":{"color":"\##(o.headingColor)","alignment":"left","font_size":28,"font_weight":700,"line_height":1.3},"block_style":{"margin_top":8,"margin_bottom":8}}"##)
            blocks.append(##"{"id":"sub","type":"text","text":"Built from synthetic answers.","horizontal_align":"left","style":{"color":"#5B6B64","alignment":"left","font_size":17,"line_height":1.4},"block_style":{"margin_bottom":24}}"##)
        }
        if o.rows > 0 { for i in 1...o.rows { blocks.append(row(i, o, last: i == o.rows)) } }
        if o.bridgeText {
            blocks.append(##"{"id":"bridge","type":"text","text":"\##(bridgeText)","zone":"bottom","vertical_align":"bottom","horizontal_align":"center","element_width":"100%","style":{"color":"#5B6B64","alignment":"center","font_size":15,"line_height":1.4},"block_style":{"margin_bottom":8}}"##)
        }
        blocks.append(##"{"id":"cta","type":"button","text":"\##(ctaText)","action":"next","zone":"bottom","vertical_align":"bottom","variant":"primary","bg_color":"#1E6B4E","text_color":"#FFFFFF","button_height":56,"element_width":"100%","button_corner_radius":16}"##)
        return ##"{"id":"plan_shape","name":"Plan shape","version":1,"settings":{"show_progress":true,"progress_color":"#1E6B4E","progress_style":"continuous_bar","allow_back":true,"dismiss_allowed":true,"background":{"type":"color","color":"#FFFFFF"}},"steps":[{"id":"s_plan","type":"custom","config":{"background":{"type":"color","value":"#FFFFFF"},"content_blocks":["##
            + blocks.joined(separator: ",") + ##"]}},{"id":"s_end","type":"welcome","config":{"title":"End"}}]}"##
    }

    static func flow(_ o: Options = Options()) throws -> OnboardingFlowConfig {
        try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(flowJSON(o).utf8))
    }
}
