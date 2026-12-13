import Foundation
import SwiftUI

// MARK: - Firestore schema types for in-app messages

/// Root config from Firestore `/config/messages`.
struct MessageRoot: Codable {
    let version: Int?
    let messages: [String: MessageConfig]?
}

/// A single in-app message definition.
public struct MessageConfig: Codable {
    public let name: String?
    public let message_type: MessageType?
    public let content: MessageContent?
    public let trigger_rules: TriggerRules?
    public let priority: Int?
    public let start_date: String?
    public let end_date: String?
    /// The served message's version counter. Stamped on its events as `content_version`.
    public var version: Int? = nil
    /// The item whose content this message is serving while Serve instead has swapped it. Absent otherwise.
    public var served_from: ServedFrom? = nil
    /// Who may see this message: `{priority, match_mode, conditions}` or a bare rule list, evaluated against the
    /// user's traits and the stored install attribution (`attribution.<field>`, `attribution.param.<key>`). Nil: everyone.
    public var audience_rules: AnyCodable? = nil
    /// Who may see this message by segment: shown only to people in at least one of `segments` (empty: everyone) and
    /// in none of `exclude_segments`. Membership is resolved by AppDNA for the current user; until it is known, a
    /// message with segments is not shown. Nil: no segment targeting.
    public var audience: SegmentAudience? = nil
}

public enum MessageType: String, Codable {
    case banner
    case modal
    case fullscreen
    case tooltip
    case unknown

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = MessageType(rawValue: rawValue) ?? .unknown
    }
}

/// Message display content.
public struct MessageContent: Codable {
    /// A modal message drawn as a centred card (the default) or a bottom sheet, with its backdrop.
    public let presentation: SurfacePresentationConfig?
    /// Content blocks (the onboarding block system) drawn under the title / body of a modal or fullscreen message:
    /// feature rows with icons, badges, images, side-by-side buttons, a legal line. One bad block costs that block.
    @LenientArray public var content_blocks: [ContentBlock]?
    /// The same blocks as a dark device draws them (`MessageDarkBlocks.prepare`, added at decode); nil without blocks.
    @LenientArray public var content_blocks_dark: [ContentBlock]?
    public let title: String?
    public let body: String?
    public let image_url: String?
    public let cta_text: String?
    public let cta_action: CTAAction?
    public let dismiss_text: String?
    public let background_color: String?
    public let banner_position: BannerPosition?
    public let auto_dismiss_seconds: Int?
    // Styling fields
    public let text_color: String?
    public let button_color: String?
    public let button_text_color: String?
    public let button_corner_radius: Int?
    public let corner_radius: Int?
    public let secondary_cta_text: String?
    // Typography — previously accepted by the console + Zod but
    // silently dropped by iOS. Now decoded so font choices authored in the
    // editor actually render on device.
    public let font_family: String?
    public let title_font_size: Double?
    public let body_font_size: Double?
    // Rich media fields
    public let lottie_url: String?
    public let rive_url: String?
    public let rive_state_machine: String?
    public let video_url: String?
    public let video_thumbnail_url: String?
    public let cta_icon: IconReference?
    public let secondary_cta_icon: IconReference?
    public let haptic: HapticConfig?
    public let particle_effect: ParticleEffect?
    public let blur_backdrop: BlurConfig?
    // the console's "Allow Dismiss" switch and "Dismiss Delay (seconds)". Absent → dismissable
    // at once, which is what every message did before these were read. `@LenientScalar`: a value of the
    // wrong type is ignored (as Android's `as? Boolean` / `as? Number` ignore it) instead of failing the
    // whole message decode. Read through `MessageDismissPolicy`, never directly.
    @LenientScalar public var dismiss_allowed: Bool?
    @LenientScalar public var dismiss_delay: Double?
    // The primary CTA height (clamped 44…72, default 52 — `SurfaceChrome.resolve`)
    // and the ✕ look: "disc" (default) or "plain". Lenient: a wrong type is ignored, never a dropped message.
    @LenientScalar public var cta_height: Double?
    @LenientScalar public var close_button_style: String?
    /// Which top corner the close control sits in: `leading` (top left), else trailing (top right).
    @LenientScalar public var close_button_position: String?
    /// #2704 — the title's line breaks: `balance` wraps it balanced (`TextWrap`); unset is the greedy wrap.
    @LenientScalar public var text_wrap: String?
    // Dark-mode overrides (sparse). When rendering in dark
    // appearance any field set here wins over the matching light field
    // above; unset fields fall back to the light value. Callers should
    // invoke `content.resolved(for: colorScheme)` at render time.
    public let dark: MessageContentDark?

    public init(
        title: String? = nil, body: String? = nil, image_url: String? = nil,
        cta_text: String? = nil, cta_action: CTAAction? = nil, dismiss_text: String? = nil,
        background_color: String? = nil, banner_position: BannerPosition? = nil,
        auto_dismiss_seconds: Int? = nil,
        text_color: String? = nil, button_color: String? = nil, button_text_color: String? = nil,
        button_corner_radius: Int? = nil, corner_radius: Int? = nil, secondary_cta_text: String? = nil,
        font_family: String? = nil, title_font_size: Double? = nil, body_font_size: Double? = nil,
        lottie_url: String? = nil, rive_url: String? = nil, rive_state_machine: String? = nil,
        video_url: String? = nil, video_thumbnail_url: String? = nil,
        cta_icon: IconReference? = nil, secondary_cta_icon: IconReference? = nil,
        haptic: HapticConfig? = nil, particle_effect: ParticleEffect? = nil,
        blur_backdrop: BlurConfig? = nil,
        dismiss_allowed: Bool? = nil, dismiss_delay: Double? = nil,
        dark: MessageContentDark? = nil,
        cta_height: Double? = nil, close_button_style: String? = nil, close_button_position: String? = nil,
        presentation: SurfacePresentationConfig? = nil,
        content_blocks: [ContentBlock]? = nil,
        content_blocks_dark: [ContentBlock]? = nil,
        text_wrap: String? = nil
    ) {
        self.presentation = presentation
        self.content_blocks = content_blocks
        self.content_blocks_dark = content_blocks_dark
        self.title = title; self.body = body; self.image_url = image_url
        self.cta_text = cta_text; self.cta_action = cta_action; self.dismiss_text = dismiss_text
        self.background_color = background_color; self.banner_position = banner_position
        self.auto_dismiss_seconds = auto_dismiss_seconds
        self.text_color = text_color; self.button_color = button_color; self.button_text_color = button_text_color
        self.button_corner_radius = button_corner_radius; self.corner_radius = corner_radius
        self.secondary_cta_text = secondary_cta_text
        self.font_family = font_family; self.title_font_size = title_font_size; self.body_font_size = body_font_size
        self.lottie_url = lottie_url; self.rive_url = rive_url; self.rive_state_machine = rive_state_machine
        self.video_url = video_url; self.video_thumbnail_url = video_thumbnail_url
        self.cta_icon = cta_icon; self.secondary_cta_icon = secondary_cta_icon
        self.haptic = haptic; self.particle_effect = particle_effect; self.blur_backdrop = blur_backdrop
        self.dismiss_allowed = dismiss_allowed; self.dismiss_delay = dismiss_delay
        self.dark = dark
        self.cta_height = cta_height; self.close_button_style = close_button_style
        self._close_button_position = LenientScalar(wrappedValue: close_button_position)
        self._text_wrap = LenientScalar(wrappedValue: text_wrap)
    }
}

/// Dark-mode overrides for MessageContent. Every field is
/// optional and sparse — only specify the fields that differ from the
/// light (default) values on the parent MessageContent.
public struct MessageContentDark: Codable {
    // Colors
    public let background_color: String?
    public let text_color: String?
    public let button_color: String?
    public let button_text_color: String?
    // Corner radii
    public let button_corner_radius: Int?
    public let corner_radius: Int?
    // Themed assets
    public let image_url: String?
    public let lottie_url: String?
    public let rive_url: String?
    public let video_url: String?
    public let video_thumbnail_url: String?
    public let cta_icon: IconReference?
    public let secondary_cta_icon: IconReference?
    // Rich effects
    public let particle_effect: ParticleEffect?
    public let blur_backdrop: BlurConfig?
}

extension MessageContentDark {
    /// No dark values: every field falls back to light, and the four colours to the dark default.
    init() {
        self.init(background_color: nil, text_color: nil, button_color: nil, button_text_color: nil,
                  button_corner_radius: nil, corner_radius: nil, image_url: nil, lottie_url: nil, rive_url: nil,
                  video_url: nil, video_thumbnail_url: nil, cta_icon: nil, secondary_cta_icon: nil,
                  particle_effect: nil, blur_backdrop: nil)
    }
}

extension MessageContent {
    /// `plain` drops the close disc; anything else (absent, unknown) draws it.
    /// `text_wrap: "balance"`: the title wraps balanced.
    var balancedTitle: Bool { TextWrap.isBalanced(text_wrap) }

    var closeButtonIsPlain: Bool {
        close_button_style?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "plain"
    }

    /// The close control's corner: top left for `leading`, else top right (absent, unknown). Fixture
    /// `dto_parsing/message_close_button_position`.
    var closeButtonAlignment: Alignment {
        close_button_position?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "leading" ? .topLeading : .topTrailing
    }

    /// The chrome tokens for this (already dark-resolved) content.
    var chrome: SurfaceChromeTokens {
        SurfaceChrome.resolve(background: background_color ?? "#FFFFFF",
                              text: text_color ?? SurfaceChrome.fallbackText,
                              accent: button_color ?? SurfaceChrome.fallbackAccent,
                              ctaHeight: cta_height)
    }

    /// The CTA corner radius: `button_corner_radius`, else 14.
    var ctaCornerRadius: CGFloat { CGFloat(button_corner_radius ?? Int(RenderDefaults.surfaceCtaRadius)) }

    /// Resolve a SwiftUI Font for the message title. Prefers the
    /// authored font_family + title_font_size; falls back to the supplied
    /// default when the content leaves typography unset. The `defaultWeight`
    /// lets each renderer keep its visual hierarchy (title bolder than body).
    public func titleFont(default defaultFont: Font, defaultSize: CGFloat) -> Font {
        if font_family == nil && title_font_size == nil { return defaultFont }
        return FontResolver.font(family: font_family, size: title_font_size ?? Double(defaultSize), weight: 700)
    }

    /// Resolve a SwiftUI Font for the message body. Same fallback
    /// semantics as `titleFont`.
    public func bodyFont(default defaultFont: Font, defaultSize: CGFloat) -> Font {
        if font_family == nil && body_font_size == nil { return defaultFont }
        return FontResolver.font(family: font_family, size: body_font_size ?? Double(defaultSize), weight: 400)
    }

    /// Render-time resolver. In dark mode, any field set on
    /// `dark` overrides the matching field above; everything else falls
    /// back to the light (default) value. In light mode or when no
    /// `dark` overrides exist, returns `self` unchanged.
    public func resolved(for scheme: ColorScheme) -> MessageContent {
        guard scheme == .dark else { return self }
        let d = dark ?? MessageContentDark()
        // The four colours: the message's own dark value, else the dark default (`MessageDarkDefault`).
        let colours = MessageDarkDefault.resolve(
            light: .init(background: background_color, text: text_color, button: button_color, buttonText: button_text_color),
            dark: .init(background: d.background_color, text: d.text_color, button: d.button_color, buttonText: d.button_text_color)
        )
        return MessageContent(
            title: title,
            body: body,
            image_url: d.image_url ?? image_url,
            cta_text: cta_text,
            cta_action: cta_action,
            dismiss_text: dismiss_text,
            background_color: colours.background,
            banner_position: banner_position,
            auto_dismiss_seconds: auto_dismiss_seconds,
            text_color: colours.text,
            button_color: colours.button,
            button_text_color: colours.buttonText,
            button_corner_radius: d.button_corner_radius ?? button_corner_radius,
            corner_radius: d.corner_radius ?? corner_radius,
            secondary_cta_text: secondary_cta_text,
            // Typography stays light-only by design — messages don't vary
            // fonts or sizes between modes. Pass through unchanged.
            font_family: font_family,
            title_font_size: title_font_size,
            body_font_size: body_font_size,
            lottie_url: d.lottie_url ?? lottie_url,
            rive_url: d.rive_url ?? rive_url,
            rive_state_machine: rive_state_machine,
            video_url: d.video_url ?? video_url,
            video_thumbnail_url: d.video_thumbnail_url ?? video_thumbnail_url,
            cta_icon: d.cta_icon ?? cta_icon,
            secondary_cta_icon: d.secondary_cta_icon ?? secondary_cta_icon,
            haptic: haptic,
            particle_effect: d.particle_effect ?? particle_effect,
            blur_backdrop: d.blur_backdrop ?? blur_backdrop,
            // Behaviour, not appearance: the same in both modes.
            dismiss_allowed: dismiss_allowed,
            dismiss_delay: dismiss_delay,
            dark: nil,
            cta_height: cta_height,
            close_button_style: close_button_style,
            close_button_position: close_button_position,
            presentation: presentation,
            content_blocks: content_blocks_dark ?? content_blocks,
            text_wrap: text_wrap
        )
    }
}

/// WHEN the user may dismiss an in-app message: the close control (the ✕ and `dismiss_text`),
/// a tap on the backdrop, and every system dismissal gesture.
///
/// - `dismiss_allowed == false` → never. The message leaves only through an authored button (the CTA
///   or the secondary CTA), or its `auto_dismiss_seconds` timer — what the console preview shows,
///   where the ✕ is hidden and both CTAs stay. A message with NEITHER button stays dismissable: the
///   switch cannot make a message the user has no way out of.
/// - `dismiss_delay = N` → only once N seconds have passed since the message appeared; the ✕ is not
///   drawn before then.
/// - absent / wrong type → dismissable at once (the behaviour before these fields were read).
///
/// ONE rule for all four message types, read by every view. Android's `MessageDismissPolicy` is the
/// same rule; `packages/sdk-shared-fixtures/dto_parsing/message_dismiss_policy.fixture.json` pins both.
public struct MessageDismissPolicy: Equatable {
    public let allowed: Bool
    /// Seconds after appearing before the user may dismiss. Never negative.
    public let delaySeconds: Double

    public init(content: MessageContent?) {
        // Never a trap: a message with no button at all (no CTA, no secondary CTA) stays dismissable
        // whatever the switch says — otherwise a fullscreen message would hold the app until it is killed.
        func present(_ s: String?) -> Bool { !(s?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
        let hasAuthoredExit = present(content?.cta_text) || present(content?.secondary_cta_text)
        allowed = (content?.dismiss_allowed ?? true) || !hasAuthoredExit
        let d = content?.dismiss_delay ?? 0
        delaySeconds = d.isFinite ? max(0, d) : 0
    }

    /// May the user dismiss the message `elapsed` seconds after it appeared?
    public func userMayDismiss(afterSeconds elapsed: Double) -> Bool {
        allowed && elapsed >= delaySeconds
    }

    /// The state a view starts in: dismissable as it appears.
    public var dismissableAtOpen: Bool { userMayDismiss(afterSeconds: 0) }

    /// Seconds until the close control appears, or nil when it never will (or is already there).
    public var unlockAfterSeconds: Double? {
        guard allowed, delaySeconds > 0 else { return nil }
        return delaySeconds
    }
}

/// A message CTA's action. The published shape is `{ "type": "deep_link" | "open_url" | "dismiss", "url": "…" }`.
/// Also read, for configs written before the server published that shape:
/// - `value` in place of `url` (`url` wins when both are set);
/// - type `url`, which is `open_url`;
/// - a bare string: a type, or a link to open as a deep link when it carries `://`.
/// Android's `MessageConfigParser.parseCTAAction` follows the same rule.
///
/// `{ "type": "share", "text": "…", "url": "…" }` opens the share sheet once the message has
/// dismissed: `text` is what is shared, `url` the optional link. Both blank → the tap only dismisses.
public struct CTAAction: Codable {
    public let type: CTAActionType?
    public let url: String?
    /// The text a `share` CTA shares. Nil for every other type.
    public let text: String?

    public enum CTAActionType: String, Codable {
        case dismiss
        case deep_link
        case open_url
        case share
        case unknown

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let rawValue = try container.decode(String.self)
            self = CTAActionType(parsing: rawValue)
        }

        init(parsing raw: String) {
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            self = s == "url" ? .open_url : (CTAActionType(rawValue: s) ?? .unknown)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case type, url, value, text
    }

    public init(type: CTAActionType?, url: String?, text: String? = nil) {
        self.type = type
        self.url = url
        self.text = text
    }

    public init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let raw = try? single.decode(String.self) {
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.contains("://") {
                self.init(type: .deep_link, url: s)
            } else {
                self.init(type: CTAActionType(parsing: s), url: nil)
            }
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = try? c.decodeIfPresent(CTAActionType.self, forKey: .type)
        func link(_ key: CodingKeys) -> String? {
            guard let v = try? c.decodeIfPresent(String.self, forKey: key) else { return nil }
            let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        let text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? nil
        self.init(type: type ?? nil, url: link(.url) ?? link(.value), text: text)
    }

    /// What a tap shares: a `share` CTA with text or a link, else nil (the tap only dismisses).
    var sharePayload: SharePayload? {
        guard type == .share else { return nil }
        return ShareAction.payload(text: text, url: url)
    }

    /// The link a tap opens: a `deep_link` / `open_url` with a link, else nil (the tap only dismisses).
    public var linkToOpen: String? {
        switch type {
        case .deep_link?, .open_url?: return url
        default: return nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(type, forKey: .type)
        try c.encodeIfPresent(url, forKey: .url)
        try c.encodeIfPresent(text, forKey: .text)
    }
}

public enum BannerPosition: String, Codable {
    case top
    case bottom

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = BannerPosition(rawValue: rawValue) ?? .bottom
    }
}

/// Rules that determine when a message triggers.
public struct TriggerRules: Codable {
    public let event: String?
    public let conditions: [TriggerCondition]?
    public let frequency: MessageFrequency?
    public let max_displays: Int?
    public let delay_seconds: Int?
}

public enum MessageFrequency: String, Codable {
    case once
    case once_per_session
    case every_time
    case max_times

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = MessageFrequency(rawValue: rawValue) ?? .once
    }
}

/// A condition that must be met for a message to trigger.
public struct TriggerCondition: Codable {
    public let field: String?
    public let `operator`: ConditionOperator?
    public let value: AnyCodable?

    public enum ConditionOperator: String, Codable {
        case eq
        case neq
        case gte
        case lte
        case gt
        case lt
        case contains
        case `in`
        case not_in

        /// An operator this build does not know. Evaluates FALSE — see `matches`.
        case unknown

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let rawValue = try container.decode(String.self)
            /*
             🔴 `.unknown`, NOT `.eq`. This used to be `?? .eq`, which did not merely lose the
             operator — it silently substituted a DIFFERENT one. A condition authored `neq`
             therefore selected precisely the audience the author had excluded, on iOS only;
             Android's `else -> false` never matched it. Measured when the console's
             survey schema allowed three operators no SDK implemented.
             *
             An unrecognised operator is a configuration error, and the safe reading of one is "this
             condition does not match" — a survey or message that never appears is noticed and
             diagnosed, while one shown to the wrong audience is silent.
             */
            self = ConditionOperator(rawValue: rawValue) ?? .unknown
        }

        /// Does `propValue` satisfy this operator against `condValue`?
        ///
        /// 🔴 ONE implementation, called by both `SurveyManager` and `MessageManager`. They each
        /// carried a private copy of this switch, identical by hand — the shape that let a shared
        /// rule diverge between Swift and Kotlin before. A new operator added here reaches both
        /// surfaces or neither.
        public func matches(_ propValue: Any, _ condValue: Any) -> Bool {
            func numbers() -> (Double, Double)? {
                guard let p = Self.toDouble(propValue), let c = Self.toDouble(condValue) else { return nil }
                return (p, c)
            }
            switch self {
            case .eq: return ConditionEvaluator.valuesEqual(propValue, condValue)
            case .neq: return !ConditionEvaluator.valuesEqual(propValue, condValue)
            case .gte: return numbers().map { $0 >= $1 } ?? false
            case .lte: return numbers().map { $0 <= $1 } ?? false
            case .gt: return numbers().map { $0 > $1 } ?? false
            case .lt: return numbers().map { $0 < $1 } ?? false
            case .contains: return "\(propValue)".contains("\(condValue)")
            /*
             `in` / `not_in` take a LIST. A non-list condition value is compared as a single
             member rather than refused, so `{ operator: "in", value: "pro" }` behaves as `eq` —
             a one-element list is what the author meant and the alternative is a condition that
             silently never matches.
             */
            case .in: return Self.members(condValue).contains { ConditionEvaluator.valuesEqual(propValue, $0) }
            case .not_in: return !Self.members(condValue).contains { ConditionEvaluator.valuesEqual(propValue, $0) }
            case .unknown: return false
            }
        }

        /// The condition value as a set of members, for `in` / `not_in`.
        private static func members(_ condValue: Any) -> [Any] {
            if let codables = condValue as? [AnyCodable] { return codables.map { $0.value } }
            if let array = condValue as? [Any] { return array }
            return [condValue]
        }

        private static func toDouble(_ value: Any) -> Double? {
            if let n = value as? Double { return n }
            if let n = value as? Int { return Double(n) }
            if let n = value as? Float { return Double(n) }
            if let s = value as? String { return Double(s) }
            return nil
        }
    }
}

/// The share a message CTA tap performs, shared by both message presenters
/// (`MessageManager` and `PendingMessageListener`) so they cannot drift.
enum MessageCTAShare {
    /// The payload to share once the message has dismissed, or nil: not a `share` CTA, or a `share`
    /// with nothing in it — which logs an authoring warning and is a plain dismiss.
    static func payload(_ action: CTAAction?) -> SharePayload? {
        guard let action, action.type == .share else { return nil }
        guard let payload = action.sharePayload else {
            Log.warning("A message CTA is a share with no text and no link; it only dismisses.")
            return nil
        }
        return payload
    }
}

/// The hero an in-app message draws, in the order every view ranks them: a Lottie, then a Rive, then a video,
/// then the image. A blank URL is no hero (a brief not yet filled), so the next one draws. One reading for ModalView,
/// FullscreenView and the shared fixture `message_hero_media`.
enum MessageHeroMedia: Equatable {
    case lottie(String)
    case rive(String)
    case video(String)
    case image(URL)

    static func of(_ content: MessageContent) -> MessageHeroMedia? {
        func set(_ v: String?) -> String? {
            guard let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
        if let u = set(content.lottie_url) { return .lottie(u) }
        if let u = set(content.rive_url) { return .rive(u) }
        if let u = set(content.video_url) { return .video(u) }
        if let s = set(content.image_url), let u = URL(string: s) { return .image(u) }
        return nil
    }

    var kind: String {
        switch self {
        case .lottie: return "lottie"
        case .rive: return "rive"
        case .video: return "video"
        case .image: return "image"
        }
    }

    var url: String {
        switch self {
        case .lottie(let u), .rive(let u), .video(let u): return u
        case .image(let u): return u.absoluteString
        }
    }
}
