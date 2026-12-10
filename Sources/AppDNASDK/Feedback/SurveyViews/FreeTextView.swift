import SwiftUI

/// Multi-line text input with character count.
struct FreeTextView: View {
    let question: SurveyQuestion
    @Binding var answer: SurveyAnswer?
    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    private var maxLength: Int {
        question.free_text_config?.max_length ?? 500
    }

    private var placeholder: String {
        question.free_text_config?.placeholder ?? "Type your answer..."
    }

    @SwiftUI.Environment(\.surveyChrome) private var chrome

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SurveyQuestionTitle(text: question.text, required: question.required ?? false, subtitle: question.subtitle)

            // a surface-filled field with a 1pt quiet stroke, 16pt padding, an INK-2
            // placeholder, at least 120pt tall, no resize handle.
            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .accessibilityIdentifier("survey.freetext")
                    .focused($isFocused)
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 15))
                    .foregroundColor(chrome.tokens.inputInk.map { Color(hex: $0) } ?? chrome.text)
                    // TextEditor insets its text ~5pt horizontally and ~8pt vertically itself.
                    .padding(.horizontal, RenderDefaults.surveyFreeTextPadding - 5)
                    .padding(.vertical, RenderDefaults.surveyFreeTextPadding - 8)
                    .frame(minHeight: RenderDefaults.surveyFreeTextMinHeight, maxHeight: 200)
                    .onChange(of: text) { newValue in
                        if newValue.count > maxLength {
                            text = String(newValue.prefix(maxLength))
                        }
                        answer = SurveyAnswer(question_id: question.id ?? "", answer: text)
                    }

                if text.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 15))
                        .foregroundColor(chrome.tokens.inputPlaceholderColor)
                        .padding(RenderDefaults.surveyFreeTextPadding)
                        .allowsHitTesting(false)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: CGFloat(chrome.tokens.inputRadius), style: .continuous).fill(chrome.tokens.inputFillColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CGFloat(chrome.tokens.inputRadius), style: .continuous)
                    .strokeBorder(isFocused ? chrome.tokens.inputFocusStrokeColor : chrome.tokens.inputStrokeColor,
                                  lineWidth: isFocused ? CGFloat(chrome.tokens.inputFocusStrokeWidth) : CGFloat(chrome.tokens.inputStrokeWidth))
            )
            .onTapGesture {
                isFocused = true
            }

            HStack {
                Spacer()
                Text("\(text.count)/\(maxLength)")
                    .font(.system(size: RenderDefaults.surveyCaptionFontSize))
                    .foregroundColor(chrome.tokens.ink2Color)
            }
        }
    }
}
