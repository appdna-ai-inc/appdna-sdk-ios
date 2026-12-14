import Foundation

// MARK: - Firestore schema types for onboarding flows

/// Root onboarding config from Firestore `/config/onboarding`.
struct OnboardingFlowRoot: Codable {
    let flows: [String: OnboardingFlowConfig]?
    let active_flow_id: String?
}

/// A single onboarding flow definition.
public struct OnboardingFlowConfig: Codable {
    public let id: String
    public let name: String?
    public let version: Int?
    private let _steps: [OnboardingStep]?
    private let _settings: OnboardingSettings?
    public let status: String?
    public let graph_layout: AnyCodable?
    /// Lightweight extract of SDK-relevant graph nodes (paywall_trigger, login, end).
    /// Keyed by node ID for O(1) lookup. Preferred over graph_layout for SDK use.
    public let graph_nodes: AnyCodable?
    public let audience_rules: AnyCodable?
    /// A name an app can ask for this flow by, instead of its id. Several flows may share one.
    public let placement: String?
    /// The item whose content this flow is serving while Serve instead has swapped it.
    /// Absent otherwise. Read only to stamp events (`ContentStamp`).
    public let served_from: ServedFrom?
    /// this flow with every `dark` map merged in, decoded beside it; nil when it has none. Not a coding key: it
    /// is derived from the document, never stored in it. Drawn through `resolved(for:)` (`OnboardingDarkVariant.swift`).
    var darkVariant: OnboardingDarkVariantBox? = nil

    /// Non-optional steps for renderer compatibility
    public var steps: [OnboardingStep] { _steps ?? [] }
    /// Non-optional settings for renderer compatibility
    public var settings: OnboardingSettings { _settings ?? OnboardingSettings() }

    enum CodingKeys: String, CodingKey {
        case id, name, version, _steps = "steps", _settings = "settings"
        case status, graph_layout, graph_nodes, audience_rules, placement, served_from
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.lenient(String.self, .id) ?? UUID().uuidString
        self.name = c.lenient(String.self, .name)
        self.version = c.lenient(Int.self, .version)
        let settings = try c.decodeIfPresent(OnboardingSettings.self, forKey: ._settings)
        self._steps = try c.decodeIfPresent([OnboardingStep].self, forKey: ._steps)
            .map { Self.inheritingFlowBackground($0, settings?.background) }
        self._settings = settings
        self.status = c.lenient(String.self, .status)
        self.graph_layout = try c.decodeIfPresent(AnyCodable.self, forKey: .graph_layout)
        self.graph_nodes = try c.decodeIfPresent(AnyCodable.self, forKey: .graph_nodes)
        self.audience_rules = try c.decodeIfPresent(AnyCodable.self, forKey: .audience_rules)
        self.placement = c.lenient(String.self, .placement)
        self.served_from = c.lenient(ServedFrom.self, .served_from)
    }

    /**
     Every step that authors no background draws the flow's. The one place the rule lives on
     iOS (Android: `OnboardingConfigParser.parseFlowConfig`; the console preview applies the same rule).
     Shared fixture: `dto_parsing/flow_background_inheritance`.
     */
    static func inheritingFlowBackground(_ steps: [OnboardingStep], _ flowBackground: BackgroundStyleConfig?) -> [OnboardingStep] {
        guard let flowBackground else { return steps }
        return steps.map { step in
            guard step.config.background == nil else { return step }
            var inherited = step
            inherited.config.background = flowBackground
            return inherited
        }
    }

    /// Convenience memberwise init for tests and manual construction.
    public init(id: String = "", name: String? = nil, version: Int? = nil, steps: [OnboardingStep] = [], settings: OnboardingSettings = OnboardingSettings(), served_from: ServedFrom? = nil) {
        self.id = id
        self.name = name
        self.version = version
        self._steps = Self.inheritingFlowBackground(steps, settings.background)
        self._settings = settings
        self.status = nil
        self.graph_layout = nil
        self.graph_nodes = nil
        self.audience_rules = nil
        self.placement = nil
        self.served_from = served_from
    }
}

/// Flow-level settings.
public struct BackButtonStyle: Codable {
    public let icon_size: CGFloat?
    public let icon_color: String?
    public let position: String?  // "left" | "right"
    // Custom back glyph (any char, default SF chevron) + back-arrow⇄X switch
    // (close_on_first: show the dismiss "✕" in the leading slot on the first/no-history step).
    public let icon: String?
    public let close_on_first: Bool?
    /// flows10 — a text label beside the glyph ("Back"), its colour (default: the glyph's) and size (17).
    public var label: String? = nil
    public var label_color: String? = nil
    public var label_size: CGFloat? = nil
    /// flows10 — a filled disc behind the glyph, and its diameter (40). Unset draws none, as shipped.
    public var background_color: String? = nil
    public var background_size: CGFloat? = nil
    /// Draw the back control on a step with nothing to go back to (the flow's first); a tap there closes the flow,
    /// as leaving the onboarding back to the app. Unset: no back control there, as shipped.
    public var show_on_first: Bool? = nil
    /// The arrow's / chevron's line thickness in points (0.5-6). Nil or out of range draws it as before.
    public var icon_stroke_width: CGFloat? = nil
    /// The arrow's / chevron's width (8-40) in the measure of `icon_size`, which stays the height. Nil = square, as before.
    public var icon_width: CGFloat? = nil

    public init(icon_size: CGFloat? = nil, icon_color: String? = nil, position: String? = nil, icon: String? = nil,
                close_on_first: Bool? = nil, label: String? = nil, label_color: String? = nil, label_size: CGFloat? = nil,
                background_color: String? = nil, background_size: CGFloat? = nil, show_on_first: Bool? = nil,
                icon_stroke_width: CGFloat? = nil, icon_width: CGFloat? = nil) {
        self.icon_size = icon_size; self.icon_color = icon_color; self.position = position; self.icon = icon
        self.close_on_first = close_on_first; self.label = label; self.label_color = label_color
        self.label_size = label_size; self.background_color = background_color; self.background_size = background_size
        self.show_on_first = show_on_first; self.icon_stroke_width = icon_stroke_width; self.icon_width = icon_width
    }

    /// Lenient per field (Android's semantics): a wrong-typed value is nil, never a failed flow.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        icon_size = c.lenient(CGFloat.self, .icon_size)
        icon_color = c.lenient(String.self, .icon_color)
        position = c.lenient(String.self, .position)
        icon = c.lenient(String.self, .icon)
        close_on_first = c.lenient(Bool.self, .close_on_first)
        label = c.lenient(String.self, .label)
        label_color = c.lenient(String.self, .label_color)
        label_size = c.lenient(CGFloat.self, .label_size)
        background_color = c.lenient(String.self, .background_color)
        background_size = c.lenient(CGFloat.self, .background_size)
        show_on_first = c.lenient(Bool.self, .show_on_first)
        icon_stroke_width = c.lenient(CGFloat.self, .icon_stroke_width)
        icon_width = c.lenient(CGFloat.self, .icon_width)
    }

    enum CodingKeys: String, CodingKey {
        case icon_size, icon_color, position, icon, close_on_first, label, label_color, label_size, background_color, background_size, show_on_first, icon_stroke_width, icon_width
    }
}

/**
 flows10 — the trailing accessory in the onboarding nav row: a step counter, a text link with an emphasised run,
 a small pill, or Skip. Flow-wide in `settings.nav_accessory`; a step's own (root → layout → config) replaces it,
 and `type: "none"` hides it there. Resolved by `NavChrome`; shared fixture `dto_parsing/onboarding_nav_chrome`.
 */
public struct NavAccessory: Codable {
    public var type: String?
    public var text: String?
    public var emphasis_text: String?
    public var text_color: String?
    public var emphasis_color: String?
    public var font_size: CGFloat?
    public var background_color: String?
    /// an `icon` button's ring.
    public var border_color: String? = nil
    /// an `icon` button's circle diameter in pt (16–64; unset = 32).
    public var button_size: CGFloat? = nil
    /// an `icon` button's ring weight in pt (0.5–6; unset = 1.5).
    public var border_width: CGFloat? = nil
    public var action: String?
    public var action_value: String?

    public init(type: String? = nil, text: String? = nil, emphasis_text: String? = nil, text_color: String? = nil,
                emphasis_color: String? = nil, font_size: CGFloat? = nil, background_color: String? = nil,
                action: String? = nil, action_value: String? = nil) {
        self.type = type; self.text = text; self.emphasis_text = emphasis_text; self.text_color = text_color
        self.emphasis_color = emphasis_color; self.font_size = font_size; self.background_color = background_color
        self.action = action; self.action_value = action_value
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = c.lenient(String.self, .type)
        text = c.lenient(String.self, .text)
        emphasis_text = c.lenient(String.self, .emphasis_text)
        text_color = c.lenient(String.self, .text_color)
        emphasis_color = c.lenient(String.self, .emphasis_color)
        font_size = c.lenient(CGFloat.self, .font_size)
        background_color = c.lenient(String.self, .background_color)
        border_color = c.lenient(String.self, .border_color)
        button_size = c.lenient(CGFloat.self, .button_size)
        border_width = c.lenient(CGFloat.self, .border_width)
        action = c.lenient(String.self, .action)
        action_value = c.lenient(String.self, .action_value)
    }

    enum CodingKeys: String, CodingKey {
        case type, text, emphasis_text, text_color, emphasis_color, font_size, background_color, border_color, button_size,
             border_width, action, action_value
    }
}

/// a title centred in the nav row (flow-wide `settings.nav_title`, or a step's own; a blank text hides it).
public struct NavTitle: Codable, Equatable {
    public var text: String?
    public var color: String?
    public var font_size: CGFloat?
    public var font_weight: String?

    public init(text: String? = nil, color: String? = nil, font_size: CGFloat? = nil, font_weight: String? = nil) {
        self.text = text; self.color = color; self.font_size = font_size; self.font_weight = font_weight
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = c.lenient(String.self, .text)
        color = c.lenient(String.self, .color)
        font_size = c.lenient(CGFloat.self, .font_size)
        // A name, or a weight number read as its digits (`700` → "700"), as a form field's weight is read.
        font_weight = c.lenientSize(.font_weight)
    }

    enum CodingKeys: String, CodingKey { case text, color, font_size, font_weight }
}

/// the step drawn on a rounded sheet over a backdrop (`StepPresentation`).
public struct PageSheetStyle: Codable, Equatable {
    public var backdrop_color: String?
    public var top_inset: CGFloat?
    public var corner_radius: CGFloat?
    public var peek: Bool?
    public var peek_color: String?

    public init(backdrop_color: String? = nil, top_inset: CGFloat? = nil, corner_radius: CGFloat? = nil, peek: Bool? = nil, peek_color: String? = nil) {
        self.backdrop_color = backdrop_color; self.top_inset = top_inset; self.corner_radius = corner_radius
        self.peek = peek; self.peek_color = peek_color
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        backdrop_color = c.lenient(String.self, .backdrop_color)
        top_inset = c.lenient(CGFloat.self, .top_inset)
        corner_radius = c.lenient(CGFloat.self, .corner_radius)
        peek = c.lenient(Bool.self, .peek)
        peek_color = c.lenient(String.self, .peek_color)
    }

    enum CodingKeys: String, CodingKey { case backdrop_color, top_inset, corner_radius, peek, peek_color }
}

/// a colour band behind the status bar and the chrome rows (`StepPresentation`).
public struct HeaderBand: Codable, Equatable {
    public var color: String?
    public var bottom_padding: CGFloat?
    public var hidden: Bool?

    public init(color: String? = nil, bottom_padding: CGFloat? = nil, hidden: Bool? = nil) {
        self.color = color; self.bottom_padding = bottom_padding; self.hidden = hidden
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = c.lenient(String.self, .color)
        bottom_padding = c.lenient(CGFloat.self, .bottom_padding)
        hidden = c.lenient(Bool.self, .hidden)
    }

    enum CodingKeys: String, CodingKey { case color, bottom_padding, hidden }
}

/// the fade behind a floating bottom zone (`StepPresentation.bottomZoneFade`).
public struct BottomZoneFade: Codable, Equatable {
    public var color: String?
    public var height: CGFloat?

    public init(color: String? = nil, height: CGFloat? = nil) { self.color = color; self.height = height }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = c.lenient(String.self, .color)
        height = c.lenient(CGFloat.self, .height)
    }

    enum CodingKeys: String, CodingKey { case color, height }
}

/// the top edge of the bottom zone (`StepPresentation.bottomZoneEdge`): a line, a shade above it and the zone's fill;
/// flow-wide in settings, or a step's own, where `hidden: true` removes the flow's.
public struct BottomZoneEdge: Codable, Equatable {
    public var line_color: String?
    public var line_thickness: CGFloat?
    public var shade_color: String?
    public var shade_height: CGFloat?
    public var fill_color: String?
    public var top_padding: CGFloat?
    public var hidden: Bool?

    public init(line_color: String? = nil, line_thickness: CGFloat? = nil, shade_color: String? = nil,
                shade_height: CGFloat? = nil, fill_color: String? = nil, top_padding: CGFloat? = nil, hidden: Bool? = nil) {
        self.line_color = line_color; self.line_thickness = line_thickness
        self.shade_color = shade_color; self.shade_height = shade_height
        self.fill_color = fill_color; self.top_padding = top_padding; self.hidden = hidden
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        line_color = c.lenient(String.self, .line_color)
        line_thickness = c.lenient(CGFloat.self, .line_thickness)
        shade_color = c.lenient(String.self, .shade_color)
        shade_height = c.lenient(CGFloat.self, .shade_height)
        fill_color = c.lenient(String.self, .fill_color)
        top_padding = c.lenient(CGFloat.self, .top_padding)
        hidden = c.lenient(Bool.self, .hidden)
    }

    enum CodingKeys: String, CodingKey { case line_color, line_thickness, shade_color, shade_height, fill_color, top_padding, hidden }
}

/// a hairline at the foot of the onboarding chrome (`StepPresentation.navDivider`): flow-wide in settings, or a
/// step's own, where `hidden: true` removes the flow's.
public struct NavDivider: Codable, Equatable {
    public var color: String?
    public var thickness: CGFloat?
    public var hidden: Bool?

    public init(color: String? = nil, thickness: CGFloat? = nil, hidden: Bool? = nil) {
        self.color = color; self.thickness = thickness; self.hidden = hidden
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = c.lenient(String.self, .color)
        thickness = c.lenient(CGFloat.self, .thickness)
        hidden = c.lenient(Bool.self, .hidden)
    }

    enum CodingKeys: String, CodingKey { case color, thickness, hidden }
}

/**
 How the DISMISS control looks — the ✕ that closes the flow.

 🔴 None of this was authorable. The glyph was `Image(systemName: "xmark")` at a hardcoded
 size 14 in `.secondary`, inside a 44×44 frame with 8pt of padding, and the report was the obvious
 consequence: "the skip button's size, its background color and the color of the X cannot be set,
 and it is pushed as far as possible into the top-right corner, which makes it hard to tap".

 The back control has had `back_button_style` for a long time; this is the same shape for the other
 corner, so an author who can style one can style both. Every field is optional and the defaults are
 exactly today's values, so no published flow changes.
 */
public struct DismissButtonStyle: Codable {
    /// A custom glyph (any character). Unset draws the platform ✕.
    public let icon: String?
    public let icon_size: CGFloat?
    public let icon_color: String?
    /// A filled circle behind the glyph — unset draws none, which is today's look.
    public let bg_color: String?
    /// The background's corner radius. Unset is a full circle.
    public let bg_radius: CGFloat?
    /// How far the control sits from the screen edge. Unset is 8.
    public let inset: CGFloat?

    public init(
        icon: String? = nil, icon_size: CGFloat? = nil, icon_color: String? = nil,
        bg_color: String? = nil, bg_radius: CGFloat? = nil, inset: CGFloat? = nil
    ) {
        self.icon = icon; self.icon_size = icon_size; self.icon_color = icon_color
        self.bg_color = bg_color; self.bg_radius = bg_radius; self.inset = inset
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        icon = c.lenient(String.self, .icon)
        icon_size = c.lenient(CGFloat.self, .icon_size)
        icon_color = c.lenient(String.self, .icon_color)
        bg_color = c.lenient(String.self, .bg_color)
        bg_radius = c.lenient(CGFloat.self, .bg_radius)
        inset = c.lenient(CGFloat.self, .inset)
    }

    enum CodingKeys: String, CodingKey {
        case icon, icon_size, icon_color, bg_color, bg_radius, inset
    }

    /// The size the glyph draws at. 14 is what shipped hardcoded.
    public var resolvedIconSize: CGFloat { icon_size ?? 14 }
    /// The inset from the screen edge. 8 is what shipped hardcoded.
    public var resolvedInset: CGFloat { inset ?? 8 }
}

public struct OnboardingSettings: Codable {
    public let show_progress: Bool
    public let allow_back: Bool
    public let skip_to_step: String?
    public let progress_style: String?  // "dots" | "segmented_bar" | "continuous_bar" | "fraction" | "none"
    public let progress_color: String?
    public let progress_track_color: String?
    // Thin sizing (custom height) + multiple colors at once (gradient).
    public let progress_height: CGFloat?
    public let progress_gradient_colors: [String]?
    // Optional "Skip" link beside the progress bar.
    public let progress_skip_label: String?
    // Dynamic color flash on step-advance (the progress fill briefly animates to this color).
    public let progress_flash_color: String?
    public let back_button_style: BackButtonStyle?
    public let dismiss_allowed: Bool?
    /// How the ✕ looks. Unset keeps the values that shipped hardcoded.
    public let dismiss_button_style: DismissButtonStyle?
    /// Global horizontal content padding in points. Default 24.
    public let content_padding: CGFloat?
    /// Global vertical spacing between content blocks in points. Default 12.
    public let block_spacing: CGFloat?
    /// Console-configured haptic feedback (mirrors Android `flow.settings.haptic`). iOS onboarding
    /// previously had no such field and fired no haptics, so a flow's haptic config was iOS-ignored.
    public let haptic: HapticConfig?
    /**
     The flow's own celebration. The console has offered a "Celebration Effect" in the flow
     settings panel since it shipped; Android parsed it into its config object and drew it nowhere,
     and iOS did not parse it at all. `ConfettiOverlay` existed the whole time — it was simply never
     reached from onboarding.

     `on_appear` (the flow's first step) and `on_step_complete` (each advance) are the two moments
     onboarding has. `on_flow_complete` is NOT one of them: the host tears the renderer down when
     `onFlowCompleted` fires, so celebrating there means HOLDING the completion for the effect's
     duration — a change to every flow's completion timing, which needs its own proof.
     */
    public let particle_effect: ParticleEffect?
    /**
     The flow's background. A step whose own `background` decodes to nil draws this one instead of
     `systemBackground` — substituted once, at decode, by `OnboardingFlowConfig.inheritingFlowBackground`,
     so the full-screen backdrop, the chrome tone and unstyled ink all see the same thing.

     Before this, a theme had to be repeated on every step, and a flow that set it on one step drew
     the rest on white. Order: step `background` → this → `systemBackground`.
     */
    public let background: BackgroundStyleConfig?
    /**
     the placement rules this flow was published under, stamped by the publisher (never authored). Nil (a
     flow published before the stamp existed) = 1, the placement every surface shipped; 2 = an unaligned block
     narrower than its row is centred on every surface. iOS already centres such a block in its column under both;
     the one iOS context the stamp changes is a top / centre zone whose blocks all hug (`ThreeZoneStepLayout`).
     */
    public var placement_rules: Int? = nil
    /// The progress bar's colours in dark appearance, a sparse pair over the light ones above: a key
    /// left out is the light value, so a flow without `dark` draws exactly as before. Read through `progressColors`.
    public var dark: OnboardingSettingsDark? = nil

    /// the gap between a zone's top-level blocks: the authored `block_spacing` (never negative), else 12.
    public static func resolvedBlockSpacing(_ authored: Double?) -> Double {
        guard let v = authored, v.isFinite else { return 12 }
        return max(0, v)
    }
    public var resolvedBlockSpacing: Double { Self.resolvedBlockSpacing(block_spacing.map(Double.init)) }

    /// The progress bar's fill and track for the device appearance: the dark half where it sets one, else the light.
    public func progressColors(dark isDark: Bool) -> (fill: String?, track: String?) {
        let d = isDark ? dark : nil
        return (d?.progress_color ?? progress_color, d?.progress_track_color ?? progress_track_color)
    }
    /// flows10 — "top" (unset: the bar above the nav row) | "nav_row" (inside it) | "below_nav" (under it).
    public var progress_placement: String? = nil
    /// flows10 — the nav row's trailing accessory, for every step that does not author its own.
    public var nav_accessory: NavAccessory? = nil
    /// flows10 — a logo centred in the nav row on every step, and its height (24).
    public var nav_logo_url: String? = nil
    public var nav_logo_height: CGFloat? = nil
    /// / a centred nav-row title and a header band, for every step that does not author its own.
    public var nav_title: NavTitle? = nil
    public var header_band: HeaderBand? = nil
    /// a hairline under the chrome on every step that does not author its own.
    public var nav_divider: NavDivider? = nil
    /// the bottom zone's top edge, on every step that does not author its own.
    public var bottom_zone_edge: BottomZoneEdge? = nil
    /// a lighter strip inside the continuous bar's fill (`NavChrome.progressHighlight`).
    public var progress_highlight_color: String? = nil
    public var progress_highlight_height: CGFloat? = nil
    public var progress_highlight_top: CGFloat? = nil
    /// How far the progress bar starts and ends from the screen's edges (points, 0-160); one alone counts for both. Nil = the rule's own places.
    public var progress_inset_left: CGFloat? = nil
    public var progress_inset_right: CGFloat? = nil
    /// skip sign-in while testing. Honoured only with a sandbox key and environment (`SignInTestMode`).
    public var sign_in_test_mode: Bool? = nil

    public init(show_progress: Bool = true, allow_back: Bool = true, skip_to_step: String? = nil,
                progress_style: String? = nil, progress_color: String? = nil, progress_track_color: String? = nil,
                progress_height: CGFloat? = nil, progress_gradient_colors: [String]? = nil,
                progress_skip_label: String? = nil, progress_flash_color: String? = nil,
                back_button_style: BackButtonStyle? = nil, dismiss_allowed: Bool? = nil,
                dismiss_button_style: DismissButtonStyle? = nil,
                content_padding: CGFloat? = nil, block_spacing: CGFloat? = nil, haptic: HapticConfig? = nil,
                particle_effect: ParticleEffect? = nil, background: BackgroundStyleConfig? = nil) {
        self.show_progress = show_progress
        self.allow_back = allow_back
        self.skip_to_step = skip_to_step
        self.progress_style = progress_style
        self.progress_color = progress_color
        self.progress_track_color = progress_track_color
        self.progress_height = progress_height
        self.progress_gradient_colors = progress_gradient_colors
        self.progress_skip_label = progress_skip_label
        self.progress_flash_color = progress_flash_color
        self.back_button_style = back_button_style
        self.dismiss_allowed = dismiss_allowed
        self.dismiss_button_style = dismiss_button_style
        self.content_padding = content_padding
        self.block_spacing = block_spacing
        self.haptic = haptic
        self.particle_effect = particle_effect
        self.background = background
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.show_progress = c.lenient(Bool.self, .show_progress) ?? true
        self.allow_back = c.lenient(Bool.self, .allow_back) ?? true
        self.skip_to_step = c.lenient(String.self, .skip_to_step)
        self.progress_style = c.lenient(String.self, .progress_style)
        self.progress_color = c.lenient(String.self, .progress_color)
        self.progress_track_color = c.lenient(String.self, .progress_track_color)
        self.progress_height = c.lenient(CGFloat.self, .progress_height)
        self.progress_gradient_colors = try c.decodeIfPresent([String].self, forKey: .progress_gradient_colors)
        self.progress_skip_label = c.lenient(String.self, .progress_skip_label)
        self.progress_flash_color = c.lenient(String.self, .progress_flash_color)
        self.back_button_style = try c.decodeIfPresent(BackButtonStyle.self, forKey: .back_button_style)
        self.dismiss_allowed = c.lenient(Bool.self, .dismiss_allowed)
        self.dismiss_button_style = try c.decodeIfPresent(DismissButtonStyle.self, forKey: .dismiss_button_style)
        self.content_padding = c.lenient(CGFloat.self, .content_padding)
        self.block_spacing = c.lenient(CGFloat.self, .block_spacing)
        self.haptic = try c.decodeIfPresent(HapticConfig.self, forKey: .haptic)
        self.particle_effect = try? c.decodeIfPresent(ParticleEffect.self, forKey: .particle_effect)
        // Lenient: a malformed flow background must not drop the whole flow — it falls back to the
        // per-step backgrounds and the platform default, which is what shipped before it existed.
        self.background = try? c.decodeIfPresent(BackgroundStyleConfig.self, forKey: .background)
        self.placement_rules = c.lenient(Int.self, .placement_rules)
        // Lenient: a malformed dark pair must not drop the flow — it draws the light colours, as before it existed.
        self.dark = try? c.decodeIfPresent(OnboardingSettingsDark.self, forKey: .dark)
        self.progress_placement = c.lenient(String.self, .progress_placement)
        self.nav_accessory = try? c.decodeIfPresent(NavAccessory.self, forKey: .nav_accessory)
        self.nav_logo_url = c.lenient(String.self, .nav_logo_url)
        self.nav_logo_height = c.lenient(CGFloat.self, .nav_logo_height)
        self.nav_title = try? c.decodeIfPresent(NavTitle.self, forKey: .nav_title)
        self.header_band = try? c.decodeIfPresent(HeaderBand.self, forKey: .header_band)
        self.nav_divider = try? c.decodeIfPresent(NavDivider.self, forKey: .nav_divider)
        self.bottom_zone_edge = try? c.decodeIfPresent(BottomZoneEdge.self, forKey: .bottom_zone_edge)
        self.progress_highlight_color = c.lenient(String.self, .progress_highlight_color)
        self.progress_highlight_height = c.lenient(CGFloat.self, .progress_highlight_height)
        self.progress_highlight_top = c.lenient(CGFloat.self, .progress_highlight_top)
        self.progress_inset_left = c.lenient(CGFloat.self, .progress_inset_left)
        self.progress_inset_right = c.lenient(CGFloat.self, .progress_inset_right)
        self.sign_in_test_mode = c.lenient(Bool.self, .sign_in_test_mode)
    }

    enum CodingKeys: String, CodingKey {
        case show_progress, allow_back, skip_to_step, progress_style
        case progress_color, progress_track_color, progress_height, progress_gradient_colors, progress_skip_label, progress_flash_color, back_button_style, dismiss_allowed, dismiss_button_style
        case content_padding, block_spacing, haptic, particle_effect, background, placement_rules, dark, sign_in_test_mode
        case progress_highlight_color, progress_highlight_height, progress_highlight_top, progress_inset_left, progress_inset_right
        case progress_placement, nav_accessory, nav_logo_url, nav_logo_height, nav_title, header_band, nav_divider, bottom_zone_edge
    }
}

/// `settings.dark` — the flow's dark-appearance colours. Each key is optional and falls back to light.
public struct OnboardingSettingsDark: Codable, Equatable {
    public let progress_color: String?
    public let progress_track_color: String?

    public init(progress_color: String? = nil, progress_track_color: String? = nil) {
        self.progress_color = progress_color
        self.progress_track_color = progress_track_color
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.progress_color = c.lenient(String.self, .progress_color)
        self.progress_track_color = c.lenient(String.self, .progress_track_color)
    }

    enum CodingKeys: String, CodingKey { case progress_color, progress_track_color }
}

/// A single step within a flow.
/// Next step rule for conditional routing.
public struct NextStepRule: Codable {
    public let condition: AnyCodable?  // "always" or {type: "answer_equals", ...} — backward compat
    public let conditions: [AnyCodable]?  // Array of conditions (preferred)
    public let logic: String?  // "and" | "or" — how to combine conditions
    public let target_step_id: String
}

/// A single step within a flow.
public struct OnboardingStep: Codable, Identifiable {
    public let id: String
    /// The step's authored name ("Screen path 1").
    ///
    /// Decoded solely so a cross-step `answer_key` can name its source step the way the console
    /// writes it. `mapStepsForFirestore` deep-clones the whole step, so this has always been on
    /// the wire — it was simply never decoded, and every name-keyed navigation rule silently
    /// resolved to nil as a result.
    public let name: String?
    public let type: StepType
    /// `var` only so the flow decoder can fill in an inherited flow background.
    public internal(set) var config: StepConfig
    public let hook: StepHookConfig?
    public let next_step_rules: [NextStepRule]?
    /// When true, the progress indicator is hidden on this step but the step still counts toward total progress.
    public let hide_progress: Bool?
    /// When true, the back button is hidden on this step (the step still counts toward total progress).
    public let hide_back: Bool?
    /**
     When true, the SDK asks StoreKit for a review prompt as this step APPEARS.

     🔴 On the step, not on a button, and that is store policy rather than taste: Apple's rule is
     to not call the review prompt in response to a user action, and a tap is exactly that.
     Arriving at a step is a moment in a flow. A button that takes the user to the store page is
     the other half and is allowed — `action: "rate_app"`.

     The OS decides whether anything appears (at most 3 prompts per 365 days) and reports nothing
     about the outcome, deliberately, so an app cannot condition on it. Nothing of ours is drawn.
     */
    public let request_store_review: Bool?

    /**
     The step advances by itself after this many seconds.

     A splash screen and a step with a forgotten button are the same shape on the wire; this is one
     of the two fields that tell them apart. `StepAutoAdvance` holds the precedence (and
     `wait_for_host` below wins over this) and the bounds.
     */
    public let auto_advance_seconds: Double?

    /**
     The step is DECLARED host-driven: it holds until the app calls
     ``AppDNA/advanceOnboardingStep()``, and never times out.

     Carries no rendering of its own. What it buys is that the console's publish warning and the
     platform's dead-end probe can skip the step honestly instead of being told to ignore two step
     ids, and that a leftover `auto_advance_seconds` cannot cut the app's loading short.
     */
    public let wait_for_host: Bool?

    /**
     A tap ANYWHERE on the step advances it.

     A splash screen that is nothing but an image has no button to hang a CTA on, and the only way
     past it was "Allow skip" — which puts a ✕ in the corner, an affordance that says "leave"
     rather than "continue". The pattern this is modelled on is the one every splash uses.

     Composes with `auto_advance_seconds` rather than replacing it: a splash may advance by itself
     after N seconds AND take a tap before that.
     */
    public let tap_anywhere_advances: Bool?

    /// The countdown this step draws while it waits to advance by itself (`AutoAdvanceIndicator`).
    /// Off unless `show: true`. Read at the step root, then under `layout`, like the timer it belongs to.
    public let auto_advance_indicator: [String: AnyCodable]?

    /// The step's content blocks as RAW JSON, ids stamped (`<stepId>/<index path>`).
    ///
    /// The typed model drops what the raw host-data pass needs (`data_templates`, a token in a typed
    /// slot, a `repeat` template), so the raw blocks travel on the step: every parse site gets them
    /// for free and a config refresh cannot mix versions inside a presented flow. Nil = no raw was
    /// captured (a step built in code) → today's view-level template pass, unchanged.
    let rawContentBlocks: [HostJSON]?

    /// flows10 — this step's own nav-row accessory (root → `layout` → `config`), replacing the flow's;
    /// `type: "none"` hides it here. Nil = the flow's (`NavChrome.resolve`).
    public internal(set) var nav_accessory: NavAccessory? = nil
    /// this step's own title, page sheet, header band and swipe paging
    ///, each read root → `layout` → `config` like `nav_accessory`.
    public internal(set) var nav_title: NavTitle? = nil
    public internal(set) var page_sheet: PageSheetStyle? = nil
    public internal(set) var header_band: HeaderBand? = nil
    /// this step's own nav divider (root → `layout` → `config`); `hidden: true` removes the flow's here.
    public internal(set) var nav_divider: NavDivider? = nil
    public internal(set) var bottom_zone_edge: BottomZoneEdge? = nil
    public internal(set) var swipe_advances: Bool? = nil
    /// This step's own `back_button_style`, overriding the flow's key by key (a blue step's white Back), and
    /// `hide_nav_logo` (a splash that drops the flow's logo). Read root → `layout` → `config`.
    public internal(set) var back_button_style: BackButtonStyle? = nil
    public internal(set) var hide_nav_logo: Bool? = nil
    /// the step's content starts on the nav row, the chrome drawn over it (`StepPresentation.contentOnNavRow`).
    /// Read root → `layout` → `config`.
    public internal(set) var content_on_nav_row: Bool? = nil
    /// the bottom zone floats over the scrolling content, and the fade behind it. Root → `layout` → `config`.
    public internal(set) var bottom_zone_floats: Bool? = nil
    /// `center_zone_fill`: the centre zone is centred in the space between the top zone and the bottom zone.
    public internal(set) var center_zone_fill: Bool? = nil
    public internal(set) var bottom_zone_fade: BottomZoneFade? = nil
    /// how full the continuous progress bar is drawn on this step (0–1), over the step count. Root → `layout` → `config`.
    public internal(set) var progress_override: Double? = nil

    private enum CodingKeys: String, CodingKey {
        case id, name, type, config, layout, hook, hide_progress, hide_back, content_blocks, next_step_rules
        case nav_accessory, nav_title, page_sheet, header_band, nav_divider, swipe_advances, back_button_style, hide_nav_logo, content_on_nav_row, bottom_zone_floats, bottom_zone_fade, bottom_zone_edge, center_zone_fill, progress_override
        case request_store_review
        case auto_advance_seconds, wait_for_host, tap_anywhere_advances
        case auto_advance_indicator
        case raw_content_blocks
    }

    /// The step-root `sheets`, read only when the config source has none. Not a `CodingKeys` case: the
    /// decoded sheets live on `config`, which is what the cache encodes.
    private enum RootSheetsKey: String, CodingKey { case sheets }
    private enum NavAccessoryKey: String, CodingKey { case nav_accessory, nav_title, page_sheet, header_band, nav_divider, swipe_advances, back_button_style, hide_nav_logo, content_on_nav_row, bottom_zone_floats, bottom_zone_fade, bottom_zone_edge, center_zone_fill, progress_override }

    /// Only `content_blocks` of a `config` / `layout` object, as raw JSON.
    private struct RawBlocksOnly: Decodable {
        let content_blocks: [HostJSON]?
    }

    /// `hide_progress` / `hide_back` are authored per-step but the console publishes them INSIDE the
    /// step's `layout` object (verified against `OnboardingFlowConfigSyncService.mapStepsForFirestore`,
    /// which never hoists `layout.*` to the step root). Read them from `layout` with a step-root
    /// fallback for any older/hand-written config.
    private enum LayoutFlagKeys: String, CodingKey { case hide_progress, hide_back, request_store_review, auto_advance_seconds, wait_for_host, tap_anywhere_advances, auto_advance_indicator }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let stepId = c.lenient(String.self, .id) ?? UUID().uuidString
        self.id = stepId
        self.name = c.lenient(String.self, .name)
        self.type = try c.decodeIfPresent(StepType.self, forKey: .type) ?? .custom
        self.hook = try c.decodeIfPresent(StepHookConfig.self, forKey: .hook)
        // Step-root first (legacy path), then the layout object where the console actually writes them.
        let rootHideProgress = c.lenient(Bool.self, .hide_progress)
        let rootHideBack = c.lenient(Bool.self, .hide_back)
        // flows10 — the same root-then-layout ladder, then `config` (Android's configMap is config-or-layout).
        self.nav_accessory = (try? c.decodeIfPresent(NavAccessory.self, forKey: .nav_accessory))
            ?? (try? c.nestedContainer(keyedBy: NavAccessoryKey.self, forKey: .layout))
                .flatMap { try? $0.decodeIfPresent(NavAccessory.self, forKey: .nav_accessory) }
            ?? (try? c.nestedContainer(keyedBy: NavAccessoryKey.self, forKey: .config))
                .flatMap { try? $0.decodeIfPresent(NavAccessory.self, forKey: .nav_accessory) }
        // the same root → layout → config ladder.
        let layoutKeys = try? c.nestedContainer(keyedBy: NavAccessoryKey.self, forKey: .layout)
        let configKeys = try? c.nestedContainer(keyedBy: NavAccessoryKey.self, forKey: .config)
        func ladder<T: Decodable>(_ type: T.Type, _ root: CodingKeys, _ nested: NavAccessoryKey) -> T? {
            (try? c.decodeIfPresent(T.self, forKey: root))
                ?? layoutKeys.flatMap { try? $0.decodeIfPresent(T.self, forKey: nested) }
                ?? configKeys.flatMap { try? $0.decodeIfPresent(T.self, forKey: nested) }
        }
        self.nav_title = ladder(NavTitle.self, .nav_title, .nav_title)
        self.page_sheet = ladder(PageSheetStyle.self, .page_sheet, .page_sheet)
        self.header_band = ladder(HeaderBand.self, .header_band, .header_band)
        self.nav_divider = ladder(NavDivider.self, .nav_divider, .nav_divider)
        self.bottom_zone_edge = ladder(BottomZoneEdge.self, .bottom_zone_edge, .bottom_zone_edge)
        self.swipe_advances = ladder(Bool.self, .swipe_advances, .swipe_advances)
        self.back_button_style = ladder(BackButtonStyle.self, .back_button_style, .back_button_style)
        self.hide_nav_logo = ladder(Bool.self, .hide_nav_logo, .hide_nav_logo)
        self.content_on_nav_row = ladder(Bool.self, .content_on_nav_row, .content_on_nav_row)
        self.bottom_zone_floats = ladder(Bool.self, .bottom_zone_floats, .bottom_zone_floats)
        self.center_zone_fill = ladder(Bool.self, .center_zone_fill, .center_zone_fill)
        self.bottom_zone_fade = ladder(BottomZoneFade.self, .bottom_zone_fade, .bottom_zone_fade)
        self.progress_override = ladder(Double.self, .progress_override, .progress_override)
        // Same root-then-layout ladder as the two flags above, for the same reason: the
        // console has published per-step flags inside `layout` before.
        let rootRequestReview = c.lenient(Bool.self, .request_store_review)
        var layoutHideProgress: Bool? = nil
        var layoutHideBack: Bool? = nil
        if let layoutFlags = try? c.nestedContainer(keyedBy: LayoutFlagKeys.self, forKey: .layout) {
            layoutHideProgress = try? layoutFlags.decodeIfPresent(Bool.self, forKey: .hide_progress)
            layoutHideBack = try? layoutFlags.decodeIfPresent(Bool.self, forKey: .hide_back)
        }
        self.request_store_review = rootRequestReview
            ?? (try? c.nestedContainer(keyedBy: LayoutFlagKeys.self, forKey: .layout))
                .flatMap { try? $0.decodeIfPresent(Bool.self, forKey: .request_store_review) }
        self.hide_progress = rootHideProgress ?? layoutHideProgress
        self.hide_back = rootHideBack ?? layoutHideBack
        /*
         The SAME root-then-layout ladder, and here it is the ONLY path that works.
         `updateNodeData` (the flow editor's only writer) puts every Logic-panel flag into
         `data.stepConfig`, which `buildStepsFromGraph` ships as the step's `layout` — so a timer
         an author sets arrives INSIDE `layout`. The builder also hoists these two to the step root
         for a freshly-saved flow, so both places are live and the root wins.

         `Double`, not `Int`: the console accepts 0.5s and a JSON number does not say which it is.
         */
        let layoutFlags = try? c.nestedContainer(keyedBy: LayoutFlagKeys.self, forKey: .layout)
        self.auto_advance_seconds = (try? c.decodeIfPresent(Double.self, forKey: .auto_advance_seconds))
            ?? (layoutFlags.flatMap { try? $0.decodeIfPresent(Double.self, forKey: .auto_advance_seconds) })
        self.wait_for_host = (try? c.decodeIfPresent(Bool.self, forKey: .wait_for_host))
            ?? (layoutFlags.flatMap { try? $0.decodeIfPresent(Bool.self, forKey: .wait_for_host) })
        // Read at the step root AND under `layout`, like the two flags above: the editor
        // writes some step settings into `layout` and a reader that knows only one place misses
        // half the flows (`auto_advance_seconds` learned this the same way).
        self.tap_anywhere_advances = (try? c.decodeIfPresent(Bool.self, forKey: .tap_anywhere_advances))
            ?? (layoutFlags.flatMap { try? $0.decodeIfPresent(Bool.self, forKey: .tap_anywhere_advances) })
        // The countdown, on the same ladder as the timer it draws.
        self.auto_advance_indicator = (try? c.decodeIfPresent([String: AnyCodable].self, forKey: .auto_advance_indicator))
            ?? (layoutFlags.flatMap { try? $0.decodeIfPresent([String: AnyCodable].self, forKey: .auto_advance_indicator) })
        // Read next_step_rules from step level, but also check layout.next_step_rules
        // which may have richer conditions from the Logic panel
        let stepRules = try c.decodeIfPresent([NextStepRule].self, forKey: .next_step_rules)

        // Server writes step content as "layout" or "config" depending on source.
        // Also, content_blocks may be at step level. Try all locations.
        var decoded = try c.decodeIfPresent(StepConfig.self, forKey: .config)
            ?? c.decodeIfPresent(StepConfig.self, forKey: .layout)
            ?? StepConfig()

        // If content_blocks empty in config/layout, check step-level content_blocks.
        //
        // Assigned, not rebuilt. This was a 26-argument re-construction that forwarded every other
        // field by hand — the same shape as the `StepConfigOverrideMerger` bug, where exactly such a
        // rebuild forgot `chat_config` and silently deleted it. Adding a field to `StepConfig` must not
        // require remembering two unrelated places to copy it.
        //
        // The RAW blocks follow the SAME ladder: `(config ?? layout).content_blocks`,
        // then step-root `content_blocks` when that is empty.
        // Same object the typed ladder read: `config` when present and non-null, else `layout`.
        let rawSourceKey: CodingKeys = ((try? c.decodeNil(forKey: .config)) == false) ? .config : .layout
        var rawBlocks: [HostJSON]? = (try? c.decodeIfPresent(RawBlocksOnly.self, forKey: rawSourceKey))?.content_blocks
        if (decoded.content_blocks ?? []).isEmpty {
            // The step-root copy, element by element.
            if let stepBlocks = try c.decodeLenientArray(ContentBlock.self, forKey: .content_blocks, in: "step[\(stepId)].content_blocks"), !stepBlocks.isEmpty {
                decoded.content_blocks = stepBlocks
                rawBlocks = try? c.decodeIfPresent([HostJSON].self, forKey: .content_blocks)
            }
        }
        // Our own cache writes `raw_content_blocks` beside the typed config (the typed encode would
        // drop every `data_templates`). Read ONLY when decoding that cache — a live document never
        // carries the key, and a dedicated decoder flags the cache path (RemoteConfigManager).
        if decoder.userInfo[.appdnaOnboardingFromCache] as? Bool == true,
           let cached = try? c.decodeIfPresent([HostJSON].self, forKey: .raw_content_blocks) {
            rawBlocks = cached
        }
        // Stable ids: stamp every id-less block at any depth on a copy taken once here, and decode
        // the step's authored typed blocks FROM that stamped raw, so authored readers (secret ids,
        // prefetch) and resolved blocks see identical ids. Falls back to the typed decode above.
        var stampedRaw: [HostJSON]? = nil
        if let rawBlocks, !rawBlocks.isEmpty {
            let stamped = rawBlocks.enumerated().map { HostDataResolver.stampBlockIds($1, stepId: stepId, blockIndex: $0) }
            if let data = try? JSONEncoder().encode(stamped),
               let typed = try? JSONDecoder().decodeLenientArray(ContentBlock.self, from: data, in: "step[\(stepId)].stamped_blocks") {
                decoded.content_blocks = typed
                stampedRaw = stamped
            }
        }
        self.rawContentBlocks = stampedRaw
        // the sheets follow the `content_blocks` ladder: the config source, else the step root.
        if (decoded.sheets ?? []).isEmpty,
           let root = try? decoder.container(keyedBy: RootSheetsKey.self),
           let rootSheets = StepSheets.normalized(try? root.decodeLenientArray(StepSheet.self, forKey: .sheets, in: "step[\(stepId)].sheets")) {
            decoded.sheets = rootSheets
        }
        self.config = decoded
        self.next_step_rules = stepRules
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encode(type, forKey: .type)
        try c.encode(config, forKey: .config)
        try c.encodeIfPresent(hook, forKey: .hook)
        try c.encodeIfPresent(hide_progress, forKey: .hide_progress)
        try c.encodeIfPresent(hide_back, forKey: .hide_back)
        // At the root, which the decoder reads first, so a cold start from the cache keeps it.
        try c.encodeIfPresent(nav_accessory, forKey: .nav_accessory)
        try c.encodeIfPresent(nav_title, forKey: .nav_title)
        try c.encodeIfPresent(page_sheet, forKey: .page_sheet)
        try c.encodeIfPresent(header_band, forKey: .header_band)
        try c.encodeIfPresent(nav_divider, forKey: .nav_divider)
        try c.encodeIfPresent(bottom_zone_edge, forKey: .bottom_zone_edge)
        try c.encodeIfPresent(swipe_advances, forKey: .swipe_advances)
        try c.encodeIfPresent(back_button_style, forKey: .back_button_style)
        try c.encodeIfPresent(hide_nav_logo, forKey: .hide_nav_logo)
        try c.encodeIfPresent(content_on_nav_row, forKey: .content_on_nav_row)
        try c.encodeIfPresent(bottom_zone_floats, forKey: .bottom_zone_floats)
        try c.encodeIfPresent(center_zone_fill, forKey: .center_zone_fill)
        try c.encodeIfPresent(bottom_zone_fade, forKey: .bottom_zone_fade)
        try c.encodeIfPresent(progress_override, forKey: .progress_override)
        /*
         🔴 `request_store_review` was NOT encoded, and this encoder is the SDK's own onboarding
         cache. So a flow that asked for a review prompt lost the request on the next COLD START —
         the step rendered identically and simply never asked. Found while adding the two fields
         below, which would have had the same hole.
         */
        try c.encodeIfPresent(request_store_review, forKey: .request_store_review)
        try c.encodeIfPresent(auto_advance_seconds, forKey: .auto_advance_seconds)
        try c.encodeIfPresent(wait_for_host, forKey: .wait_for_host)
        /*
         🔴 And the gate caught the NEXT one the same way: `tap_anywhere_advances` was
         decoded, from both the root and the layout rung, and never encoded. A splash authored
         "tap anywhere to advance" would have advanced on the warm launch that wrote the cache and
         had no way forward at all on the next cold one.
        */
        try c.encodeIfPresent(tap_anywhere_advances, forKey: .tap_anywhere_advances)
        // Encoded too, or a cold start from the cache loses the countdown.
        try c.encodeIfPresent(auto_advance_indicator, forKey: .auto_advance_indicator)
        try c.encodeIfPresent(next_step_rules, forKey: .next_step_rules)
        // Verbatim, so a cold start from the cache keeps `data_templates` / `repeat`.
        try c.encodeIfPresent(rawContentBlocks, forKey: .raw_content_blocks)
    }

    public init(id: String = "", type: StepType = .custom, config: StepConfig = StepConfig(), hook: StepHookConfig? = nil, hide_progress: Bool? = nil, hide_back: Bool? = nil, next_step_rules: [NextStepRule]? = nil, name: String? = nil, request_store_review: Bool? = nil, auto_advance_seconds: Double? = nil, wait_for_host: Bool? = nil, tap_anywhere_advances: Bool? = nil, auto_advance_indicator: [String: AnyCodable]? = nil) {
        self.rawContentBlocks = nil
        self.auto_advance_indicator = auto_advance_indicator
        self.id = id
        self.name = name
        self.type = type
        self.config = config
        self.hook = hook
        self.hide_progress = hide_progress
        self.hide_back = hide_back
        self.request_store_review = request_store_review
        self.auto_advance_seconds = auto_advance_seconds
        self.wait_for_host = wait_for_host
        self.tap_anywhere_advances = tap_anywhere_advances
        self.next_step_rules = next_step_rules
    }

    public enum StepType: String, Codable, Equatable {
        case welcome
        case question
        case value_prop
        case custom
        case form
        case interactive_chat
        /*
         `splash` is a first-class case, not an unknown that falls through to `.custom`.

         The fallback below renders a splash correctly today, because both SDKs draw a step from
         its `content_blocks` and a splash is content like any other — what makes it a splash
         rather than a dead end is `auto_advance_seconds` / `wait_for_host` on the STEP.
         `check:sdk-parity` still asked for the case and was RED from the moment the type went
         into the agent catalog: a type the console can publish and the SDK cannot NAME is a type
         nothing can ever branch on, and the gate is right to insist before something needs to.
         */
        case splash

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let rawValue = try container.decode(String.self)
            self = StepType(rawValue: rawValue) ?? .custom
        }
    }
}

extension CodingUserInfoKey {
    /// Set ONLY on the dedicated decoder that reads the SDK's own onboarding cache.
    static let appdnaOnboardingFromCache = CodingUserInfoKey(rawValue: "ai.appdna.onboarding.fromCache")!
}

// MARK: - Step Hook Config

/// Server-side webhook configuration for a step.
public struct StepHookConfig: Codable {
    public let enabled: Bool?
    public let webhook_url: String?
    public let timeout_ms: Int?
    public let loading_text: String?
    public let error_text: String?
    public let retry_count: Int?
    public let headers: [String: String]?
}

/// Step configuration — varies by step type.
/// The authored content of one onboarding step.
///
/// The fields are `var`, not `let`, and that is load-bearing: `StepConfigOverrideMerger` used to apply
/// a host override by REBUILDING this struct field-by-field through the memberwise init, and it forgot
/// `chat_config`. A rebuild that forgets a field does not fail — it silently DELETES it. Overrides are
/// applied by copying this value and assigning the two or three fields the override actually names, so
/// a field nobody remembered survives by construction.
public struct StepConfig: Codable {
    // welcome
    public var title: String?
    public var subtitle: String?
    public var image_url: String?
    public var cta_text: String?
    public var skip_enabled: Bool?

    // question
    public var options: [QuestionOption]?
    public var selection_mode: SelectionMode?

    // value_prop
    public var items: [ValuePropItem]?

    // custom
    public var layout: [String: AnyCodable]?

    // form
    public var fields: [FormField]?
    public var validation_mode: String?  // "on_submit" or "realtime"

    // Populated by applyOverrides from StepConfigOverride.fieldDefaults
    public var field_defaults: [String: AnyCodable]?

    // Interactive chat
    public var chat_config: ChatConfig?

    // Content blocks (block-based step rendering)
    public var content_blocks: [ContentBlock]?
    public var layout_variant: String?   // image_top, image_bottom, image_fullscreen, image_split, no_image
    public var background: BackgroundStyleConfig?
    public var text_style: TextStyleConfig?
    public var element_style: ElementStyleConfig?
    public var animation: AnimationConfig?
    public var localizations: [String: [String: String]]?
    public var default_locale: String?
    // Navigation rules from layout (may have Logic panel conditions)
    public var next_step_rules: [NextStepRule]?
    // Per-step progress bar color override (overrides flow.settings.progress_color)
    public var progress_color: String?

    // Permission-step contract. The console serializer writes these at the
    // step-content TOP LEVEL (siblings of `content_blocks`), NOT under the inner `layout`
    // sub-map. They were previously only read from `layout[...]` → resolved to nil → every
    // authored permission step emitted `permission_unavailable` and advanced without prompting.
    // Decode them as first-class fields here; the renderer prefers these, falling back to the
    // inner `layout` map only for safety.
    public var permission_type: String?
    public var show_settings_fallback_on_denied: Bool?
    public var settings_fallback_label: String?

    /// the step's sheets (`sheets`, beside `content_blocks`). See `StepSheets`.
    public var sheets: [StepSheet]?

    private enum CodingKeys: String, CodingKey {
        case title, subtitle, image_url, cta_text, skip_enabled
        case options, selection_mode, items, layout, next_step_rules
        case fields, validation_mode, field_defaults
        case chat_config
        case content_blocks, layout_variant, background
        case text_style, element_style, animation
        case localizations, default_locale
        case progress_color
        case permission_type, show_settings_fallback_on_denied, settings_fallback_label
        case sheets
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = c.lenient(String.self, .title)
        subtitle = c.lenient(String.self, .subtitle)
        image_url = c.lenient(String.self, .image_url)
        cta_text = c.lenient(String.self, .cta_text)
        skip_enabled = c.lenient(Bool.self, .skip_enabled)
        options = try c.decodeIfPresent([QuestionOption].self, forKey: .options)
        selection_mode = try c.decodeIfPresent(SelectionMode.self, forKey: .selection_mode)
        items = try c.decodeIfPresent([ValuePropItem].self, forKey: .items)
        layout = try c.decodeIfPresent([String: AnyCodable].self, forKey: .layout)
        fields = try c.decodeIfPresent([FormField].self, forKey: .fields)
        validation_mode = c.lenient(String.self, .validation_mode)
        field_defaults = nil  // Never from JSON; only set via applyOverrides
        chat_config = try c.decodeIfPresent(ChatConfig.self, forKey: .chat_config)
        // The `config`/`layout` copy, which is the one the device prefers.
        content_blocks = try c.decodeLenientArray(ContentBlock.self, forKey: .content_blocks, in: "stepConfig.content_blocks")
        layout_variant = c.lenient(String.self, .layout_variant)
        background = try c.decodeIfPresent(BackgroundStyleConfig.self, forKey: .background)
        text_style = try c.decodeIfPresent(TextStyleConfig.self, forKey: .text_style)
        element_style = try c.decodeIfPresent(ElementStyleConfig.self, forKey: .element_style)
        animation = try c.decodeIfPresent(AnimationConfig.self, forKey: .animation)
        localizations = try c.decodeIfPresent([String: [String: String]].self, forKey: .localizations)
        default_locale = c.lenient(String.self, .default_locale)
        next_step_rules = try c.decodeIfPresent([NextStepRule].self, forKey: .next_step_rules)
        progress_color = c.lenient(String.self, .progress_color)
        // Decoded from the SAME top-level container as content_blocks (console siblings).
        permission_type = c.lenient(String.self, .permission_type)
        show_settings_fallback_on_denied = c.lenient(Bool.self, .show_settings_fallback_on_denied)
        settings_fallback_label = c.lenient(String.self, .settings_fallback_label)
        // Lenient: a malformed sheet drops that sheet, never the step.
        sheets = StepSheets.normalized(try c.decodeLenientArray(StepSheet.self, forKey: .sheets, in: "stepConfig.sheets"))
    }

    // Public memberwise init used by applyOverrides and default construction
    public init(
        title: String? = nil, subtitle: String? = nil, image_url: String? = nil,
        cta_text: String? = nil, skip_enabled: Bool? = nil,
        options: [QuestionOption]? = nil, selection_mode: SelectionMode? = nil,
        items: [ValuePropItem]? = nil, layout: [String: AnyCodable]? = nil,
        fields: [FormField]? = nil, validation_mode: String? = nil,
        field_defaults: [String: AnyCodable]? = nil,
        chat_config: ChatConfig? = nil,
        content_blocks: [ContentBlock]? = nil, layout_variant: String? = nil,
        background: BackgroundStyleConfig? = nil, text_style: TextStyleConfig? = nil,
        element_style: ElementStyleConfig? = nil, animation: AnimationConfig? = nil,
        localizations: [String: [String: String]]? = nil, default_locale: String? = nil,
        next_step_rules: [NextStepRule]? = nil,
        progress_color: String? = nil,
        permission_type: String? = nil,
        show_settings_fallback_on_denied: Bool? = nil,
        settings_fallback_label: String? = nil,
        sheets: [StepSheet]? = nil
    ) {
        self.title = title; self.subtitle = subtitle; self.image_url = image_url
        self.cta_text = cta_text; self.skip_enabled = skip_enabled
        self.options = options; self.selection_mode = selection_mode
        self.items = items; self.layout = layout
        self.fields = fields; self.validation_mode = validation_mode
        self.field_defaults = field_defaults; self.chat_config = chat_config
        self.content_blocks = content_blocks; self.layout_variant = layout_variant
        self.background = background; self.text_style = text_style
        self.element_style = element_style; self.animation = animation
        self.localizations = localizations; self.default_locale = default_locale
        self.next_step_rules = next_step_rules
        self.progress_color = progress_color
        self.permission_type = permission_type
        self.show_settings_fallback_on_denied = show_settings_fallback_on_denied
        self.settings_fallback_label = settings_fallback_label
        self.sheets = sheets
    }
}

public struct QuestionOption: Codable, Identifiable {
    public let id: String?
    public let label: String?
    public let icon: String?
    public let subtitle: String?
}

public enum SelectionMode: String, Codable {
    case single
    case multi

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = SelectionMode(rawValue: rawValue) ?? .single
    }
}

public struct ValuePropItem: Codable, Identifiable {
    public let icon: String?
    public let title: String?
    public let subtitle: String?

    public var id: String { title ?? UUID().uuidString }
}

// MARK: - Form Field Types

public enum FormFieldType: String, Codable {
    case text, textarea, number, email, phone
    // Previously-missing types now first-class on iOS so the
    // dispatch in `FormStepView.fieldControl(_:)` matches Android (which
    // already renders all 22 of these). The schema source-of-truth is
    // `flow.schema.ts FORM_FIELD_TYPES`.
    case password
    case url
    case date, time, datetime
    case select, slider, toggle, stepper, segmented
    case location
    case rating
    case range_slider
    case image_picker
    case color
    case multiline_chips
    case signature

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = FormFieldType(rawValue: rawValue) ?? .text
    }
}

public struct FormFieldOption: Codable, Identifiable {
    public let id: String?
    public let label: String?
    public let icon: String?
    public let value: AnyCodable?
}

public struct FormFieldValidation: Codable {
    public let pattern: String?
    public let pattern_message: String?
}

public struct FormFieldDependency: Codable {
    public let field_id: String?
    public let operator_type: String?  // equals, not_equals, contains, not_empty, empty, gt, lt, is_set
    public let value: AnyCodable?

    private enum CodingKeys: String, CodingKey {
        case field_id
        case operator_type = "operator"
        case value
    }
}

public struct FormFieldConfig: Codable {
    public let max_length: Int?
    public let min_length: Int?
    public let keyboard_type: String?
    public let autocapitalize: String?
    public let autocorrect: Bool?
    public let multiline_min_lines: Int?
    public let min_value: Double?
    public let max_value: Double?
    public let step: Double?
    public let unit: String?
    public let decimal_places: Int?
    public let min_date: String?
    public let max_date: String?
    public let date_format: String?
    public let picker_style: String?
    public let search_enabled: Bool?
    public let multi_select: Bool?
    public let max_selections: Int?
    public let default_value: AnyCodable?
    // Location
    public let location_type: String?
    public let location_bias_country: String?
    public let location_language: String?
    public let location_placeholder: String?
    public let location_min_chars: Int?
    // Rating
    public let max_stars: Int?
    public let allow_half: Bool?
    public let star_size: Int?
    public let filled_color: String?
    public let empty_color: String?
    // range_slider
    public let min_label: String?
    public let max_label: String?
    // image_picker
    public let max_size_mb: Double?
    public let allowed_types: String?
    public let aspect_ratio: String?
    public let placeholder_text: String?
    // Color picker
    public let default_color: String?
    public let show_opacity: Bool?
    public let preset_colors: [String]?
    // url
    public let validate_format: Bool?
    // multiline_chips
    public let max_chips: Int?
    public let suggestions: [String]?
    public let allow_custom: Bool?
    // Signature
    public let stroke_color: String?
    public let stroke_width: Double?
    public let clear_button_text: String?
}

/// Per-field style envelope mirroring `FormFieldStyleSchema`
/// in `flow.schema.ts:101-109` and the Android `FormFieldStyle` data
/// class. Authors set these in the console; the renderer applies them
/// to the equivalent SwiftUI controls (Toggle.tint, TextField overlay
/// border, corner_radius). The free-form sub-maps `label_style`,
/// `input_style`, `error_style` are untyped because the schema treats
/// them as opaque records — authors can pass any sub-keys.
public struct FormFieldStyle: Codable {
    public let label_style: AnyCodable?
    public let input_style: AnyCodable?
    public let error_style: AnyCodable?
    public let corner_radius: Double?
    public let border_color: String?
    public let focus_border_color: String?
    public let background_color: String?
}

public struct FormField: Codable, Identifiable {
    public let id: String
    public let type: FormFieldType
    public let label: String
    public let placeholder: String?
    public let required: Bool
    public let validation: FormFieldValidation?
    public let options: [FormFieldOption]?
    public let config: FormFieldConfig?
    /// The SAME `config` object, kept raw.
    ///
    /// `FormFieldConfig` is a typed struct, so every key it does not declare is dropped at decode.
    /// The console's Select field offers six display styles and roughly twenty option-styling keys;
    /// none of them are declared here, so `display_style: "image_tiles"` never survived parsing and
    /// the field always fell through to a `.menu` Picker — "a small list, only visible when
    /// press-and-holding the label", as reported.
    ///
    /// Keeping the raw dict lets a form Select render through the same engine the `input_select`
    /// CONTENT block uses, rather than growing a second implementation of six layouts that would
    /// diverge from the first.
    public let config_raw: [String: AnyCodable]?
    public let depends_on: FormFieldDependency?
    public let style: FormFieldStyle?

    private enum CodingKeys: String, CodingKey {
        case id, type, label, placeholder, required, validation, options, config, depends_on, style
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.lenient(String.self, .id) ?? UUID().uuidString
        self.type = try c.decodeIfPresent(FormFieldType.self, forKey: .type) ?? .text
        self.label = c.lenient(String.self, .label) ?? ""
        self.placeholder = c.lenient(String.self, .placeholder)
        self.required = c.lenient(Bool.self, .required) ?? false
        // Decoded from the same key as `config`; `try?` so a shape the typed struct rejects costs
        // the raw copy only, never the field.
        self.config_raw = try? c.decodeIfPresent([String: AnyCodable].self, forKey: .config)
        self.validation = try c.decodeIfPresent(FormFieldValidation.self, forKey: .validation)
        self.options = try c.decodeIfPresent([FormFieldOption].self, forKey: .options)
        self.config = try c.decodeIfPresent(FormFieldConfig.self, forKey: .config)
        self.depends_on = try c.decodeIfPresent(FormFieldDependency.self, forKey: .depends_on)
        self.style = try c.decodeIfPresent(FormFieldStyle.self, forKey: .style)
    }
}

// MARK: - Async Step Hook Types

/// Result of the async step hook called before advancing.
public enum StepAdvanceResult {
    /// Continue to next step normally.
    case proceed

    /// Continue to next step, merging additional data into responses.
    case proceedWithData([String: Any])

    /// Block advancement. Stay on current step and display error message.
    case block(message: String)

    /// Skip to a specific step by ID (override next_step_rules).
    case skipTo(stepId: String)

    /// Skip to a specific step, merging data.
    case skipToWithData(stepId: String, data: [String: Any])

    /// Stay on the current step without advancing and without showing an error.
    /// Use this when your hook handled the user's action (e.g., sent a password
    /// reset email, displayed a success popup yourself) and you want the user to
    /// remain on the same step.
    ///
    /// - Parameter message: Optional non-error message to display as a success
    ///   toast/banner. Pass `nil` to stay silently — your code handles all UI.
    ///   Pass a non-empty string and the SDK renders it in success styling
    ///   (distinct from `.block`'s error styling).
    case stay(message: String? = nil)

    /// the host has finished with this flow (a sign-in or sign-up succeeded): end it now.
    ///
    /// The step completes, then the flow (`onboarding_flow_completed`, `onOnboardingCompleted`), whatever steps
    /// were left. If the pressed button has an authored `auth_success_link`, the app opens it after completion.
    case complete

    /// as ``complete``, then open `url` (the host's choice wins over the authored
    /// `auth_success_link`). A blank `url` is ``complete``.
    case completeWithDeepLink(url: String)
}

// MARK: - — sign-in hook bridge floor

extension StepAdvanceResult {
    /// The floor a wrapper bridge applies to `onBeforeStepAdvance` for a sign-in action: 120 s.
    ///
    /// The native core never times this hook out; only the Flutter / React Native bridges do (5 s by
    /// default). A sign-in spans OS sheets, account pickers, 2FA and a backend round trip, so a bridge
    /// that gave up at 5 s blocked every real sign-in. It stays bounded so a handler that never answers
    /// cannot pin the "Processing…" overlay forever.
    /// Internal: no wrapper reads it — they call `minimumBridgeTimeout(stepData:)`.
    static let authBridgeTimeout: TimeInterval = 120

    /// The minimum time a wrapper bridge must wait for the host's `onBeforeStepAdvance` answer, or
    /// `nil` when no floor applies. Each bridge waits `max(configured, minimumBridgeTimeout(stepData:) ?? 0)`.
    ///
    /// - Parameter stepData: the step data the bridge forwards to the host (its `action` key names
    ///   the button action that triggered the advance).
    public static func minimumBridgeTimeout(stepData: [String: Any]?) -> TimeInterval? {
        guard let action = stepData?["action"] as? String,
              AuthActionPolicy.bridgeFloorActions.contains(action) else { return nil }
        return authBridgeTimeout
    }

    /// The wait a wrapper bridge applies to `onBeforeStepAdvance`: `max(configured, floor)` — the one
    /// line prescribes. INTERNAL: the public API is
    /// `minimumBridgeTimeout(stepData:)` only; each wrapper computes the max itself.
    static func bridgeTimeout(configured: TimeInterval, stepData: [String: Any]?) -> TimeInterval {
        max(configured, minimumBridgeTimeout(stepData: stepData) ?? 0)
    }
}

// MARK: - — a wrapper bridge's onBeforeStepAdvance reply

extension StepAdvanceResult {
    /// The decision types a wrapper bridge understands in a host's `onBeforeStepAdvance` reply
    /// (`{type: …}` from Dart / JavaScript).
    static let bridgeDecisionTypes: Set<String> = [
        "proceed", "proceedWithData", "block", "skipTo", "skipToWithData", "stay",
        // the host signed the user in and the flow ends.
        "complete", "completeWithDeepLink",
    ]

    /// Did the host make an EXPLICIT, RECOGNISED decision? A wrapper bridge's auth gate blocks a
    /// sign-in step unless this is true. Not a decision: a non-map, the `__appdna_unhandled` sentinel,
    /// a map with no or an unknown `type` — and a `skipTo` / `skipToWithData` whose `stepId` is missing,
    /// not a string or blank. That last one used to count: `{type: "skipTo"}` decoded to
    /// `skipTo("")`, which names no step and so ADVANCED — past a sign-in step nobody signed in on.
    public static func isExplicitBridgeDecision(_ reply: Any?) -> Bool {
        guard let map = reply as? [String: Any] else { return false }
        if map["__appdna_unhandled"] as? Bool == true { return false }
        guard let type = map["type"] as? String, bridgeDecisionTypes.contains(type) else { return false }
        if type == "skipTo" || type == "skipToWithData" {
            return bridgeSkipTarget(reply: map) != nil
        }
        return true
    }

    /// The step a `skipTo` / `skipToWithData` reply names, or nil when the reply is not a skip or its
    /// `stepId` is missing, not a string or blank. A wrapper decodes a nil target as NO skip — the reply
    /// then means what it says without the skip (`proceedWithData` when it carries data, else
    /// `proceed`), and on a sign-in step it is not a decision at all (see `isExplicitBridgeDecision`).
    /// the result a `complete` / `completeWithDeepLink` bridge reply decodes to, or nil when the
    /// reply is neither. A `completeWithDeepLink` whose `url` is missing, not a string or blank is ``complete``.
    /// One decoder for both wrappers, so Flutter and React Native cannot disagree about the wire.
    public static func bridgeCompletion(reply: Any?) -> StepAdvanceResult? {
        guard let map = reply as? [String: Any], let type = map["type"] as? String else { return nil }
        switch type {
        case "complete":
            return .complete
        case "completeWithDeepLink":
            if let url = (map["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
                return .completeWithDeepLink(url: url)
            }
            return .complete
        default:
            return nil
        }
    }

    public static func bridgeSkipTarget(reply: Any?) -> String? {
        guard let map = reply as? [String: Any],
              let type = map["type"] as? String, type == "skipTo" || type == "skipToWithData",
              let stepId = map["stepId"] as? String,
              !stepId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return stepId
    }
}

/// Optional config override for dynamic step content.
public struct StepConfigOverride {
    /// Override field values (for form steps — pre-fill fields).
    public var fieldDefaults: [String: Any]?

    /// Override title text.
    public var title: String?

    /// Override subtitle text.
    public var subtitle: String?

    /// Override CTA text.
    public var ctaText: String?

    /// Options supplied by the HOST APP, keyed by block id.
    ///
    /// The app reads its own backend with its own client, auth and cache, and hands the list over.
    /// No network, no credentials and no retry semantics inside this SDK — which is the point:
    /// a customer whose list lives behind their own auth cannot be served by our fetcher.
    ///
    /// `[blockId: [InputOption]]`. A block not named here keeps its authored options.
    public var fieldOptions: [String: [InputOption]]?

    /// The host's data for THIS step, addressable from the console as `{{hook_data.…}}`.
    ///
    /// This is not another override: nothing here replaces a field. It is a read-only namespace the
    /// renderer's existing resolver reads, so the AUTHOR decides what is dynamic (by typing
    /// `{{hook_data.tour.price}}` in the console, or setting a block `binding` to `hook_data.…`) and
    /// the host only supplies the values. That is why it is not the `layoutOverrides` mistake
    /// documented below — an unbounded bag that can overwrite any part of a step. The reachable
    /// surface is exactly the resolver's whitelist, and a path no author referenced does nothing.
    ///
    /// It exists because a screen that must show live data ON ARRIVAL — a recommendation card, a
    /// booking summary, an audio preview — has no interaction to trigger
    /// `ElementInteractionResult.fieldConfigPatches`, which fires only after a tap. `hook_data` was
    /// designed for this (it is one of the six roots `resolveDotPath` accepts) and had no producer:
    /// every `{{hook_data.x}}` in every flow resolved to nothing on both platforms.
    ///
    /// Values are plain JSON-ish (`String`, number, `Bool`, arrays, nested dictionaries); paths walk
    /// dictionaries and index arrays, so `hook_data.recommendations.0.imageUrl` works.
    public var dataContext: [String: Any]?

    /// `layoutOverrides` was REMOVED here.
    ///
    /// It was declared on all four SDKs and bridged by the wrappers, and no renderer ever read it:
    /// a host could set it and nothing happened. Making it work was the wrong fix — a bag that can
    /// overwrite any part of a step is unbounded, untestable, and a promise we would have to keep
    /// forever. `fieldOptions` gives the one real use case a typed home instead.
    ///
    /// Removing a public field is normally breaking; here nothing ever read it, so no host can
    /// depend on its behaviour.
    /// The route a `map` block draws, supplied by the HOST APP, keyed by block id.
    ///
    /// The third and last route source, and the only one that can answer "where is this delivery
    /// right now": authored stops are fixed at publish time, and a template variable can only carry
    /// what the flow already knows. The app calls its own routing service with its own client and
    /// hands the result over. No network, no credentials and no map-provider SDK inside ours.
    ///
    /// Typed rather than a free-form `field_config` patch on purpose — see the `layoutOverrides`
    /// note above. A route has a shape, so it gets a type.
    ///
    /// `[blockId: MapRouteOverride]`. A block not named here keeps its authored route.
    public var mapRoutes: [String: MapRouteOverride]?

    public init(
        fieldDefaults: [String: Any]? = nil,
        title: String? = nil,
        subtitle: String? = nil,
        ctaText: String? = nil,
        fieldOptions: [String: [InputOption]]? = nil,
        dataContext: [String: Any]? = nil,
        mapRoutes: [String: MapRouteOverride]? = nil
    ) {
        self.fieldDefaults = fieldDefaults
        self.title = title
        self.subtitle = subtitle
        self.ctaText = ctaText
        self.fieldOptions = fieldOptions
        self.dataContext = dataContext
        self.mapRoutes = mapRoutes
    }

    /// The one public way to turn a wrapper bridge's raw `[blockId: [polyline, stops]]`
    /// into typed route overrides.
    ///
    /// Public and in the core for the same reason `decodeFieldOptions` is: a second decoder written
    /// inside a wrapper would compile happily while quietly diverging from this one.
    ///
    /// Returns nil for anything unusable, so a malformed bridge payload leaves the block's authored
    /// route standing rather than blanking the map.
    public static func decodeMapRoutes(_ raw: Any?) -> [String: MapRouteOverride]? {
        guard let byBlock = raw as? [String: Any] else { return nil }
        var out: [String: MapRouteOverride] = [:]
        for (blockId, value) in byBlock {
            guard let route = value as? [String: Any] else { continue }
            let stops: [MapRouteStop] = ((route["stops"] as? [Any]) ?? []).compactMap { s in
                guard let stop = s as? [String: Any] else { return nil }
                let lat = (stop["lat"] as? Double) ?? (stop["lat"] as? Int).map(Double.init)
                let lng = (stop["lng"] as? Double) ?? (stop["lng"] as? Int).map(Double.init)
                guard let la = lat, let ln = lng, la.isFinite, ln.isFinite else { return nil }
                return MapRouteStop(lat: la, lng: ln, title: stop["title"] as? String)
            }
            let polyline = (route["polyline"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            // Neither a line nor a place is not a route — drop it rather than blanking the map.
            if polyline == nil && stops.isEmpty { continue }
            out[blockId] = MapRouteOverride(polyline: polyline, stops: stops)
        }
        return out.isEmpty ? nil : out
    }
}

/// A route handed to a `map` block at runtime.
///
/// `polyline` is Google's encoded-polyline format, which is what every routing service returns and
/// what Mapbox's `path` overlay takes. Supplying it draws the real road geometry; supplying only
/// `stops` draws straight lines between them. Both together is the normal case: the line follows
/// the roads and the pins mark the stops.
public struct MapRouteOverride {
    public let polyline: String?
    public let stops: [MapRouteStop]

    public init(polyline: String? = nil, stops: [MapRouteStop] = []) {
        self.polyline = polyline
        self.stops = stops
    }
}

/// One point on a host-supplied route.
public struct MapRouteStop {
    public let lat: Double
    public let lng: Double
    public let title: String?

    public init(lat: Double, lng: Double, title: String? = nil) {
        self.lat = lat
        self.lng = lng
        self.title = title
    }
}

// MARK: - Element interaction (backend-interactive elements)

/// Result of `onElementInteraction` — lets the host push state back into the live step from its backend
/// (e.g. user taps a calendar day → backend confirms → update the rendered element without leaving the step).
public struct ElementInteractionResult {
    /// Per-block `field_config` patches to merge + re-render. Keyed by blockId → (key → value).
    public var fieldConfigPatches: [String: [String: Any]]?
    /// Patches to merge into the step's `inputValues` (keyed by field_id).
    public var inputValuePatches: [String: Any]?
    /// Replacement options, keyed by blockId. The same shape `StepConfigOverride.fieldOptions`
    /// takes at render time.
    ///
    /// Without this the refresh action could not change the thing it exists to change: a select's
    /// options live in `block.field_options`, and `fieldConfigPatches` merges into `field_config` —
    /// a different field the renderer never reads for options. A "Load more" button could fire the
    /// hook and then have nothing to hand back.
    public var fieldOptions: [String: [InputOption]]?
    /// When true, advance to the next step after handling this interaction.
    public var advance: Bool
    /// New host data for THIS step, merged into its `{{hook_data.…}}` namespace
    /// **shallowly, per top-level key**: a key named here replaces that key's value whole, a key not
    /// named keeps its value, and an `NSNull()` value REMOVES the key. Everything that reads
    /// `hook_data` — tokens, `data_templates`, bindings and a Select's `repeat.source` — re-resolves,
    /// so "Show more" is `dataContext: ["recommendations": accumulatedList]`.
    ///
    /// Honoured on the result of EVERY interaction, not only `refresh`. `nil` or `[:]` changes
    /// nothing. Keys are top-level names, not paths (`"a.b"` is a key named `a.b`). Never persisted,
    /// sent to the backend or tracked.
    ///
    /// Last in `init` on purpose: Swift argument order is part of every call, and the wrappers'
    /// bridges construct this type positionally-by-label.
    public var dataContext: [String: Any]?

    public init(
        fieldConfigPatches: [String: [String: Any]]? = nil,
        inputValuePatches: [String: Any]? = nil,
        fieldOptions: [String: [InputOption]]? = nil,
        advance: Bool = false,
        dataContext: [String: Any]? = nil
    ) {
        self.fieldConfigPatches = fieldConfigPatches
        self.inputValuePatches = inputValuePatches
        self.fieldOptions = fieldOptions
        self.advance = advance
        self.dataContext = dataContext
    }

    /// The ONE decoder for a `dataContext` that crossed a bridge (or was built by a
    /// native host). Every wrapper bridge forwards `map["dataContext"]` here in one line, and the core
    /// `apply` runs every `dataContext` through it before writing the layer.
    ///
    /// - A non-map input → nil.
    /// - Keys are stringified.
    /// - A top-level `null` (`NSNull`, or a boxed `Optional<Any>.none`) is KEPT as `NSNull()`: that is
    ///   the removal marker. 🔴 The wrappers' `anyMap` / `asStringMap` helpers DROP null members, which
    ///   is why they must never be used for this field — "null removes a key" would silently vanish.
    /// - Nested bridged maps and lists are normalised recursively to `[String: Any]` / `[Any]`,
    ///   keeping nested nulls (a bridged nested map fails a direct `as? [String: Any]` at depth).
    /// - Values keep their JSON type: a Swift `Bool` becomes the `CFBoolean` a bridged `true` is, and
    ///   integers / doubles become `NSNumber`, so `true` renders `"true"` and `1` renders `"1"` whether
    ///   the host is native or bridged.
    public static func decodeDataContext(_ raw: Any?) -> [String: Any]? {
        guard let raw = unwrapOptional(raw) else { return nil }
        let pairs: [(String, Any)]
        if let m = raw as? [String: Any] {
            pairs = m.map { ($0.key, $0.value) }
        } else if let m = raw as? NSDictionary {
            pairs = m.compactMap { k, v in (k as? String ?? "\(k)", v) }
        } else if let m = raw as? [AnyHashable: Any] {
            pairs = m.map { ("\($0.key.base)", $0.value) }
        } else {
            return nil
        }
        var out: [String: Any] = [:]
        for (k, v) in pairs { out[k] = normaliseJSONValue(v) }
        return out
    }

    /// The minimum time a wrapper bridge must wait for the host's
    /// `onElementInteraction` answer. `refresh` has an 8 s SDK deadline, so a bridge that gave up at its
    /// default 5 s would cut every slow "Show more" short. Each bridge applies
    /// `max(configured, minimumBridgeTimeout(action:) ?? 0)` — one line, no per-bridge rule.
    public static func minimumBridgeTimeout(action: String) -> TimeInterval? {
        action == "refresh" ? InteractionCoordinator.refreshTimeout : nil
    }

    /// `Optional<Any>.none` boxed in an `Any` is not `nil` to Swift — unwrap it.
    private static func unwrapOptional(_ v: Any?) -> Any? {
        guard let v else { return nil }
        if let boxed = v as? AnyOptionalBox { return unwrapOptional(boxed.appdnaUnboxed) }
        return v
    }

    /// One JSON value, normalised to the shapes a bridged value has. A null anywhere → `NSNull()`.
    static func normaliseJSONValue(_ raw: Any) -> Any {
        guard let v = unwrapOptional(raw) else { return NSNull() }
        if v is NSNull { return NSNull() }
        if let s = v as? String { return s }
        // A bridged number or bool IS an NSNumber, and its CFBoolean-ness is the only thing that
        // tells `true` from `1`. A native Swift `Bool` / `Int` / `Double` bridges to exactly the same
        // shapes here (`NSNumber(value: true)` is the CFBoolean singleton), so a native host and a
        // bridged one land in the layer identically.
        if let n = v as? NSNumber { return n }
        if let m = v as? [String: Any] { return m.mapValues { normaliseJSONValue($0) } }
        if let m = v as? NSDictionary {
            var out: [String: Any] = [:]
            for (k, val) in m { out[k as? String ?? "\(k)"] = normaliseJSONValue(val) }
            return out
        }
        if let a = v as? [Any] { return a.map { normaliseJSONValue($0) } }
        if let a = v as? NSArray { return a.map { normaliseJSONValue($0) } }
        return v
    }
}

/// Lets `decodeDataContext` see through an `Optional` boxed inside an `Any`.
private protocol AnyOptionalBox { var appdnaUnboxed: Any? { get } }
extension Optional: AnyOptionalBox {
    fileprivate var appdnaUnboxed: Any? { self.map { $0 as Any } }
}

/// The merged result of applying an `ElementInteractionResult` to a step's live state.
public struct AppliedInteraction {
    /// The TAP-TIME snapshot with the patches merged in. Kept for compatibility;
    /// the renderers no longer write it back (that reverted every pick made during the call) — they
    /// apply `inputValuePatches` key by key onto the CURRENT values instead.
    public let inputValues: [String: Any]
    public let fieldConfigOverrides: [String: [String: Any]]
    /// Per-block replacement options the renderer layers at read time, like the config
    /// overrides beside it.
    public let fieldOptionsOverrides: [String: [InputOption]]
    public let advance: Bool
    /// `result.dataContext`, passed through unchanged.
    public let dataContext: [String: Any]?
    /// The raw `result.inputValuePatches`, passed through. The step scope applies
    /// exactly these, one `inputValues[k] = v` per key, onto its LIVE state.
    public let inputValuePatches: [String: Any]?

    public init(
        inputValues: [String: Any],
        fieldConfigOverrides: [String: [String: Any]],
        fieldOptionsOverrides: [String: [InputOption]],
        advance: Bool,
        dataContext: [String: Any]? = nil,
        inputValuePatches: [String: Any]? = nil
    ) {
        self.inputValues = inputValues
        self.fieldConfigOverrides = fieldConfigOverrides
        self.fieldOptionsOverrides = fieldOptionsOverrides
        self.advance = advance
        self.dataContext = dataContext
        self.inputValuePatches = inputValuePatches
    }
}

/// Pure application of an `ElementInteractionResult` to a step's live state. Merges
/// `inputValuePatches` over `inputValues` and exposes per-block `fieldConfigPatches` as overrides the renderer
/// layers at READ TIME (ContentBlock is immutable — the override layer keeps Android/iOS at parity). The caller
/// acts on `AppliedInteraction.advance`. Pure + unit-tested.
public func applyInteractionResult(_ result: ElementInteractionResult, inputValues: [String: Any]) -> AppliedInteraction {
    var iv = inputValues
    if let patches = result.inputValuePatches {
        for (k, v) in patches { iv[k] = v }
    }
    return AppliedInteraction(
        inputValues: iv,
        fieldConfigOverrides: result.fieldConfigPatches ?? [:],
        fieldOptionsOverrides: result.fieldOptions ?? [:],
        advance: result.advance,
        dataContext: result.dataContext,
        inputValuePatches: result.inputValuePatches
    )
}

// MARK: - Permission handling

/// Optional host override for an onboarding permission step. Returned from
/// `onPermissionRequest`. `.handledByHost` means the host already resolved the permission
/// (or wants to inject a result) — the SDK writes the result + emits analytics uniformly and
/// does NOT show the OS prompt. `.proceed` (or `nil`) lets the SDK run the native OS flow.
public enum PermissionHandling: Equatable {
    case proceed
    case handledByHost(granted: Bool)
}

// MARK: - Delegate protocol

/// Delegate for receiving onboarding flow lifecycle events.
public protocol AppDNAOnboardingDelegate: AnyObject {
    // Observe-only callbacks (unchanged)
    func onOnboardingStarted(flowId: String)
    func onOnboardingStepChanged(flowId: String, stepId: String, stepIndex: Int, totalSteps: Int)
    func onOnboardingCompleted(flowId: String, responses: [String: Any])
    func onOnboardingDismissed(flowId: String, atStep: Int)

    // Async hook called BEFORE advancing from a step.
    func onBeforeStepAdvance(
        flowId: String,
        fromStepId: String,
        stepIndex: Int,
        stepType: String,
        responses: [String: Any],
        stepData: [String: Any]?
    ) async -> StepAdvanceResult

    // Optional hook to modify step config before rendering.
    func onBeforeStepRender(
        flowId: String,
        stepId: String,
        stepIndex: Int,
        stepType: String,
        responses: [String: Any]
    ) async -> StepConfigOverride?

    // Async hook fired DURING render when an interactive element acts (calendar day tap,
    // otp digit, memory flip, dark-mode toggle, health connect…). Return a result to push backend state into
    // the live step. `blockId`/`action`/`value` identify the interaction; `inputValues` is the live snapshot.
    func onElementInteraction(
        flowId: String,
        stepId: String,
        blockId: String,
        action: String,
        value: String?,
        inputValues: [String: Any]
    ) async -> ElementInteractionResult?

    // Live validation of a text input whose author turned on "Check with your app" (`field_config.remote_validation`).
    // Called on the main actor after the field's debounce (or on return / focus lost), at most once in flight per
    // field: a newer value cancels the task of the older call and a late reply is discarded. Return `.valid` or
    // `.invalid`, each with an optional message shown under the field; `nil` means "no answer". The SDK waits up to
    // the field's timeout (5 s by default). With no answer the user can continue unless the author chose "block".
    func onValidateInput(
        flowId: String,
        stepId: String,
        fieldId: String,
        value: String
    ) async -> InputValidationResult?

    // Runtime permission hooks for onboarding permission steps.
    // Optional pre-hook — return `.handledByHost(granted:)` to short-circuit the OS prompt,
    // or `.proceed`/`nil` to let the SDK run the native flow.
    func onPermissionRequest(_ permissionType: String) async -> PermissionHandling?
    // Observe-only result callback after the permission is resolved (host, status, or prompt).
    func onPermissionResult(flowId: String, stepId: String, permissionType: String, granted: Bool)

    // a `sign_in` button ("I already have an account") was pressed. Return `true` when your app takes the
    // user to its own sign-in: the SDK closes the flow and does not call `onOnboardingDismissed`. Return `false` (the
    // default) and the SDK opens the in-flow sign-in step the button names, or else ends the flow as a dismiss.
    func onSignInRequested(flowId: String, stepId: String) async -> Bool
}

/// Default empty implementations so delegates can be partial.
public extension AppDNAOnboardingDelegate {
    func onOnboardingStarted(flowId: String) {}
    func onOnboardingStepChanged(flowId: String, stepId: String, stepIndex: Int, totalSteps: Int) {}
    func onOnboardingCompleted(flowId: String, responses: [String: Any]) {}
    func onOnboardingDismissed(flowId: String, atStep: Int) {}

    func onBeforeStepAdvance(
        flowId: String,
        fromStepId: String,
        stepIndex: Int,
        stepType: String,
        responses: [String: Any],
        stepData: [String: Any]?
    ) async -> StepAdvanceResult {
        return AuthAdvanceGuard.unhandled
    }

    func onBeforeStepRender(
        flowId: String,
        stepId: String,
        stepIndex: Int,
        stepType: String,
        responses: [String: Any]
    ) async -> StepConfigOverride? {
        return nil
    }

    func onElementInteraction(
        flowId: String,
        stepId: String,
        blockId: String,
        action: String,
        value: String?,
        inputValues: [String: Any]
    ) async -> ElementInteractionResult? {
        return nil
    }

    /// Default: the host does not validate. The step learns that from this body, so a field that asks to be
    /// checked behaves like a plain text input (no spinner, no wait) and a warning is logged once per field.
    func onValidateInput(
        flowId: String,
        stepId: String,
        fieldId: String,
        value: String
    ) async -> InputValidationResult? {
        RemoteValidationProbe.markNotImplemented()
        return nil
    }

    // Defaults: no host handling, observe-only result is a no-op.
    func onPermissionRequest(_ permissionType: String) async -> PermissionHandling? { nil }
    func onPermissionResult(flowId: String, stepId: String, permissionType: String, granted: Bool) {}

    /// Default: the app does not handle sign-in itself. The flow opens the button's in-flow sign-in step,
    /// or ends as a dismiss.
    func onSignInRequested(flowId: String, stepId: String) async -> Bool { false }
}
