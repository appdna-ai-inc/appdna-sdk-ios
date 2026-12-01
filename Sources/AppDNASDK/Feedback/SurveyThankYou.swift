import Foundation

/**
 What a survey says once it is submitted, and how long it says it.

 🔴 A submitted survey used to close with no acknowledgement at all unless a thank-you Lottie or particle effect was
 authored: `submitSurvey()` dismissed in the same frame (G6 device walk, 2026-12-01, #2570). Every submit now holds a
 thank-you screen before the survey closes.

 The text, in order:
  1. the respondent's own follow-up branch, when that branch is `show_message` with a message
     (`follow_up_actions.on_positive.message` is the console's "thank-you message" field);
  2. the theme's `thank_you_text`;
  3. "Thank you!".

 Mirrors Android `SurveyThankYou.kt`; pinned on both by the shared fixture `dto_parsing/survey_thank_you`.
 */
public enum SurveyThankYou {
    public static let defaultText = "Thank you!"
    /// Seconds the thank-you stays up: long enough to read, longer when an animation was authored.
    public static let plainHold: TimeInterval = 1.6
    public static let animatedHold: TimeInterval = 2.5

    public static func text(sentiment: SurveySentiment, actions: SurveyFollowUpActions?, themeText: String?) -> String {
        let branch: FollowUpAction?
        switch sentiment {
        case .positive: branch = actions?.on_positive
        case .negative: branch = actions?.on_negative
        case .neutral: branch = actions?.on_neutral
        }
        if branch?.action == "show_message",
           let message = branch?.message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
            return message
        }
        if let theme = themeText?.trimmingCharacters(in: .whitespacesAndNewlines), !theme.isEmpty { return theme }
        return defaultText
    }

    public static func hold(hasAnimation: Bool) -> TimeInterval { hasAnimation ? animatedHold : plainHold }

    /// The text for a submitted `config` answered with `answers`: the sentiment is the follow-up rule's own.
    static func text(config: SurveyConfig, answers: [SurveyAnswer], themeText: String?) -> String {
        let sentiment: SurveySentiment
        if let first = answers.first {
            sentiment = SurveySentimentRule.resolve(
                surveyType: config.survey_type,
                answer: first.answer,
                emojiScale: config.questions?.first { ($0.id ?? "") == first.question_id }?.emoji_config?.emojis)
        } else {
            sentiment = .neutral
        }
        return text(sentiment: sentiment, actions: config.follow_up_actions, themeText: themeText)
    }
}
