import CoreGraphics

/// #2963: the flow's progress indicator is inset 16 from each side of the screen for every drawn style (dots,
/// segmented_bar, continuous_bar; unset = continuous_bar), as the console wraps it in `px-4`; a `fraction` label is
/// centred text with no inset and `none` draws nothing. Android same; fixture `dto_parsing/progress_bar_inset`.
enum ProgressBarInset {
    static func inset(_ style: String?) -> CGFloat {
        switch style ?? "continuous_bar" {
        case "fraction", "none": return 0
        default: return 16
        }
    }
}
