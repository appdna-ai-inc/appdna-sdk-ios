import Foundation

// MARK: - Firestore schema types for surveys

/// Root config from Firestore `/config/surveys`.
struct SurveyRoot: Codable {
    let version: Int?
    let surveys: [String: SurveyConfig]?
}

/// A single survey definition.
public struct SurveyConfig: Codable {
    public let name: String?
    public let survey_type: String? // "nps", "csat", "custom"
    /// A question that cannot decode costs that question, not the survey.
    @LenientArray public var questions: [SurveyQuestion]?
    public let trigger_rules: SurveyTriggerRules?
    public let appearance: SurveyAppearance?
    public let follow_up_actions: SurveyFollowUpActions?
    /// A name an app can ask for this survey by, instead of its id. Several surveys may share one.
    public let placement: String?
    /// The served survey's version counter. Stamped on its events as `content_version`.
    public var version: Int? = nil
    /// The item whose content this survey is serving while Serve instead has swapped it. Absent otherwise.
    public var served_from: ServedFrom? = nil
    /// Who may see this survey: `{priority, match_mode, conditions}` or a bare rule list, evaluated against the
    /// user's traits and the stored install attribution (`attribution.<field>`, `attribution.param.<key>`). Nil: everyone.
    public var audience_rules: AnyCodable? = nil
}

/// A single survey question.
/// Choice config wrapper — Firestore nests options inside choice_config
public struct ChoiceConfig: Codable {
    /// One malformed option costs that option.
    @LenientArray public var options: [SurveyQuestionOption]?
    /// How the options are drawn: `rows` (default), `chips` or `grid`. Lenient: a value of the wrong type is
    /// ignored (rows) and costs nothing else. Read it through `SurveyQuestion.choiceDisplayStyle`.
    @LenientScalar public var display_style: String?
    /// multi_choice: at most this many options can be picked; further taps are ignored, and an "n/max" counter
    /// is drawn beside the CTA. A whole number of at least 1, else no limit (`SurveySelectionLimit`).
    @LenientScalar public var max_selections: Double?
    /// an optional caption drawn before that counter ("Choose up to 3").
    @LenientScalar public var selection_caption: String?

    public init(options: [SurveyQuestionOption]? = nil, display_style: String? = nil, max_selections: Double? = nil, selection_caption: String? = nil) {
        self._options = LenientArray(wrappedValue: options)
        self._display_style = LenientScalar(wrappedValue: display_style)
        self._max_selections = LenientScalar(wrappedValue: max_selections)
        self._selection_caption = LenientScalar(wrappedValue: selection_caption)
    }
}

/// How a choice question's options are drawn. Anything but `chips` / `grid` (trimmed, any case) is `rows`,
/// so an unknown value from a newer console draws the default rather than nothing. Fixture:
/// `dto_parsing/survey_choice_display_style` (Android `SurveyChoiceDisplayStyle.resolve`, console `SurveyPreview`).
public enum SurveyChoiceDisplayStyle: String {
    case rows, chips, grid

    public static func resolve(_ raw: String?) -> SurveyChoiceDisplayStyle {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "chips": return .chips
        case "grid": return .grid
        default: return .rows
        }
    }
}

public struct SurveyQuestion: Codable {
    public let id: String?
    public let type: String? // "nps", "csat", "rating", "single_choice", "multi_choice", "free_text", "yes_no", "emoji_scale"
    public let text: String?
    /// optional helper line drawn under the question ("Select all that apply").
    public let subtitle: String?
    public let required: Bool?
    public let show_if: ShowIfCondition?
    /// Several questions on one screen: consecutive visible questions with the same `page` share a screen, one
    /// Next / Submit and one check that every required answer is in (`SurveyPages`). Absent: a screen of its own.
    /// Lenient: a value of the wrong type is ignored, as Android ignores it, and costs nothing else.
    @LenientScalar public var page: Double?

    // Type-specific configs
    public let nps_config: NPSConfig?
    public let csat_config: CSATConfig?
    public let rating_config: RatingConfig?
    public let choice_config: ChoiceConfig?     // Firestore format
    /*
     THE FIELD THAT DROPPED A WHOLE SURVEY.

     It maps from the bare key `options`, and a stored survey on dev holds a DICTIONARY there. iOS
     threw, which failed the question, which failed the survey, and the SDK dropped the whole
     document and carried on — so the survey did not exist on iPhone and did exist on Android,
     which reads `as? List<*>` and gets null. Lenient now: a dictionary yields nil and `choice_config.options` answers instead.
    */
    @LenientArray private var _options: [SurveyQuestionOption]?  // Legacy flat format
    public let emoji_config: EmojiConfig?
    public let free_text_config: FreeTextConfig?
    /*
     The likert scale. Android has rendered one since its first survey release and iOS had
     no field for it at all, so `SurveyRenderer`'s `default:` arm drew an EmptyView: the question
     text appeared and the control did not. The owner's call was to make it real on every surface
     rather than retire it.

     Two spellings, as on Android: `likert_config` is canonical and `scale_config` is the legacy
     alias, resolved by {@link resolvedLikertConfig} the same way `options` resolves against
     `choice_config`.
    */
    public let likert_config: LikertConfig?
    private let scale_config: LikertConfig?
    // Question-level image
    public let image_url: String?
    /// where the question image sits: `top` (above the question, the default) or `trailing` (a small rounded
    /// thumbnail beside the question title). Read it through `imagePosition`.
    @LenientScalar public var image_position: String?
    /// how the image ABOVE the question is drawn: `avatar` (a 40pt circle at the leading edge) or the banner (default).
    /// Read it through `imageStyle`.
    @LenientScalar public var image_style: String?
    /// an `info` item's icon (drawn above its heading). Lenient: a malformed icon costs only the icon.
    @LenientScalar public var icon: IconReference?

    /// an `info` item: static content (heading = `text`, paragraph = `subtitle`, optional icon / image) that
    /// can share a screen with questions. It has no answer, is never required, and is skipped by every answer check.
    public var isInfo: Bool { (type ?? "").trimmingCharacters(in: .whitespaces).lowercased() == "info" }

    /// Where the question image is drawn (`SurveyQuestionImagePosition`).
    public var imagePosition: SurveyQuestionImagePosition { .resolve(image_position) }
    /// How the image above the question is drawn (`SurveyQuestionImageStyle`).
    public var imageStyle: SurveyQuestionImageStyle { .resolve(image_style) }

    /// The selection limit of a multi_choice question: nil = no limit.
    public var maxSelections: Int? { SurveySelectionLimit.resolve(choice_config?.max_selections) }

    /// Resolved options — prefer choice_config.options, fall back to flat options
    public var options: [SurveyQuestionOption]? { choice_config?.options ?? _options }

    /// How this question's options are drawn: rows unless `choice_config.display_style` says chips / grid.
    public var choiceDisplayStyle: SurveyChoiceDisplayStyle { .resolve(choice_config?.display_style) }

    /// The subtitle to draw: trimmed, and nil when absent, null or blank (nothing is drawn).
    public var displaySubtitle: String? {
        guard let s = subtitle?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    /// The question's page number: a whole number of at least 1, else nil (a screen of its own).
    public var pageNumber: Int? {
        guard let p = page, p.isFinite, p >= 1, p.rounded() == p, p < 1_000_000 else { return nil }
        return Int(p)
    }

    /// Resolved likert config — prefer the canonical `likert_config`, fall back to `scale_config`.
    public var resolvedLikertConfig: LikertConfig? { likert_config ?? scale_config }

    /// Convenience init for creating interpolated copies
    public init(
        id: String?, type: String?, text: String?, required: Bool?,
        show_if: ShowIfCondition?, nps_config: NPSConfig?, csat_config: CSATConfig?,
        rating_config: RatingConfig?, options: [SurveyQuestionOption]?,
        emoji_config: EmojiConfig?, free_text_config: FreeTextConfig?, image_url: String?,
        likert_config: LikertConfig? = nil,
        subtitle: String? = nil,
        display_style: String? = nil,
        page: Double? = nil,
        max_selections: Double? = nil,
        selection_caption: String? = nil,
        icon: IconReference? = nil,
        image_position: String? = nil,
        image_style: String? = nil
    ) {
        self.id = id; self.type = type; self.text = text; self.required = required
        self.subtitle = subtitle
        self._page = LenientScalar(wrappedValue: page)
        self.show_if = show_if; self.nps_config = nps_config; self.csat_config = csat_config
        self.rating_config = rating_config; self._options = options
        // the display style rides on the copy: this init used to drop the whole choice_config.
        self.choice_config = (display_style != nil || max_selections != nil || selection_caption != nil)
            ? ChoiceConfig(options: nil, display_style: display_style, max_selections: max_selections, selection_caption: selection_caption)
            : nil
        self._icon = LenientScalar(wrappedValue: icon)
        self.emoji_config = emoji_config; self.free_text_config = free_text_config
        self.image_url = image_url
        self._image_position = LenientScalar(wrappedValue: image_position)
        self._image_style = LenientScalar(wrappedValue: image_style)
        /*
         The interpolated copy carries the RESOLVED config, so a question authored under the legacy
         `scale_config` keeps its anchor labels through interpolation. Setting the alias to nil here
         would silently drop them.
        */
        self.likert_config = likert_config; self.scale_config = nil
    }

    enum CodingKeys: String, CodingKey {
        case id, type, text, subtitle, required, show_if, page
        case nps_config, csat_config, rating_config, choice_config
        case _options = "options"
        case emoji_config, free_text_config, image_url, icon, image_position, image_style
        case likert_config, scale_config
    }
}

/// How a survey question's image above the question is drawn: `avatar` (trimmed, any case) is a 40pt circle at the
/// leading edge (a person or a brand initial); anything else draws the banner image. Shared fixture
/// `dto_parsing/survey_question_image_style` (Android `SurveyQuestionImageStyle`, console `survey-question-layout.ts`).
public enum SurveyQuestionImageStyle: String {
    case banner, avatar
    public static func resolve(_ raw: String?) -> SurveyQuestionImageStyle {
        raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "avatar" ? .avatar : .banner
    }
    /// The avatar's side, in points.
    public static let avatarSize: CGFloat = 40
}

/// Where a survey question's image is drawn: `trailing` (trimmed, any case) puts it beside the question title as a
/// small rounded thumbnail; anything else, absent included, draws it above the question. Shared fixture
/// `dto_parsing/survey_question_image_position` (Android `SurveyQuestionImagePosition`, console `survey-question-layout.ts`).
public enum SurveyQuestionImagePosition: String {
    case top, trailing
    public static func resolve(_ raw: String?) -> SurveyQuestionImagePosition {
        raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "trailing" ? .trailing : .top
    }
    /// The thumbnail's side, in points.
    public static let thumbnailSize: CGFloat = 56
}

/// Where a question that FITS sits in the room above the navigation: at the TOP when a header bar or the progress
/// bar is drawn (the quiz pattern: the question starts under the bar), else vertically CENTRED. A question taller
/// than the room scrolls either way. Shared fixture `dto_parsing/survey_question_alignment` (Android
/// `SurveyQuestionAlignment`, console `survey-question-layout.ts`).
public enum SurveyQuestionAlignment: String {
    case top, center
    public static func resolve(headerTitle: String?, showProgress: Bool?) -> SurveyQuestionAlignment {
        let header = !(headerTitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return header || (showProgress ?? false) ? .top : .center
    }
}

/// a multi_choice selection limit: a whole number of at least 1, else no limit. Shared fixture
/// `dto_parsing/survey_content_items` (Android `SurveySelectionLimit`, console `survey-content-items.ts`).
public enum SurveySelectionLimit {
    public static func resolve(_ raw: Double?) -> Int? {
        guard let v = raw, v.isFinite, v >= 1, v.rounded() == v, v < 1_000 else { return nil }
        return Int(v)
    }

    /// The selection after a tap on `id`: a selected option is removed; an unselected one is added unless the limit
    /// is reached (the tap is ignored).
    public static func toggle(_ current: [String], _ id: String, limit: Int?) -> [String] {
        if let i = current.firstIndex(of: id) { var c = current; c.remove(at: i); return c }
        if let limit, current.count >= limit { return current }
        return current + [id]
    }
}

public struct ShowIfCondition: Codable {
    public let question_id: String?
    public let answer_in: [AnyCodable]?
}

public struct NPSConfig: Codable {
    public let low_label: String?
    public let high_label: String?
}

/// Likert scale bounds and anchor labels. Mirrors Android `LikertConfig`.
public struct LikertConfig: Codable {
    public let min: Int?
    public let max: Int?
    public let low_label: String?
    public let high_label: String?

    public init(min: Int?, max: Int?, low_label: String?, high_label: String?) {
        self.min = min; self.max = max; self.low_label = low_label; self.high_label = high_label
    }

    /// Defaults match Android: 1...5 when the config says nothing.
    public var resolvedMin: Int { min ?? 1 }
    public var resolvedMax: Int { max ?? 5 }
}

public struct CSATConfig: Codable {
    private let max_rating: Int?  // Legacy SDK field
    public let scale: Int?        // Firestore sends "scale" (3, 5, or 7)
    public let labels: [String]?
    public let style: String?

    /// Resolved max — prefer scale (Firestore), fall back to max_rating (legacy)
    public var resolvedMax: Int { scale ?? max_rating ?? 5 }
}

public struct RatingConfig: Codable {
    private let max_rating: Int?  // Legacy SDK field
    public let max: Int?          // Firestore sends "max"
    public let icon: String?      // "star", "heart", "thumb"
    public let style: String?

    /// Resolved max — prefer max (Firestore), fall back to max_rating (legacy)
    public var resolvedMax: Int { max ?? max_rating ?? 5 }
    /// Resolved icon — prefer icon (Firestore), fall back to style (legacy)
    public var resolvedIcon: String { icon ?? style ?? "star" }
}

public struct SurveyQuestionOption: Codable {
    public let id: String?
    private let _text: String?   // Legacy "text"
    public let label: String?    // Firestore sends "label"
    /*
     * 🔴 `IconReference`, NOT `String` — and that was a dropped option, not a missing icon.
     *
     * `IconRefSchema` accepts a bare string OR `{ library, name, color, size }`, and every other
     * surface in this SDK decodes it through `IconReference`'s dual-shape decoder. This one field
     * was declared `String?`, so the object form threw — and because `ChoiceConfig.options` is
     * `@LenientArray` ("one malformed option costs that option") the respondent silently
     * saw ONE FEWER CHOICE. A bare string still decodes exactly as before, and `IconView` renders
     * all four libraries instead of printing the raw name as text.
     */
    public let icon: IconReference?
    /// A shorthand for `icon` with the `emoji` library. Read nowhere before this: the console
    /// accepted it, iOS decoded it, and `interpolatedQuestion` then dropped it on the floor.
    public let emoji: String?

    /// Display text — prefer label (Firestore), fall back to text (legacy)
    public var text: String? { label ?? _text }

    /// The icon to draw, whichever field the author used.
    public var resolvedIcon: IconReference? {
        icon ?? emoji.map { IconReference(library: "emoji", name: $0) }
    }

    /// Convenience init for creating interpolated copies
    public init(id: String?, text: String?, icon: IconReference?, emoji: String? = nil) {
        self.id = id; self._text = text; self.label = nil; self.icon = icon; self.emoji = emoji
    }

    enum CodingKeys: String, CodingKey {
        case id, label, icon, emoji
        case _text = "text"
    }
}

public struct EmojiConfig: Codable {
    public let emojis: [String]? // default: ["😡","😕","😐","😊","😍"]
    /// Captions under the first and the last face ("Poorly" … "Great"). Unset: no caption row.
    public let low_label: String?
    public let high_label: String?

    public init(emojis: [String]? = nil, low_label: String? = nil, high_label: String? = nil) {
        self.emojis = emojis; self.low_label = low_label; self.high_label = high_label
    }

    /// The caption drawn under the first face: trimmed, and nil when blank (no caption row).
    var resolvedLowLabel: String? { Self.caption(low_label) }
    /// The caption drawn under the last face: trimmed, and nil when blank.
    var resolvedHighLabel: String? { Self.caption(high_label) }
    private static func caption(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
}

public struct FreeTextConfig: Codable {
    public let placeholder: String?
    public let max_length: Int? // default 500
}

/// Survey trigger rules.
public struct SurveyTriggerRules: Codable {
    public let event: String?
    public let conditions: [TriggerCondition]?
    public let love_score_range: ScoreRange?
    public let frequency: MessageFrequency? // reuse from in-app messaging
    public let max_displays: Int?
    public let delay_seconds: Int?
    public let min_sessions: Int?
}

public struct ScoreRange: Codable {
    public let min: Int?
    public let max: Int?
}

/// Survey appearance settings.
public struct SurveyAppearance: Codable {
    public let presentation: String? // "bottom_sheet", "modal", "fullscreen"
    /// Supports both legacy flat SurveyTheme AND `{ light, dark }`
    /// via ThemeSet's back-compat decoder. Callers resolve via
    /// `theme?.resolved(for: colorScheme)` at render time.
    public let theme: ThemeSet<SurveyTheme>?
    public let dismiss_allowed: Bool?
    public let show_progress: Bool?
    // Style engine integration
    public let question_text_style: TextStyleConfig?
    public let option_style: ElementStyleConfig?
    public let corner_radius: Int?
    /// an optional header bar above the question: this title (centred), Back on the left once past the first
    /// screen, and ✕ on the right when dismissal is allowed. Blank or absent: no header (the survey as before).
    public var header_title: String? = nil
    /// whether the header draws Back (default true). Ignored without a header.
    public var header_back: Bool? = nil

    /// The header title to draw, or nil (no header bar).
    public var headerTitle: String? {
        guard let t = header_title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        presentation = container.lenient(String.self, .presentation) ?? "modal"
        theme = try container.decodeIfPresent(ThemeSet<SurveyTheme>.self, forKey: .theme)
        dismiss_allowed = container.lenient(Bool.self, .dismiss_allowed) ?? true
        show_progress = container.lenient(Bool.self, .show_progress) ?? false
        question_text_style = try container.decodeIfPresent(TextStyleConfig.self, forKey: .question_text_style)
        option_style = try container.decodeIfPresent(ElementStyleConfig.self, forKey: .option_style)
        corner_radius = container.lenient(Int.self, .corner_radius)
        header_title = container.lenient(String.self, .header_title)
        header_back = container.lenient(Bool.self, .header_back)
    }
}

public struct SurveyTheme: Codable, SparseMergeable {
    public let background_color: String?
    public let text_color: String?
    public let accent_color: String?
    public let button_color: String?
    public let button_text_color: String?
    public let font_family: String?
    // Rich media in surveys
    public let intro_lottie_url: String?
    public let thankyou_lottie_url: String?
    public let thankyou_particle_effect: ParticleEffect?
    public let blur_backdrop: BlurConfig?
    public let haptic: HapticConfig?
    // Configurable thank-you text for interpolation
    public let thank_you_text: String?
    // Gradients + typography (previously authored by console but
    // silently ignored by the SDK). Now decoded + merged so the
    // dark variant can override any of them.
    public let gradient: GradientConfig?
    public let button_gradient: GradientConfig?
    public let text_align: String?          // "left" | "center" | "right"
    public let question_font_size: Double?
    /// the question subtitle's size (default 15) and colour (default the derived INK-2).
    public let subtitle_font_size: Double?
    public let subtitle_color: String?
    public let font_weight: String?         // "normal" | "medium" | "semibold" | "bold"
    // chrome overrides. Unset, each derives from background / text / accent
    // (`SurfaceChrome.resolve`).
    public let option_stroke_color: String?
    public let option_stroke_width: Double?
    public let option_selected_color: String?
    public let progress_track_color: String?
    public let progress_fill_color: String?
    /// "none" (default) | "label" | "dot". Read through `requiredMarker`.
    public let required_marker: String?
    public let cta_height: Double?
    /// the free-text field's look (the design system's input tokens). Unset, each derives as before
    /// (`SurfaceChrome.resolve`'s input tokens); the dark half merges over light like every other key.
    public let input_background_color: String?
    public let input_border_color: String?
    public let input_border_width: Double?
    public let input_focus_color: String?
    public let input_text_color: String?
    public let input_placeholder_color: String?
    public let input_corner_radius: Double?
    /// the question titles' line breaks: `balance` wraps them balanced (`TextWrap`); unset is the greedy wrap.
    public let text_wrap: String?

    /// The question subtitle's point size: the authored size clamped to 10...24, else 15.
    public var resolvedSubtitleFontSize: Double {
        guard let v = subtitle_font_size, v.isFinite else { return 15 }
        return Swift.min(24, Swift.max(10, v))
    }

    /// The required-question marker; an unknown value is `none`. Never red.
    var requiredMarker: SurveyRequiredMarker { SurveyRequiredMarker(raw: required_marker) }

    public init(
        background_color: String? = nil,
        text_color: String? = nil,
        accent_color: String? = nil,
        button_color: String? = nil,
        button_text_color: String? = nil,
        font_family: String? = nil,
        intro_lottie_url: String? = nil,
        thankyou_lottie_url: String? = nil,
        thankyou_particle_effect: ParticleEffect? = nil,
        blur_backdrop: BlurConfig? = nil,
        haptic: HapticConfig? = nil,
        thank_you_text: String? = nil,
        gradient: GradientConfig? = nil,
        button_gradient: GradientConfig? = nil,
        text_align: String? = nil,
        question_font_size: Double? = nil,
        font_weight: String? = nil,
        option_stroke_color: String? = nil,
        option_stroke_width: Double? = nil,
        option_selected_color: String? = nil,
        progress_track_color: String? = nil,
        progress_fill_color: String? = nil,
        required_marker: String? = nil,
        cta_height: Double? = nil,
        subtitle_font_size: Double? = nil,
        subtitle_color: String? = nil,
        input_background_color: String? = nil,
        input_border_color: String? = nil,
        input_border_width: Double? = nil,
        input_focus_color: String? = nil,
        input_text_color: String? = nil,
        input_placeholder_color: String? = nil,
        input_corner_radius: Double? = nil,
        text_wrap: String? = nil
    ) {
        self.background_color = background_color
        self.text_color = text_color
        self.accent_color = accent_color
        self.button_color = button_color
        self.button_text_color = button_text_color
        self.font_family = font_family
        self.intro_lottie_url = intro_lottie_url
        self.thankyou_lottie_url = thankyou_lottie_url
        self.thankyou_particle_effect = thankyou_particle_effect
        self.blur_backdrop = blur_backdrop
        self.haptic = haptic
        self.thank_you_text = thank_you_text
        self.gradient = gradient
        self.button_gradient = button_gradient
        self.text_align = text_align
        self.question_font_size = question_font_size
        self.font_weight = font_weight
        self.option_stroke_color = option_stroke_color
        self.option_stroke_width = option_stroke_width
        self.option_selected_color = option_selected_color
        self.progress_track_color = progress_track_color
        self.progress_fill_color = progress_fill_color
        self.required_marker = required_marker
        self.cta_height = cta_height
        self.subtitle_font_size = subtitle_font_size
        self.subtitle_color = subtitle_color
        self.input_background_color = input_background_color
        self.input_border_color = input_border_color
        self.input_border_width = input_border_width
        self.input_focus_color = input_focus_color
        self.input_text_color = input_text_color
        self.input_placeholder_color = input_placeholder_color
        self.input_corner_radius = input_corner_radius
        self.text_wrap = text_wrap
    }

    /// Sparse-merge self (overrides) onto baseline. Any field
    /// set on self wins; otherwise fall back to the baseline value.
    public func merged(onto baseline: SurveyTheme) -> SurveyTheme {
        SurveyTheme(
            background_color: background_color ?? baseline.background_color,
            text_color: text_color ?? baseline.text_color,
            accent_color: accent_color ?? baseline.accent_color,
            button_color: button_color ?? baseline.button_color,
            button_text_color: button_text_color ?? baseline.button_text_color,
            font_family: font_family ?? baseline.font_family,
            intro_lottie_url: intro_lottie_url ?? baseline.intro_lottie_url,
            thankyou_lottie_url: thankyou_lottie_url ?? baseline.thankyou_lottie_url,
            thankyou_particle_effect: thankyou_particle_effect ?? baseline.thankyou_particle_effect,
            blur_backdrop: blur_backdrop ?? baseline.blur_backdrop,
            haptic: haptic ?? baseline.haptic,
            thank_you_text: thank_you_text ?? baseline.thank_you_text,
            gradient: gradient ?? baseline.gradient,
            button_gradient: button_gradient ?? baseline.button_gradient,
            text_align: text_align ?? baseline.text_align,
            question_font_size: question_font_size ?? baseline.question_font_size,
            font_weight: font_weight ?? baseline.font_weight,
            option_stroke_color: option_stroke_color ?? baseline.option_stroke_color,
            option_stroke_width: option_stroke_width ?? baseline.option_stroke_width,
            option_selected_color: option_selected_color ?? baseline.option_selected_color,
            progress_track_color: progress_track_color ?? baseline.progress_track_color,
            progress_fill_color: progress_fill_color ?? baseline.progress_fill_color,
            required_marker: required_marker ?? baseline.required_marker,
            cta_height: cta_height ?? baseline.cta_height,
            subtitle_font_size: subtitle_font_size ?? baseline.subtitle_font_size,
            subtitle_color: subtitle_color ?? baseline.subtitle_color,
            input_background_color: input_background_color ?? baseline.input_background_color,
            input_border_color: input_border_color ?? baseline.input_border_color,
            input_border_width: input_border_width ?? baseline.input_border_width,
            input_focus_color: input_focus_color ?? baseline.input_focus_color,
            input_text_color: input_text_color ?? baseline.input_text_color,
            input_placeholder_color: input_placeholder_color ?? baseline.input_placeholder_color,
            input_corner_radius: input_corner_radius ?? baseline.input_corner_radius,
            text_wrap: text_wrap ?? baseline.text_wrap
        )
    }
}

/// How a required question is marked. The CTA stays disabled until it is answered
/// whichever is chosen, so `none` loses no information.
enum SurveyRequiredMarker: Equatable {
    case none, label, dot
    init(raw: String?) {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "label": self = .label
        case "dot": self = .dot
        default: self = .none
        }
    }
}

/// Follow-up actions based on survey sentiment.
public struct SurveyFollowUpActions: Codable {
    public let on_positive: FollowUpAction?
    public let on_negative: FollowUpAction?
    public let on_neutral: FollowUpAction?
}

public struct FollowUpAction: Codable {
    public let action: String? // "prompt_review", "show_feedback_form", "dismiss"
    public let message: String?
}

/// A single survey answer.
public struct SurveyAnswer {
    public let question_id: String
    public let answer: Any

    var asDictionary: [String: Any] {
        return ["question_id": question_id, "answer": answer]
    }
}

/// Survey completion result.
public enum SurveyResult {
    case completed(answers: [SurveyAnswer])
    case dismissed(answeredCount: Int)
}

/// Sentiment determination.
public enum SurveySentiment {
    case positive
    case negative
    case neutral

    /// The `sentiment` property value on every `survey_followup_*` event. Android sends
    /// `sentiment.name.lowercase()` (`feedback/SurveyManager.kt:314`) — same three strings.
    public var analyticsName: String {
        switch self {
        case .positive: return "positive"
        case .negative: return "negative"
        case .neutral: return "neutral"
        }
    }
}
