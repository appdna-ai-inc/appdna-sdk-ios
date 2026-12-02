import SwiftUI

/*
 what every survey question view draws its chrome from — the option cards, the
 scale cells, the question title and the required marker. The container resolves it once from the
 (light/dark-resolved) theme and hands it down the environment, so a question view cannot fall back
 to a hard-coded grey: an unset environment resolves the same tokens from the fallbacks.
*/
struct SurveyChrome {
    var tokens: SurfaceChromeTokens
    var text: Color
    var accent: Color
    /// The question title font: the authored family / `question_font_size` / `font_weight` over the
    /// 22pt semibold default.
    var questionFont: Font
    var questionAlignment: TextAlignment
    var requiredMarker: SurveyRequiredMarker
    /// the question subtitle: `subtitle_font_size` (default 15pt regular) in `subtitle_color`
    /// (default the derived INK-2, so it reads quieter than the question on any surface).
    var subtitleFont: Font = .system(size: 15)
    var subtitleColor: Color? = nil
    /// #2704 — `theme.text_wrap: "balance"`: the question title wraps balanced (`BalancedWrap`).
    var balancedTitle: Bool = false

    static let fallback = SurveyChrome(
        tokens: SurfaceChrome.resolve(background: nil, text: nil, accent: nil),
        text: Color(hex: SurfaceChrome.fallbackText),
        accent: Color(hex: SurfaceChrome.fallbackAccent),
        questionFont: .system(size: RenderDefaults.surveyQuestionFontSize, weight: .semibold),
        questionAlignment: .leading,
        requiredMarker: .none
    )

    var frameAlignment: Alignment {
        switch questionAlignment {
        case .center: return .center
        case .trailing: return .trailing
        default: return .leading
        }
    }
}

private struct SurveyChromeKey: EnvironmentKey {
    static let defaultValue = SurveyChrome.fallback
}

extension EnvironmentValues {
    var surveyChrome: SurveyChrome {
        get { self[SurveyChromeKey.self] }
        set { self[SurveyChromeKey.self] = newValue }
    }
}

/// The question text, at the chrome's font and alignment, with the required marker (`none` draws
/// nothing, `label` a 13pt INK-2 "Required" caption under it, `dot` a 6pt accent dot after it).
struct SurveyQuestionTitle: View {
    let text: String?
    let required: Bool
    /// the helper line under the question; nil or blank draws nothing.
    var subtitle: String? = nil
    @SwiftUI.Environment(\.surveyChrome) private var chrome
    /// the question's image when it is drawn BESIDE the title (`image_position: trailing`); nil draws none.
    @SwiftUI.Environment(\.surveyTitleThumbnailURL) private var thumbnailURL

    var body: some View {
        if let raw = thumbnailURL?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                titleColumn
                MediaImageView(url: raw, maxHeight: SurveyQuestionImagePosition.thumbnailSize, cornerRadius: 12)
                    .frame(width: SurveyQuestionImagePosition.thumbnailSize, height: SurveyQuestionImagePosition.thumbnailSize)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    // No description can be authored for this image, so it is decorative (AuthoredImageAccessibility).
                    .authoredImageAccessibility(nil)
                    .accessibilityIdentifier("survey.question.thumbnail")
            }
        } else {
            titleColumn
        }
    }

    private var titleColumn: some View {
        VStack(alignment: horizontal, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                InlineRichText.text(text ?? "", linkColor: chrome.accent)
                    .font(chrome.questionFont)
                    .multilineTextAlignment(chrome.questionAlignment)
                    .fixedSize(horizontal: false, vertical: true)
                    .balancedWrap(chrome.balancedTitle)
                if required && chrome.requiredMarker == .dot {
                    Circle()
                        .fill(chrome.accent)
                        .frame(width: RenderDefaults.surveyRequiredDot, height: RenderDefaults.surveyRequiredDot)
                        .alignmentGuide(.firstTextBaseline) { d in d[.bottom] + 4 }
                        .accessibilityLabel("Required")
                        .accessibilityIdentifier("survey.required.dot")
                }
            }
            if let subtitle = subtitle?.trimmingCharacters(in: .whitespacesAndNewlines), !subtitle.isEmpty {
                InlineRichText.text(subtitle, linkColor: chrome.accent)
                    .font(chrome.subtitleFont)
                    .foregroundColor(chrome.subtitleColor ?? chrome.tokens.ink2Color)
                    .multilineTextAlignment(chrome.questionAlignment)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("survey.question.subtitle")
            }
            if required && chrome.requiredMarker == .label {
                Text("Required")
                    .font(.system(size: RenderDefaults.surveyCaptionFontSize))
                    .foregroundColor(chrome.tokens.ink2Color)
                    .accessibilityIdentifier("survey.required.label")
            }
        }
        .frame(maxWidth: .infinity, alignment: chrome.frameAlignment)
    }

    private var horizontal: HorizontalAlignment {
        switch chrome.questionAlignment {
        case .center: return .center
        case .trailing: return .trailing
        default: return .leading
        }
    }
}

extension View {
    /// A choice card or scale cell: `surface` fill + `stroke`, or, selected, `selectedFill` +
    /// `selectedStroke` at `selectedStrokeWidth`.
    func surveyCard(selected: Bool, chrome: SurveyChrome, radius: CGFloat) -> some View {
        let t = chrome.tokens
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background(shape.fill(selected ? t.selectedFillColor : t.surfaceColor))
            .overlay(shape.strokeBorder(selected ? t.selectedStrokeColor : t.strokeColor,
                                        lineWidth: CGFloat(selected ? t.selectedStrokeWidth : t.strokeWidth)))
            .contentShape(shape)
    }
}

/// The leading indicator of a choice card: a ring (single) or a rounded square (multi) in `stroke`,
/// filled with `selectedStroke` and a check in the button text colour when selected.
struct SurveyChoiceIndicator: View {
    let selected: Bool
    let multi: Bool
    let checkColor: Color
    @SwiftUI.Environment(\.surveyChrome) private var chrome

    var body: some View {
        let t = chrome.tokens
        ZStack {
            if multi {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(selected ? t.selectedStrokeColor : Color.clear)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(selected ? t.selectedStrokeColor : t.strokeColor, lineWidth: 2)
            } else {
                Circle().fill(selected ? t.selectedStrokeColor : Color.clear)
                Circle().strokeBorder(selected ? t.selectedStrokeColor : t.strokeColor, lineWidth: 2)
            }
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(checkColor)
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}


private struct SurveyTitleThumbnailKey: EnvironmentKey { static let defaultValue: String? = nil }

extension EnvironmentValues {
    /// the image a survey question draws beside its title (`image_position: trailing`), set by the survey renderer.
    var surveyTitleThumbnailURL: String? {
        get { self[SurveyTitleThumbnailKey.self] }
        set { self[SurveyTitleThumbnailKey.self] = newValue }
    }
}
