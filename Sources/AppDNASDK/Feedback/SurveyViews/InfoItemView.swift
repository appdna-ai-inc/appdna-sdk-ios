import SwiftUI

/// #2557 — a survey `info` item: static content between questions ("Does the bike need repairs?" + a paragraph),
/// drawn as an optional icon or image, a heading (`text`) and a paragraph (`subtitle`) in the survey's own chrome.
/// It takes no answer and is never required.
struct SurveyInfoItemView: View {
    let question: SurveyQuestion
    @SwiftUI.Environment(\.surveyChrome) private var chrome

    var body: some View {
        VStack(alignment: horizontal, spacing: 8) {
            if let icon = question.icon {
                IconView(ref: icon, size: 28)
                    .foregroundColor(chrome.accent)
            } else if let url = question.image_url.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Color.clear }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 140)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            }
            if let heading = question.text?.trimmingCharacters(in: .whitespacesAndNewlines), !heading.isEmpty {
                InlineRichText.text(heading, linkColor: chrome.accent)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(chrome.text)
                    .multilineTextAlignment(chrome.questionAlignment)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            if let body = question.displaySubtitle {
                InlineRichText.text(body, linkColor: chrome.accent)
                    .font(.system(size: 15))
                    .foregroundColor(chrome.tokens.ink2Color)
                    .multilineTextAlignment(chrome.questionAlignment)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: chrome.frameAlignment)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("survey.info.\(question.id ?? "")")
    }

    private var horizontal: HorizontalAlignment {
        switch chrome.questionAlignment {
        case .center: return .center
        case .trailing: return .trailing
        default: return .leading
        }
    }
}
