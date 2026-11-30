import SwiftUI

/// Radio-button style single selection.
struct SingleChoiceView: View {
    let question: SurveyQuestion
    @Binding var answer: SurveyAnswer?
    // Gap #19 — option_style from SurveyAppearance applied to each option card
    var optionStyle: ElementStyleConfig? = nil
    // Honor the survey theme's resolved accent + text colors. Previously the
    // selected radio was hardcoded `Color(hex: "#6366F1")` and the option label was
    // `.primary`, ignoring SurveyTheme.accent_color / text_color and diverging from
    // the console SurveyPreview (which paints both with the theme colors). Defaults
    // preserve prior behavior for any caller that does not pass them.
    var accentColor: Color = Color(hex: "#6366F1")
    var textColor: Color = .primary

    private var selectedId: String? {
        answer?.answer as? String
    }

    var checkColor: Color = .white
    @SwiftUI.Environment(\.surveyChrome) private var chrome

    var body: some View {
        VStack(alignment: .leading, spacing: RenderDefaults.surveyOptionGap) {
            SurveyQuestionTitle(text: question.text, required: question.required ?? false, subtitle: question.subtitle)
                .padding(.bottom, 4)

            // #2434 — chips / a 2-column grid when `choice_config.display_style` asks for one; rows otherwise.
            if question.choiceDisplayStyle != .rows {
                SurveyChoiceStyledOptions(
                    options: question.options ?? [], style: question.choiceDisplayStyle, multi: false,
                    isSelected: { selectedId == $0 }, onTap: { id in answer = SurveyAnswer(question_id: question.id ?? "", answer: id) }, textColor: textColor
                )
            } else {
            ForEach(question.options ?? [], id: \.id) { option in
                let isSelected = selectedId == option.id
                Button {
                    answer = SurveyAnswer(question_id: question.id ?? "", answer: option.id ?? "")
                } label: {
                    if let optionStyle {
                        // An authored option_style wins, as it always has.
                        HStack(spacing: 12) {
                            SurveyChoiceIndicator(selected: isSelected, multi: false, checkColor: checkColor)
                            if let icon = option.resolvedIcon {
                                IconView(ref: icon, size: 20)
                            }
                            Text(option.text ?? "")
                                .foregroundColor(textColor)
                            Spacer()
                        }
                        .applyContainerStyleOrDefault(optionStyle, isSelected: isSelected, accentColor: accentColor)
                    } else {
                        // a card with a surface fill and a quiet stroke derived from the
                        // survey's own colours; selected, the accent stroke, a tinted fill and a check.
                        HStack(spacing: 12) {
                            SurveyChoiceIndicator(selected: isSelected, multi: false, checkColor: checkColor)
                            if let icon = option.resolvedIcon {
                                IconView(ref: icon, size: 20)
                            }
                            Text(option.text ?? "")
                                .foregroundColor(textColor)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: RenderDefaults.surveyOptionMinHeight, alignment: .leading)
                        .surveyCard(selected: isSelected, chrome: chrome, radius: RenderDefaults.surveyOptionRadius)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("survey.choice.\(option.id ?? "")")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            }
        }
    }
}
