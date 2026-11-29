import SwiftUI

/// 0-10 number scale with endpoint labels.
struct NPSQuestionView: View {
    let question: SurveyQuestion
    @Binding var answer: SurveyAnswer?
    // Honor the survey theme's resolved colors. Selected score fill was hardcoded
    // Color(hex:"#6366F1") with a `.white` label (white-on-white when accent is white);
    // unselected label was `.primary`. Defaults preserve prior behavior.
    var accentColor: Color = Color(hex: "#6366F1")
    var buttonTextColor: Color = .white
    var textColor: Color = .primary

    @SwiftUI.Environment(\.surveyChrome) private var chrome

    private var selectedScore: Int? {
        answer?.answer as? Int
    }

    var body: some View {
        VStack(spacing: 12) {
            SurveyQuestionTitle(text: question.text, required: question.required ?? false, subtitle: question.subtitle)

            // 0-10 number scale
            HStack(spacing: 4) {
                ForEach(0...10, id: \.self) { score in
                    Button {
                        answer = SurveyAnswer(question_id: question.id ?? "", answer: score)
                    } label: {
                        Text("\(score)")
                            .font(.system(size: 14, weight: selectedScore == score ? .semibold : .medium))
                            .foregroundColor(textColor)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .surveyCard(selected: selectedScore == score, chrome: chrome, radius: 8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("survey.nps.\(score)")
                    // cells are cards in the survey's own stroke / surface, selected in the accent.
                }
            }

            // Labels
            HStack {
                Text(question.nps_config?.low_label ?? "Not likely")
                    .font(.system(size: RenderDefaults.surveyCaptionFontSize))
                    .foregroundColor(chrome.tokens.ink2Color)
                Spacer()
                Text(question.nps_config?.high_label ?? "Extremely likely")
                    .font(.system(size: RenderDefaults.surveyCaptionFontSize))
                    .foregroundColor(chrome.tokens.ink2Color)
            }
        }
    }
}
