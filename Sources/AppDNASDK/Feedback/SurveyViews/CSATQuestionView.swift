import SwiftUI

/// Star or emoji rating (1-5 by default).
struct CSATQuestionView: View {
    let question: SurveyQuestion
    @Binding var answer: SurveyAnswer?

    private var maxRating: Int {
        question.csat_config?.resolvedMax ?? 5
    }

    private var style: String {
        question.csat_config?.style ?? "star"
    }

    @SwiftUI.Environment(\.surveyChrome) private var chrome

    private var selectedRating: Int? {
        answer?.answer as? Int
    }

    var body: some View {
        VStack(spacing: 12) {
            SurveyQuestionTitle(text: question.text, required: question.required ?? false, subtitle: question.subtitle)

            HStack(spacing: 8) {
                ForEach(1...maxRating, id: \.self) { rating in
                    Button {
                        answer = SurveyAnswer(question_id: question.id ?? "", answer: rating)
                    } label: {
                        if style == "emoji" {
                            Text(emojiFor(rating: rating, max: maxRating))
                                .font(.system(size: 32))
                                .opacity(selectedRating == nil || selectedRating == rating ? 1 : RenderDefaults.surveyEmojiUnselectedOpacityPct / 100)
                                .frame(width: RenderDefaults.surveyEmojiTarget, height: RenderDefaults.surveyEmojiTarget)
                        } else {
                            Image(systemName: (selectedRating ?? 0) >= rating ? "star.fill" : "star")
                                .font(.system(size: 28))
                                // The empty star in the survey's INK-2, never a fixed near-white grey.
                                .foregroundColor((selectedRating ?? 0) >= rating ? Color(hex: "#FBBF24") : chrome.tokens.ink2Color)
                                .frame(width: 44, height: 44)
                        }
                    }
                    .buttonStyle(.plain)
                    // A control a UI test cannot address is a control a WALK cannot
                    // operate. These are SF Symbol images inside a Button, so without an
                    // identifier a test is reduced to tapping by index and hoping the order is
                    // what it thinks. The whole survey surface had none.
                    .accessibilityIdentifier("survey.rating.\(rating)")
                    // VoiceOver read every star as "Favourite" (the SF Symbol's own name): say which one it is, as Android does.
                    .accessibilityLabel("Rating \(rating) of \(maxRating)")
                    .accessibilityAddTraits(selectedRating == rating ? .isSelected : [])
                }
            }
        }
    }

    private func emojiFor(rating: Int, max: Int) -> String {
        let emojis = ["😡", "😕", "😐", "😊", "😍"]
        let index = Int(Double(rating - 1) / Double(max - 1) * Double(emojis.count - 1))
        return emojis[min(index, emojis.count - 1)]
    }
}
