import SwiftUI

/// Emoji row selection (e.g., 😡😕😐😊😍).
struct EmojiScaleView: View {
    let question: SurveyQuestion
    @Binding var answer: SurveyAnswer?

    private var emojis: [String] {
        question.emoji_config?.emojis ?? ["😡", "😕", "😐", "😊", "😍"]
    }

    private var lowLabel: String? { question.emoji_config?.resolvedLowLabel }
    private var highLabel: String? { question.emoji_config?.resolvedHighLabel }

    private var selectedEmoji: String? {
        answer?.answer as? String
    }

    @SwiftUI.Environment(\.surveyChrome) private var chrome

    /// once a face is chosen, the others draw at full colour and 45% opacity (never a
    /// near-invisible grey on a dark survey); before any choice every face is at full strength.
    private func opacity(_ emoji: String) -> Double {
        guard let selectedEmoji else { return 1 }
        return selectedEmoji == emoji ? 1 : Double(RenderDefaults.surveyEmojiUnselectedOpacityPct) / 100
    }

    var body: some View {
        VStack(spacing: 12) {
            SurveyQuestionTitle(text: question.text, required: question.required ?? false, subtitle: question.subtitle)

            HStack(spacing: 4) {
                ForEach(emojis, id: \.self) { emoji in
                    Button {
                        answer = SurveyAnswer(question_id: question.id ?? "", answer: emoji)
                    } label: {
                        Text(emoji)
                            .font(.system(size: 36))
                            .scaleEffect(selectedEmoji == emoji ? 1.15 : 1.0)
                            .opacity(opacity(emoji))
                            .frame(width: RenderDefaults.surveyEmojiTarget, height: RenderDefaults.surveyEmojiTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(emoji)
                    .accessibilityIdentifier("survey.emoji.\(emoji)")
                    .accessibilityAddTraits(selectedEmoji == emoji ? .isSelected : [])
                    .animation(.spring(response: 0.3), value: selectedEmoji)
                    .frame(maxWidth: .infinity)
                }
            }

            // The scale's end captions, in the survey's INK-2, only when the author set one.
            if lowLabel != nil || highLabel != nil {
                HStack {
                    Text(lowLabel ?? "")
                        .accessibilityIdentifier("survey.emoji.low_label")
                    Spacer()
                    Text(highLabel ?? "")
                        .accessibilityIdentifier("survey.emoji.high_label")
                }
                .font(.system(size: RenderDefaults.surveyCaptionFontSize))
                .foregroundColor(chrome.tokens.ink2Color)
            }
        }
    }
}
