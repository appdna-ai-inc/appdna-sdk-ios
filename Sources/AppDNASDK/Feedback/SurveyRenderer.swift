import SwiftUI
import UIKit

/// Renders surveys as SwiftUI views and presents them in the appropriate style.
final class SurveyRenderer {

    func present(config: SurveyConfig, onQuestionAnswered: ((String, SurveyQuestion, SurveyAnswer) -> Void)? = nil, lifecycle: SurveyLifecycle) {
        DispatchQueue.main.async {
            guard let windowScene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first,
                  let rootVC = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
                Log.warning("No root view controller available for survey presentation")
                return
            }

            var topVC = rootVC
            while let presented = topVC.presentedViewController {
                topVC = presented
            }

            let hostingVC = Self.makeController(config: config, onQuestionAnswered: onQuestionAnswered, lifecycle: lifecycle)
            topVC.present(hostingVC, animated: true)
        }
    }

    /// The controller a survey is presented in, wired to its lifecycle.
    static func makeController(config: SurveyConfig, onQuestionAnswered: ((String, SurveyQuestion, SurveyAnswer) -> Void)? = nil,
                               lifecycle: SurveyLifecycle) -> SurveyHostingController {
            // `dismiss_allowed: false` locks the survey until Submit: the sheet refuses a swipe (`isModalInPresentation`),
            // as an in-app message does (`MessageHosting`). The thank-you after Submit closes as before.
            let lock = SurveyDismissLock(dismissAllowed: config.appearance?.dismiss_allowed)
            var view = SurveyContainerView(config: config, completion: { result in
                if case .completed = result { lock.submitted() }
                lifecycle.report(result)
            })
            view.onQuestionAnswered = onQuestionAnswered
            view.onAnsweredCount = { lifecycle.answeredCount = $0 }
            let closer = SurveyCloser()
            view.onThankYouDone = { closer.close() }
            // A bottom sheet takes the height the survey on screen needs; the view reports it.
            let fit = SurveySheetFit()
            view.onNeededHeight = { fit.update($0) }
            let hostingVC = SurveyHostingController(rootView: view)
            // Next turn: while it disappears its presenter still counts it as presented, and nothing can be shown yet.
            hostingVC.onGone = { DispatchQueue.main.async { lifecycle.gone() } }
            closer.controller = hostingVC
            closer.onClosed = { lifecycle.close() }

            switch config.appearance?.presentation ?? "modal" {
            case "fullscreen":
                hostingVC.modalPresentationStyle = .fullScreen
            case "modal":
                hostingVC.modalPresentationStyle = .pageSheet
            default: // bottom_sheet
                if #available(iOS 16.0, *) {
                    hostingVC.modalPresentationStyle = .pageSheet
                    if let sheet = hostingVC.sheetPresentationController {
                        // ONE detent, the survey's own height (capped at the sheet's maximum), re-fitted as the
                        // question changes. `[.medium(), .large()]` opened every survey at half the screen: a
                        // four-option question showed 2½ options until the sheet was dragged up, and at large a
                        // short question sat in a tall empty band (G6 walk, 2026-12-01).
                        sheet.detents = [fit.detent]
                        sheet.prefersGrabberVisible = true
                        fit.sheet = sheet
                    }
                } else {
                    hostingVC.modalPresentationStyle = .pageSheet
                }
            }

            lock.controller = hostingVC
            hostingVC.view.backgroundColor = .clear
            return hostingVC
    }
}

/// The survey's own controller: tells when it has left the screen, whoever took it off (a swipe, the host).
final class SurveyHostingController: UIHostingController<SurveyContainerView> {
    var onGone: (() -> Void)?

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Not when something was only presented over it.
        if isBeingDismissed || presentingViewController == nil { onGone?() }
    }

    deinit { onGone?() }
}

/// Whether the OS may take a survey off the screen (an iOS sheet swipe; on Android, Back on the first screen).
/// `dismiss_allowed: false` refuses it until Submit; after Submit the thank-you closes as before. Absent means allowed.
/// Android: `SurveyDismissLock.kt`, the same rule. Shared fixture `survey_dismiss_lock`.
final class SurveyDismissLock {
    let dismissAllowed: Bool
    private(set) var isSubmitted = false
    weak var controller: UIViewController? { didSet { apply() } }

    init(dismissAllowed: Bool?) { self.dismissAllowed = dismissAllowed ?? true }

    static func locked(dismissAllowed: Bool?, submitted: Bool) -> Bool { !(dismissAllowed ?? true) && !submitted }

    var locked: Bool { Self.locked(dismissAllowed: dismissAllowed, submitted: isSubmitted) }

    func submitted() { isSubmitted = true; apply() }

    private func apply() { controller?.isModalInPresentation = locked }
}

/// Takes a survey off the screen once its thank-you has been read.
final class SurveyCloser {
    weak var controller: UIViewController?
    var onClosed: () -> Void = {}
    static let retryDelay: TimeInterval = 0.3

    func close() {
        guard let controller, controller.presentingViewController != nil, !controller.isBeingDismissed else { return onClosed() }
        // Something the host (or the SDK) put over the thank-you: `dismiss` would take THAT down, so wait for it to go.
        if controller.presentedViewController != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay) { self.close() }
            return
        }
        controller.dismiss(animated: true) { self.onClosed() }
    }
}

// MARK: - Survey Container View

struct SurveyContainerView: View {
    let config: SurveyConfig
    let completion: (SurveyResult) -> Void
    var onQuestionAnswered: ((String, SurveyQuestion, SurveyAnswer) -> Void)?
    /// The thank-you has been read: take the survey off the screen. `completion` was called at Submit.
    var onThankYouDone: (() -> Void)?
    /// How many questions are answered, whenever that changes (a swipe reports it).
    var onAnsweredCount: ((Int) -> Void)?
    /// The height the survey needs to show what is on screen without scrolling (a bottom sheet fits itself to it).
    var onNeededHeight: ((CGFloat) -> Void)?
    /// Measured: the whole column, the question slot it gave the question, and the question's own height.
    @State private var columnHeight: CGFloat = 0
    @State private var slotHeight: CGFloat = 0
    @State private var questionHeight: CGFloat = 0

    @State private var currentQuestionIndex = 0
    @State private var answers: [String: SurveyAnswer] = [:] // keyed by question_id
    /// `survey_question_answered` once per question answered, not once per keystroke.
    @State private var answerEvents = SurveyAnswerEvents()
    @State private var visibleQuestions: [SurveyQuestion] = []
    @SwiftUI.Environment(\.dismiss) private var dismiss
    // Adapt survey styling to system dark/light mode.
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    // Rich media state
    @State private var showIntro = true
    @State private var showThankYou = false
    /// The thank-you's text, chosen at submit from the respondent's branch (`SurveyThankYou`).
    @State private var thankYouText: String?
    @State private var showConfetti = false

    /// Resolved theme for the current color scheme. In dark
    /// mode, any field set on theme.dark overrides theme.light;
    /// unset dark fields fall back to light (sparse overrides).
    private var theme: SurveyTheme? {
        config.appearance?.theme?.resolved(for: colorScheme == .dark ? .dark : .light)
    }

    private var backgroundColor: Color {
        Color(hex: theme?.background_color ?? (colorScheme == .dark ? "#1a1a1a" : "#FFFFFF"))
    }

    /// Background view honors a theme-level gradient when supplied
    /// (including when the dark variant provides one); otherwise falls back
    /// to the solid color. Safe-area handling is deliberately symmetric —
    /// both paths rely on the host container's padding so the gradient doesn't
    /// bleed under the status bar while the solid fill stays contained.
    @ViewBuilder
    private var backgroundView: some View {
        if let gradient = theme?.gradient {
            StyleEngine.linearGradient(from: gradient)
        } else {
            backgroundColor
        }
    }

    /// Button background honors theme.button_gradient when set.
    @ViewBuilder
    private func buttonBackground(enabled: Bool) -> some View {
        if enabled, let gradient = theme?.button_gradient {
            StyleEngine.linearGradient(from: gradient)
        } else {
            enabled ? buttonColor : buttonColor.opacity(Double(RenderDefaults.surfaceDisabledOpacityPct) / 100)
        }
    }

    /// Unstyled text takes its ink from the survey's authored background (a gradient counts as busy), and follows the
    /// phone only when no background is authored — the shared surface-ink rule (`dto_parsing/screen_surface_ink`).
    private var textColor: Color { Color(hex: textHex) }

    private var textHex: String {
        let backdrop: GoogleMapsAttribution.Backdrop = theme?.gradient != nil ? .busy : .plain(hex: theme?.background_color)
        let light = GoogleMapsAttribution.needsLightInk(on: backdrop, darkAppearance: colorScheme == .dark)
        return theme?.text_color ?? (light ? "#FFFFFF" : "#1a1a1a")
    }

    /// the surface colour chrome derives from — a gradient's FIRST stop, else the solid fill.
    private var surfaceHex: String {
        if let first = theme?.gradient?.stops?.first?.color, SurfaceChrome.parse(first) != nil { return first }
        return theme?.background_color ?? (colorScheme == .dark ? "#1a1a1a" : "#FFFFFF")
    }

    /// chrome tokens, from the survey's own background / ink / accent and the overrides.
    private var tokens: SurfaceChromeTokens {
        SurfaceChrome.resolve(
            background: surfaceHex, text: textHex, accent: theme?.accent_color ?? SurfaceChrome.fallbackAccent,
            optionStrokeColor: theme?.option_stroke_color, optionStrokeWidth: theme?.option_stroke_width,
            optionSelectedColor: theme?.option_selected_color, progressTrackColor: theme?.progress_track_color,
            progressFillColor: theme?.progress_fill_color, ctaHeight: theme?.cta_height,
            inputBackgroundColor: theme?.input_background_color, inputBorderColor: theme?.input_border_color,
            inputBorderWidth: theme?.input_border_width, inputFocusColor: theme?.input_focus_color,
            inputTextColor: theme?.input_text_color, inputPlaceholderColor: theme?.input_placeholder_color,
            inputCornerRadius: theme?.input_corner_radius)
    }

    /// What every question view draws its chrome from (`SurveyChrome`). The question title defaults to 22pt
    /// semibold, left-aligned; an authored family / size / weight / alignment wins.
    private var chrome: SurveyChrome {
        SurveyChrome(
            tokens: tokens, text: textColor, accent: accentColor,
            questionFont: FontResolver.font(family: theme?.font_family,
                                            size: theme?.question_font_size ?? Double(RenderDefaults.surveyQuestionFontSize),
                                            weight: themeWeight ?? 600),
            questionAlignment: themeTextAlignment,
            requiredMarker: theme?.requiredMarker ?? .none,
            subtitleFont: FontResolver.font(family: theme?.font_family,
                                            size: theme?.resolvedSubtitleFontSize ?? 15, weight: 400),
            subtitleColor: theme?.subtitle_color.map { Color(hex: $0) },
            balancedTitle: TextWrap.isBalanced(theme?.text_wrap))
    }

    /// The primary CTA (Next / Submit): `ctaHeight` tall, radius 14, 17pt semibold, 40% when disabled.
    private func primaryCTA(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: RenderDefaults.surfaceCtaFontSize, weight: .semibold))
                .foregroundColor(buttonTextColor)
                .frame(maxWidth: .infinity)
                .frame(height: CGFloat(tokens.ctaHeight))
                .background(buttonBackground(enabled: true))
                .clipShape(RoundedRectangle(cornerRadius: RenderDefaults.surfaceCtaRadius, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: RenderDefaults.surfaceCtaRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .opacity(canAdvance ? 1 : Double(RenderDefaults.surfaceDisabledOpacityPct) / 100)
        .disabled(!canAdvance)
    }

    private var accentColor: Color {
        Color(hex: theme?.accent_color ?? "#6366f1")
    }

    private var buttonColor: Color {
        Color(hex: theme?.button_color ?? "#6366f1")
    }

    private var buttonTextColor: Color {
        Color(hex: theme?.button_text_color ?? "#FFFFFF")
    }

    /// Resolve font from theme. Honors question_font_size
    /// and font_weight when the (possibly dark-merged) theme supplies them.
    private var themeFont: Font? {
        let fontFamily = theme?.font_family
        let size = theme?.question_font_size
        let weight = themeWeight
        if fontFamily == nil && size == nil && weight == nil { return nil }
        return FontResolver.font(family: fontFamily, size: size, weight: weight)
    }

    private var themeWeight: Int? {
        switch theme?.font_weight {
        case "medium": return 500
        case "semibold": return 600
        case "bold": return 700
        case "normal": return 400
        default: return nil
        }
    }

    /// What an unstyled question draws (the theme font, else the 17pt body), so a partial
    /// `question_text_style` is MERGED over it, as Android merges over its theme-sized base. The
    /// legacy overload resolved every unset field to 16pt and so shrank the option labels (which
    /// carry no font of their own) whenever a style set only a colour.
    private func styledQuestion<V: View>(_ view: V) -> AnyView {
        let style = config.appearance?.question_text_style
        let override: Color? = style?.color == nil ? textColor : nil
        // Unstyled: unchanged, the theme colour only.
        guard style != nil else { return AnyView(view.applyTextStyle(nil, colorOverride: override)) }
        // Merged over the question's own defaults, not the legacy 16pt.
        return view.applyTextStyle(style, defaults: questionTextDefaults, colorOverride: override)
    }

    private var questionTextDefaults: TextStyleDefaults {
        TextStyleDefaults(font: themeFont ?? .body, size: theme?.question_font_size ?? 17,
                          weight: themeWeight ?? 400, family: theme?.font_family,
                          alignment: theme?.text_align, color: textColor)
    }

    /// Text alignment honored when theme declares it.
    private var themeTextAlignment: TextAlignment {
        switch theme?.text_align {
        case "left": return .leading
        case "right": return .trailing
        case "center": return .center
        default: return .leading
        }
    }

    /// The current question and its image: laid out once, inside the centred column when it fits and inside a
    /// ScrollView when it does not.
    @ViewBuilder
    private var questionArea: some View {
        questionAreaContent
            // Its own height wherever it is laid out (centred, or inside the scroll view): what the sheet fits to.
            .background(SurveyHeightReader { questionHeight = $0; reportNeededHeight() })
    }

    /// Every question on the screen, in order, 28pt apart (one question: exactly the single-question layout).
    @ViewBuilder
    private var questionAreaContent: some View {
        VStack(spacing: 28) {
            ForEach(pageQuestions, id: \.id) { question in
                questionBlock(question)
            }
        }
    }

    /// One question with its image.
    @ViewBuilder
    private func questionBlock(_ question: SurveyQuestion) -> some View {
        VStack(spacing: 16) {
            // Question-level image (above the question; `trailing` draws it beside the title instead)
            if let imageUrl = question.image_url, question.imagePosition == .top, !question.isInfo {  // an info item draws its own image
                if question.imageStyle == .avatar {
                    // `image_style: avatar`: a small circle at the leading edge, above the question.
                    MediaImageView(url: imageUrl, maxHeight: SurveyQuestionImageStyle.avatarSize, cornerRadius: SurveyQuestionImageStyle.avatarSize / 2)
                        .frame(width: SurveyQuestionImageStyle.avatarSize, height: SurveyQuestionImageStyle.avatarSize)
                        .clipShape(Circle())
                        .authoredImageAccessibility(nil)
                        .accessibilityIdentifier("survey.question.avatar")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                } else {
                MediaImageView(url: imageUrl, maxHeight: 140, cornerRadius: 8)
                    .padding(.horizontal)
                    // No description can be authored for this image, so it is decorative: VoiceOver skips it (AuthoredImageAccessibility).
                    .authoredImageAccessibility(nil)
                }
            }

            // The question: apply style engine + theme font. Honor theme.text_align.
            // The theme's text colour reaches the question unless the style authors
            // its own: chained after the style, it lost to the `.primary` a colourless
            // style applies closest to the text.
            styledQuestion(questionView(for: question))
                .font(themeFont)
                .foregroundColor(textColor)
                .multilineTextAlignment(themeTextAlignment)
                // the title draws the image beside itself when the question asks for it (`SurveyQuestionTitle`).
                .environment(\.surveyTitleThumbnailURL, question.imagePosition == .trailing ? question.image_url : nil)
        }
    }

    // MARK: - Screens (several questions on one screen)

    /// The questions on this screen: `currentQuestionIndex` is a screen's first question, and consecutive visible
    /// questions with its `page` share the screen (`SurveyPages`). A question with no page is a screen of its own.
    private var pageRange: Range<Int> {
        guard currentQuestionIndex < visibleQuestions.count else { return currentQuestionIndex..<currentQuestionIndex }
        return SurveyPages.range(visibleQuestions, containing: currentQuestionIndex)
    }

    private var pageQuestions: [SurveyQuestion] { Array(visibleQuestions[pageRange]) }

    /// Several questions share this screen: they scroll together (never the centred single-question layout).
    private var isMultiQuestionPage: Bool { pageRange.count > 1 }

    /// This screen's number and the screen count, for the progress bar.
    private var pagePosition: (number: Int, count: Int) {
        let starts = SurveyPages.starts(visibleQuestions)
        let n = (starts.lastIndex(where: { $0 <= pageRange.lowerBound }) ?? 0) + 1
        return (n, max(1, starts.count))
    }

    /// The last screen: its CTA is Submit.
    private var isLastPage: Bool { pageRange.upperBound >= visibleQuestions.count }

    /// Where a question that fits sits: under a header / progress bar it starts at the top, else it is centred.
    private var questionAlignment: SurveyQuestionAlignment {
        .resolve(headerTitle: config.appearance?.headerTitle, showProgress: config.appearance?.show_progress)
    }

    /// What the survey needs to show without scrolling: everything around the question slot as laid out, plus the
    /// question at its own height and the room the centring spacers keep. The sheet is fitted to it.
    private func reportNeededHeight() {
        guard columnHeight > 0 else { return }
        let question = slotHeight > 0 ? questionHeight + SurveySheetFit.centringAllowance : 0
        onNeededHeight?(columnHeight - slotHeight + question)
    }

    /// The layout of every question that fits: centred between two Spacers, or at the top over one.
    private var centredQuestion: some View {
        VStack(spacing: 16) {
            if questionAlignment == .center { Spacer() }
            questionArea
                .padding(.top, questionAlignment == .top ? 8 : 0)
            Spacer()
        }
        .accessibilityIdentifier("survey.question_area.\(questionAlignment.rawValue)")
    }

    /// The question on screen is answered by typing (its editor sizes and scrolls itself).
    private var isTypedQuestion: Bool {
        guard !isMultiQuestionPage, currentQuestionIndex < visibleQuestions.count else { return false }
        return SurveyAnswerEvents.typed.contains(visibleQuestions[currentQuestionIndex].type ?? "")
    }

    var body: some View {
        // A survey's default colours follow its own background, which an author may set against the phone's appearance.
        surveyBody.resolvesAppearance(onFill: theme?.background_color, darkAppearance: colorScheme == .dark)
    }

    @ViewBuilder
    private var surveyBody: some View {
        ZStack {
            VStack(spacing: 16) {
                // Intro Lottie animation
                if showIntro, let introUrl = theme?.intro_lottie_url {
                    LottieBlockView(block: LottieBlock(
                        lottie_url: introUrl,
                        autoplay: true, loop: false, speed: 1.0,
                        width: nil, height: 120, alignment: "center",
                        play_on_scroll: nil, play_on_tap: nil
                    ))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            withAnimation { showIntro = false }
                        }
                    }
                }

                // Thank-you screen with Lottie + confetti
                if showThankYou {
                    VStack(spacing: 16) {
                        if let thankUrl = theme?.thankyou_lottie_url {
                            LottieBlockView(block: LottieBlock(
                                lottie_url: thankUrl,
                                autoplay: true, loop: false, speed: 1.0,
                                width: nil, height: 140, alignment: "center",
                                play_on_scroll: nil, play_on_tap: nil
                            ))
                        } else {
                            // No authored animation: a check in the survey's accent, so the thank-you reads as done.
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 44))
                                .foregroundColor(accentColor)
                                .accessibilityHidden(true)
                        }
                        // Interpolate thank-you text
                        Text(TemplateEngine.shared.interpolate(
                            thankYouText ?? theme?.thank_you_text ?? SurveyThankYou.defaultText,
                            context: TemplateEngine.shared.buildContext(surface: .other)
                        ))
                            .font(.title2.bold())
                            .foregroundColor(textColor)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("survey.thank_you")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                } else if !showIntro || theme?.intro_lottie_url == nil {
                    // the optional header bar: Back, the title, ✕.
                    if let headerTitle = config.appearance?.headerTitle {
                        surveyHeader(headerTitle)
                    }
                    // Progress indicator
                    if (config.appearance?.show_progress ?? false) && !visibleQuestions.isEmpty {
                        // a 4pt track in the survey's own ink blended into its background, the fill in the accent.
                        GeometryReader { geo in
                            let share = CGFloat(pagePosition.number) / CGFloat(pagePosition.count)
                            ZStack(alignment: .leading) {
                                Capsule().fill(tokens.progressTrackColor)
                                Capsule().fill(tokens.progressFillColor)
                                    .frame(width: geo.size.width * min(1, share))
                            }
                        }
                        .frame(height: RenderDefaults.surveyProgressHeight)
                        .accessibilityElement()
                        .accessibilityLabel("Progress")
                        .accessibilityIdentifier("survey.progress")
                        .accessibilityValue(isMultiQuestionPage || pagePosition.count != visibleQuestions.count
                            ? "Page \(pagePosition.number) of \(pagePosition.count)"
                            : "Question \(pagePosition.number) of \(pagePosition.count)")
                    }

                    // A question taller than the room scrolls, and the navigation below stays pinned. In a plain
                    // VStack between two Spacers, a 5–6 option choice at the bottom sheet's medium detent cut its text
                    // to one line and drew its Submit half off the sheet, with nothing to scroll. A question that fits
                    // is laid out exactly as before, centred between two Spacers; only one that does not fit is put in
                    // a ScrollView. A typed answer keeps the plain layout: its editor has a bounded height and scrolls
                    // itself, and switching layouts while the keyboard shrinks the room would rebuild the editor and
                    // drop its focus.
                    if isMultiQuestionPage {
                        // Several questions on one screen always scroll together, so a typed answer among them never
                        // switches layout (and drops its focus) when the keyboard shrinks the room.
                        ScrollView(.vertical, showsIndicators: true) {
                            questionArea
                                .padding(.vertical, 8)
                        }
                        // the sheet fits to a several-question screen exactly as to a single question.
                        .background(SurveyHeightReader { slotHeight = $0; reportNeededHeight() })
                        .onDisappear { slotHeight = 0; questionHeight = 0; reportNeededHeight() }
                    } else if isTypedQuestion {
                        centredQuestion
                    } else {
                        ViewThatFits(in: .vertical) {
                            centredQuestion
                            ScrollView(.vertical, showsIndicators: true) {
                                questionArea
                                    .padding(.vertical, 8)
                            }
                        }
                        .background(SurveyHeightReader { slotHeight = $0; reportNeededHeight() })
                        .onDisappear { slotHeight = 0; questionHeight = 0; reportNeededHeight() }
                    }

                    // Navigation: the full-width primary CTA, Back beside it once past the first question, and a
                    // quiet "Not now" text link under it when dismissal is allowed.
                    HStack(spacing: 12) {
                        // the selection counter beside the CTA ("Choose up to 3  2/3").
                        if let limited = pageQuestions.first(where: { $0.type == "multi_choice" && $0.maxSelections != nil }),
                           let max = limited.maxSelections {
                            selectionCounter(limited, max: max)
                        }
                        if pageRange.lowerBound > 0 && !headerDrawsBack {
                            Button("Back") {
                                // To the first question of the previous screen.
                                currentQuestionIndex = SurveyPages.start(visibleQuestions, containing: pageRange.lowerBound - 1)
                            }
                            .accessibilityIdentifier("survey.back")
                            .font(.system(size: RenderDefaults.surfaceCtaFontSize, weight: .medium))
                            .foregroundColor(accentColor)
                            .frame(minWidth: 44, minHeight: CGFloat(tokens.ctaHeight))
                        }

                        if !isLastPage {
                            primaryCTA("Next", id: "survey.next") {
                                advanceQuestion()
                                // Haptic on step advance
                                HapticEngine.triggerIfEnabled(
                                    theme?.haptic?.triggers?.on_step_advance,
                                    config: theme?.haptic
                                )
                            }
                        } else {
                            primaryCTA("Submit", id: "survey.submit") {
                                submitSurvey()
                            }
                        }
                    }

                    // Dismiss link (the header's ✕ replaces it when there is a header)
                    if (config.appearance?.dismiss_allowed ?? true) && config.appearance?.headerTitle == nil {
                        Button("Not now") {
                            let answered = answers.count
                            dismiss()
                            completion(.dismissed(answeredCount: answered))
                        }
                        .accessibilityIdentifier("survey.dismiss")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(tokens.ink2Color)
                        .frame(minHeight: 44)
                    }
                }
            }
            .padding()
            .background(SurveyHeightReader { columnHeight = $0; reportNeededHeight() })
            // The survey's fill takes the whole sheet even while a short thank-you is measured and the sheet re-fits.
            .frame(maxHeight: .infinity)
            // The questions and buttons lay out in the surface column; the background below still
            // fills the sheet or the screen on a wide window.
            .appdnaSurfaceColumn()
            // Extend the survey background into the BOTTOM safe area (home-indicator
            // strip) so a bottom-sheet survey has no uncolored gap below the content.
            // The top stays contained so a gradient never bleeds under the status bar
            // (see backgroundView note above).
            //
            // 🔴 And into the SIDE safe areas. The outer display of a two-screen iPhone,
            // and its inner display in landscape, keep the status bar and camera on the trailing
            // edge, so a full-screen survey drew a black band down that side: the hosting view is
            // clear and a full-screen presentation leaves nothing behind it. A landscape phone's
            // notch side had the same gap. The content still stays inside the safe area.
            .background(backgroundView.ignoresSafeArea(.container, edges: [.bottom, .horizontal]))
            // and the TOP safe area takes the survey's SOLID surface colour (a gradient's first stop), behind the
            // background above: the gradient still never runs under the status bar, but the strip is the survey's colour,
            // not the black a clear hosting view leaves on a full-screen presentation. A sheet does not touch the top safe
            // area, so it is unchanged.
            .background(Color(hex: surfaceHex).ignoresSafeArea(.container, edges: .top))
            .applyBlurBackdrop(theme?.blur_backdrop)
            .tint(accentColor)
            .environment(\.surveyChrome, chrome)
            .onAppear {
                computeVisibleQuestions()
                // Skip intro if no lottie URL
                if theme?.intro_lottie_url == nil {
                    showIntro = false
                }
            }

            // Confetti overlay on completion
            if showConfetti, let effect = theme?.thankyou_particle_effect {
                ConfettiOverlay(effect: effect)
            }
        }
    }

    // MARK: - Header bar and selection counter

    /// The header draws Back (so the navigation row does not).
    private var headerDrawsBack: Bool {
        config.appearance?.headerTitle != nil && (config.appearance?.header_back ?? true)
    }

    private func surveyHeader(_ title: String) -> some View {
        ZStack {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(textColor)
                .lineLimit(1)
                .padding(.horizontal, 48)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("survey.header.title")
            HStack {
                if headerDrawsBack && pageRange.lowerBound > 0 {
                    Button {
                        currentQuestionIndex = SurveyPages.start(visibleQuestions, containing: pageRange.lowerBound - 1)
                    } label: {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                    }
                    .foregroundColor(textColor)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Back")
                    .accessibilityIdentifier("survey.header.back")
                }
                Spacer()
                if config.appearance?.dismiss_allowed ?? true {
                    Button {
                        let answered = answers.count
                        dismiss()
                        completion(.dismissed(answeredCount: answered))
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                    }
                    .foregroundColor(textColor)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("survey.header.close")
                }
            }
        }
        .frame(minHeight: 44)
    }

    private func selectionCounter(_ question: SurveyQuestion, max: Int) -> some View {
        let n = (answers[question.id ?? ""]?.answer as? [String])?.count ?? 0
        let caption = question.choice_config?.selection_caption?.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(spacing: 6) {
            if let caption, !caption.isEmpty {
                Text(caption).font(.system(size: 13)).foregroundColor(tokens.ink2Color).lineLimit(2)
            }
            Text("\(n)/\(max)")
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundColor(n >= max ? accentColor : textColor)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("survey.selection.counter")
    }

    // MARK: - Question routing

    /// Each arm is built in its own frame (`erasedInOwnFrame`): as one `@ViewBuilder` switch its Debug (-Onone) frame
    /// was ~166 KB of the device's 1 MB main-thread stack. A question's type is fixed, so `AnyView` gives it the same
    /// identity the `@ViewBuilder` branch did.
    func questionView(for question: SurveyQuestion) -> AnyView {
        let binding = answerBinding(for: question)
        // Interpolate question text, option text, and NPS labels
        let q = interpolatedQuestion(question)

        switch q.type ?? "" {
        case "nps":
            // Thread the resolved theme colors so the selected score honors accent_color.
            return erasedInOwnFrame { NPSQuestionView(question: q, answer: binding, accentColor: accentColor, buttonTextColor: buttonTextColor, textColor: textColor) }
        case "csat":
            return erasedInOwnFrame { CSATQuestionView(question: q, answer: binding) }
        case "rating":
            // Thread the resolved accent so filled rating icons honor accent_color.
            return erasedInOwnFrame { RatingQuestionView(question: q, answer: binding, accentColor: accentColor) }
        case "single_choice":
            // Gap #19 — pass option_style from appearance to option card views
            // Thread the resolved theme accent/text colors so the selected radio +
            // option label honor SurveyTheme.accent_color / text_color (console parity).
            return erasedInOwnFrame { SingleChoiceView(question: q, answer: binding, optionStyle: config.appearance?.option_style, accentColor: accentColor, textColor: textColor, checkColor: buttonTextColor) }
        case "multi_choice":
            // Gap #19 — pass option_style from appearance to option card views
            // Thread the resolved theme accent/text colors (console parity).
            return erasedInOwnFrame { MultiChoiceView(question: q, answer: binding, optionStyle: config.appearance?.option_style, accentColor: accentColor, textColor: textColor, checkColor: buttonTextColor) }
        case "free_text":
            return erasedInOwnFrame { FreeTextView(question: q, answer: binding) }
        case "yes_no":
            // Thread the resolved theme colors so the selected button honors accent_color.
            return erasedInOwnFrame { YesNoView(question: q, answer: binding, accentColor: accentColor, buttonTextColor: buttonTextColor, textColor: textColor) }
        case "emoji_scale":
            return erasedInOwnFrame { EmojiScaleView(question: q, answer: binding) }
        /*
         `scale` is accepted beside `likert` because Android accepts both and a stored
         question may carry either. A type this switch does not name falls to `default:` and draws
         NOTHING, which is exactly how a likert question reached a respondent as empty space.
        */
        case "info":
            // static content on the screen: no answer.
            return erasedInOwnFrame { SurveyInfoItemView(question: q) }
        case "likert", "scale":
            return erasedInOwnFrame { LikertQuestionView(question: q, answer: binding, accentColor: accentColor, buttonTextColor: buttonTextColor, textColor: textColor) }
        default:
            return AnyView(EmptyView())
        }
    }

    /// Create an interpolated copy of a survey question.
    private func interpolatedQuestion(_ question: SurveyQuestion) -> SurveyQuestion {
        let ctx = TemplateEngine.shared.buildContext(surface: .other)
        let e = TemplateEngine.shared
        return SurveyQuestion(
            id: question.id,
            type: question.type,
            text: e.interpolate(question.text ?? "", context: ctx),
            required: question.required,
            show_if: question.show_if,
            nps_config: question.nps_config.map { nps in
                NPSConfig(
                    low_label: nps.low_label.map { e.interpolate($0, context: ctx) },
                    high_label: nps.high_label.map { e.interpolate($0, context: ctx) }
                )
            },
            csat_config: question.csat_config,
            rating_config: question.rating_config,
            options: question.options?.map { opt in
                // 🔴 `emoji` has to be carried too. This init defaulted it to nil, so an authored
                // option emoji never survived the copy every rendered question goes through.
                SurveyQuestionOption(
                    id: opt.id,
                    text: e.interpolate(opt.text ?? "", context: ctx),
                    icon: opt.icon,
                    emoji: opt.emoji
                )
            },
            emoji_config: question.emoji_config,
            free_text_config: question.free_text_config,
            image_url: question.image_url,
            /*
             The anchor labels go through the SAME interpolation the NPS ones do, and they
             have to be passed EXPLICITLY: this init defaults `likert_config` to nil, so every
             rendered question would otherwise lose its labels on the way through the copy. That is
             precisely the defect the `options`/`emoji` comment above records, and the reason the
             resolved config is read here rather than the canonical field — a question authored
             under the legacy `scale_config` keeps its labels too.
            */
            likert_config: question.resolvedLikertConfig.map { lk in
                LikertConfig(
                    min: lk.min,
                    max: lk.max,
                    low_label: lk.low_label.map { e.interpolate($0, context: ctx) },
                    high_label: lk.high_label.map { e.interpolate($0, context: ctx) }
                )
            },
            // the subtitle is interpolated like the question text, and passed explicitly:
            // the init defaults it to nil, which would drop it from every rendered question.
            subtitle: question.subtitle.map { e.interpolate($0, context: ctx) },
            // passed explicitly for the same reason: chips / grid would otherwise draw as rows.
            display_style: question.choice_config?.display_style,
            // and the page, for the same reason (questionView only draws; grouping reads the decoded question).
            page: question.page,
            // the selection limit, its caption and an info item's icon ride on the copy too.
            max_selections: question.choice_config?.max_selections,
            selection_caption: question.choice_config?.selection_caption.map { e.interpolate($0, context: ctx) },
            icon: question.icon,
            // where the image sits rides on the copy too, or a thumbnail beside the title would draw above it.
            image_position: question.image_position,
            image_style: question.image_style
        )
    }

    // MARK: - Logic

    /// Every required question on the screen is answered.
    private var canAdvance: Bool {
        guard currentQuestionIndex < visibleQuestions.count else { return false }
        // an info item is never required and never answered.
        return pageQuestions.allSatisfy { q in q.isInfo || !(q.required ?? false) || answers[q.id ?? ""] != nil }
    }

    /// The questions on screen, left forward (Next / Submit): each typed answer is tracked now, once.
    private func trackLeaving() {
        guard currentQuestionIndex < visibleQuestions.count else { return }
        for q in pageQuestions {
            if let e = answerEvents.leaving(questionId: q.id ?? "") {
                onQuestionAnswered?(config.name ?? "", q, SurveyAnswer(question_id: e.questionId, answer: e.answer))
            }
        }
    }

    private func advanceQuestion() {
        trackLeaving()
        let leaving = pageRange
        computeVisibleQuestions()
        // To the first question after this screen (re-read: an answer on it may have revealed or hidden questions).
        let next = SurveyPages.end(visibleQuestions, from: SurveyPages.start(visibleQuestions, containing: min(leaving.lowerBound, max(0, visibleQuestions.count - 1))))
        if next < visibleQuestions.count {
            currentQuestionIndex = next
        }
    }

    private func submitSurvey() {
        guard !showThankYou else { return }
        trackLeaving()
        // Haptic on submit
        HapticEngine.triggerIfEnabled(
            theme?.haptic?.triggers?.on_form_submit,
            config: theme?.haptic
        )

        let allAnswers = visibleQuestions.compactMap { answers[$0.id ?? ""] }

        // EVERY submit shows a thank-you, and the survey closes when it has been read. The answers are reported NOW:
        // reported after the hold, they were lost when the app was killed during it.
        let animated = theme?.thankyou_lottie_url != nil || theme?.thankyou_particle_effect != nil
        thankYouText = SurveyThankYou.text(config: config, answers: allAnswers, themeText: theme?.thank_you_text)
        withAnimation { showThankYou = true }
        if theme?.thankyou_particle_effect != nil {
            showConfetti = true
            HapticEngine.triggerIfEnabled(.success, config: theme?.haptic)
        }
        completion(.completed(answers: allAnswers))
        DispatchQueue.main.asyncAfter(deadline: .now() + SurveyThankYou.hold(hasAnimation: animated)) {
            if let onThankYouDone { onThankYouDone() } else { dismiss() }
        }
    }

    func computeVisibleQuestions() {
        visibleQuestions = (config.questions ?? []).filter { question in
            guard let showIf = question.show_if else { return true }
            // A show_if whose question_id is blank/missing references no real
            // question — a half-configured condition, or a condition left on the
            // first question where nothing precedes it. Treat it as "no condition"
            // and SHOW the question; otherwise the survey silently renders with no
            // visible questions (an empty sheet).
            guard let questionId = showIf.question_id, !questionId.isEmpty else { return true }
            guard let prevAnswer = answers[questionId] else { return false }

            return (showIf.answer_in ?? []).contains(where: { condValue in
                matches(prevAnswer.answer, condValue.value)
            })
        }
    }

    private func matches(_ answer: Any, _ condValue: Any) -> Bool {
        ConditionEvaluator.valuesEqual(answer, condValue)
    }

    private func answerBinding(for question: SurveyQuestion) -> Binding<SurveyAnswer?> {
        let qId = question.id ?? ""
        return Binding(
            get: { answers[qId] },
            set: { newValue in
                answers[qId] = newValue
                onAnsweredCount?(answers.count)
                // Track individual question answer
                if let answer = newValue {
                    // Fire the on_option_select haptic like Android (SurveyActivity onAnswer).
                    // iOS never invoked this configurable survey trigger.
                    HapticEngine.triggerIfEnabled(theme?.haptic?.triggers?.on_option_select, config: theme?.haptic)
                    if let e = answerEvents.changed(questionId: qId, type: question.type ?? "", answer: answer.answer) {
                        onQuestionAnswered?(config.name ?? "", question, SurveyAnswer(question_id: e.questionId, answer: e.answer))
                    }
                }
                // Recompute visible questions when answers change (for conditional show_if)
                computeVisibleQuestions()
            }
        )
    }
}


/// Reports a view's laid-out height, now and whenever it changes.
struct SurveyHeightReader: View {
    let onHeight: (CGFloat) -> Void
    var body: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { onHeight(geo.size.height) }
                .onChange(of: geo.size.height) { onHeight($0) }
        }
    }
}

/**
 A bottom-sheet survey's one detent: the height the survey on screen needs, capped at the sheet's maximum.

 Until the first measurement it answers half the maximum, which is where the old medium detent opened, so the
 sheet never presents at zero. A change of more than a point re-fits the sheet with UIKit's own animation.
 */
final class SurveySheetFit {
    static let identifier = UISheetPresentationController.Detent.Identifier("ai.appdna.survey.fit")
    /// The room `centredQuestion` keeps around the question: its two 16pt gaps and the Spacers' 8pt minimums.
    static let centringAllowance: CGFloat = 48

    private(set) var height: CGFloat?
    weak var sheet: UISheetPresentationController?

    var detent: UISheetPresentationController.Detent {
        .custom(identifier: Self.identifier) { [weak self] ctx in
            Self.resolve(needed: self?.height, maximum: ctx.maximumDetentValue)
        }
    }

    /// The detent's height for a survey that needs `needed` points in a sheet whose maximum is `maximum`.
    static func resolve(needed: CGFloat?, maximum: CGFloat) -> CGFloat {
        guard let needed, needed > 0 else { return maximum * 0.5 }
        return min(ceil(needed), maximum)
    }

    /// The height before the current one, and when the current one was taken: the flip damper's memory.
    private var previousHeight: CGFloat?
    private var changedAt: TimeInterval = 0
    /// The latest report, applied once the reports go quiet.
    private var latest: CGFloat?
    private var pending: DispatchWorkItem?
    /// How long the reports must be quiet before the sheet re-fits.
    static let settle: TimeInterval = 0.2

    /**
     Whether a settled `needed` height should re-fit the sheet.

     🔴 THE MEASUREMENT FEEDS BACK INTO WHAT IT MEASURES. The column the survey reports is laid out inside the sheet,
     so re-fitting the sheet re-lays the column and reports again. Walked on a simulator: re-fitting synchronously,
     inside the sheet's own layout pass, on every report made the second question's reports alternate and the loop
     never yielded — the app froze at 100% CPU on "Next". So reports are SETTLED first (the latest one after a short
     quiet period wins, which also drops the half-laid-out heights a question change reports on its way), the re-fit
     runs outside the layout pass, and a settled height that only returns to the one the sheet just left, within half
     a second of leaving it, is the loop and is ignored.
     */
    static func shouldRefit(needed: CGFloat, current: CGFloat?, previous: CGFloat?, secondsSinceChange: TimeInterval) -> Bool {
        guard needed > 0, abs((current ?? 0) - needed) > 1 else { return false }
        if let previous, abs(previous - needed) <= 1, secondsSinceChange < 0.5 { return false }
        return true
    }

    func update(_ needed: CGFloat) {
        guard needed > 0 else { return }
        latest = needed
        // The first report sizes the sheet at once, so it never opens at the placeholder height.
        if height == nil { apply(needed); return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let value = self.latest else { return }
            self.apply(value)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settle, execute: work)
    }

    private func apply(_ needed: CGFloat) {
        let now = ProcessInfo.processInfo.systemUptime
        guard Self.shouldRefit(needed: needed, current: height, previous: previousHeight, secondsSinceChange: now - changedAt) else { return }
        previousHeight = height
        height = needed
        changedAt = now
        guard let sheet else { return }
        // Outside the current layout pass.
        DispatchQueue.main.async { sheet.animateChanges { sheet.invalidateDetents() } }
    }
}
