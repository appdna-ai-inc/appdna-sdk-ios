import SwiftUI

/// #2434 — a choice question's options drawn as wrapping chips or a 2-column grid (`choice_config.display_style`).
///
/// Both styles use the survey's derived chrome exactly as the rows do (`surveyCard`): the surface fill and quiet stroke
/// unselected; the accent stroke and tinted fill selected. Each option stays one button with the same accessibility
/// identifier as a row (`survey.choice.<id>`), so selection, `required` and `show_if` behave identically whatever the
/// layout. Android: `SurveyChoiceLayouts.kt`; console: `SurveyPreview` (`survey-option-chip` / `survey-option-grid`).
struct SurveyChoiceStyledOptions: View {
    let options: [SurveyQuestionOption]
    let style: SurveyChoiceDisplayStyle
    let multi: Bool
    let isSelected: (String) -> Bool
    let onTap: (String) -> Void
    var textColor: Color = .primary
    @SwiftUI.Environment(\.surveyChrome) private var chrome

    var body: some View {
        switch style {
        case .grid:
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: RenderDefaults.surveyOptionGap),
                          GridItem(.flexible(), spacing: RenderDefaults.surveyOptionGap)],
                spacing: RenderDefaults.surveyOptionGap
            ) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in gridCell(option) }
            }
        default:
            WrapLayout(hSpacing: RenderDefaults.surveyChipGap, vSpacing: RenderDefaults.surveyChipGap) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in chip(option) }
            }
            .frame(maxWidth: .infinity, alignment: chipAlignment)
        }
    }

    /// Chips follow the question's alignment (a centred survey centres its chips).
    private var chipAlignment: Alignment {
        switch chrome.questionAlignment {
        case .center: return .center
        case .trailing: return .trailing
        default: return .leading
        }
    }

    private func chip(_ option: SurveyQuestionOption) -> some View {
        let id = option.id ?? ""
        let selected = isSelected(id)
        return Button { onTap(id) } label: {
            HStack(spacing: 6) {
                if selected && multi {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(chrome.tokens.selectedStrokeColor)
                        .accessibilityHidden(true)
                }
                if let icon = option.resolvedIcon { IconView(ref: icon, size: 16) }
                Text(option.text ?? "")
                    .font(.system(size: RenderDefaults.surveyChipFontSize, weight: .medium))
                    .foregroundColor(textColor)
                    .lineLimit(1)
            }
            .padding(.horizontal, RenderDefaults.surveyChipPaddingHorizontal)
            .frame(minHeight: RenderDefaults.surveyChipHeight)
            .surveyCard(selected: selected, chrome: chrome, radius: RenderDefaults.surveyChipHeight / 2)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("survey.choice.\(id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func gridCell(_ option: SurveyQuestionOption) -> some View {
        let id = option.id ?? ""
        let selected = isSelected(id)
        return Button { onTap(id) } label: {
            VStack(spacing: 8) {
                if let icon = option.resolvedIcon { IconView(ref: icon, size: 28) }
                Text(option.text ?? "")
                    .font(.system(size: RenderDefaults.surveyChipFontSize, weight: .medium))
                    .foregroundColor(textColor)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: RenderDefaults.surveyGridCellMinHeight)
            .surveyCard(selected: selected, chrome: chrome, radius: RenderDefaults.surveyOptionRadius)
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(chrome.tokens.selectedStrokeColor)
                        .padding(8)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: RenderDefaults.surveyOptionRadius))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("survey.choice.\(id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
