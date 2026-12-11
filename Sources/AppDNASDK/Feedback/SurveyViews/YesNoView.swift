import SwiftUI

/// Two-button yes/no question.
struct YesNoView: View {
    let question: SurveyQuestion
    @Binding var answer: SurveyAnswer?
    // Honor the survey theme's resolved colors. Selected button fill was hardcoded
    // Color(hex:"#6366F1") and the selected label was `.white` (white-on-white when the
    // theme accent is white); the unselected label was `.primary`. Defaults preserve prior
    // behavior for any caller that does not pass them.
    var accentColor: Color = Color(hex: "#6366F1")
    var buttonTextColor: Color = .white
    var textColor: Color = .primary

    @SwiftUI.Environment(\.surveyChrome) private var chrome

    private var selectedValue: String? {
        answer?.answer as? String
    }

    var body: some View {
        VStack(spacing: 16) {
            SurveyQuestionTitle(text: question.text, required: question.required ?? false, subtitle: question.subtitle)

            HStack(spacing: 16) {
                Button {
                    answer = SurveyAnswer(question_id: question.id ?? "", answer: "yes")
                } label: {
                    Text("Yes")
                        .font(.body.weight(.medium))
                        .foregroundColor(textColor)
                        .frame(maxWidth: .infinity, minHeight: RenderDefaults.surveyOptionMinHeight)
                        .surveyCard(selected: selectedValue == "yes", chrome: chrome, radius: RenderDefaults.surveyOptionRadius)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("survey.yes")

                Button {
                    answer = SurveyAnswer(question_id: question.id ?? "", answer: "no")
                } label: {
                    Text("No")
                        .font(.body.weight(.medium))
                        .foregroundColor(textColor)
                        .frame(maxWidth: .infinity, minHeight: RenderDefaults.surveyOptionMinHeight)
                        .surveyCard(selected: selectedValue == "no", chrome: chrome, radius: RenderDefaults.surveyOptionRadius)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("survey.no")
            }
        }
    }
}
