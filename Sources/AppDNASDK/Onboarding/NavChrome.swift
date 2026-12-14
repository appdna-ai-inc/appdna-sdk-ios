import SwiftUI

/**
 flows10 — THE ONBOARDING HOST'S TOP CHROME, resolved once: where the progress bar sits, how thick it is, the
 back control's label and disc, the nav row's trailing accessory and its centred logo.

 Every key is optional and its absence resolves to the chrome that shipped before it existed (the bar above the
 nav row at 4pt, a bare glyph, nothing else), so no published flow moves. Mirrors Android `NavChrome`
 (OnboardingActivity.kt) and the console's `resolveNavChrome` (src/lib/onboarding/nav-chrome.ts); the shared
 fixture `dto_parsing/onboarding_nav_chrome` holds the three to one answer.
 */
struct NavChrome: Equatable {
    struct Accessory: Equatable {
        let type: String          // step_counter | link | pill | skip
        let text: String          // {current} / {total} substituted
        let emphasis: String?
        let textColor: String?
        let emphasisColor: String?
        let fontSize: CGFloat
        let backgroundColor: String?  // a pill's fill, or an icon button's disc
        var borderColor: String? = nil // an icon button's ring
        var buttonSize: CGFloat? = nil  // an icon button's authored circle diameter (16–64); nil = defaultIconButtonSize
        var borderWidth: CGFloat? = nil // an icon button's authored ring weight (0.5–6); nil = defaultIconRingWidth
        let action: String        // next | skip | link | go_to_step | dismiss | none
        let actionValue: String?
    }

    let placement: String         // top | nav_row | below_nav
    let progressHeight: CGFloat
    let backLabel: String?
    let backLabelColor: String?
    let backLabelSize: CGFloat
    /// The back glyph's authored colour (a step's own over the flow's); nil = the host's ink for the step.
    var backIconColor: String? = nil
    /// The back control is drawn on a step with nothing to go back to, and closes the flow there.
    var backOnFirst: Bool = false
    let backDiscColor: String?
    let backDiscSize: CGFloat
    /// The back arrow's / chevron's line thickness (`icon_stroke_width`); nil draws it as before.
    var backStroke: CGFloat? = nil
    /// The back arrow's / chevron's width (`icon_width`); nil draws it as wide as it is high.
    var backWidth: CGFloat? = nil
    let accessory: Accessory?
    let logoURL: String?
    let logoHeight: CGFloat
    /// a title centred in the nav row (it takes the logo's place when both are set).
    var title: Title? = nil
    /// the step's own fill of the continuous bar (0–1, `progress_override`), over (index + 1) / total.
    var progressFraction: CGFloat? = nil
    /// the lighter strip inside the continuous bar's fill; nil = none.
    var progressHighlight: Highlight? = nil
    /// The bar's distance from the screen's left and right edge (`progress_inset_left` / `_right`); nil = the rule's own places.
    var progressEnds: ProgressEnds? = nil
    struct ProgressEnds: Equatable { let left: CGFloat; let right: CGFloat }

    /// `height` tall, `top` below the fill's top edge, starting and ending `side` inside the fill (all in points).
    struct Highlight: Equatable {
        let color: String
        let height: CGFloat
        let top: CGFloat
        let side: CGFloat
    }

    struct Title: Equatable {
        let text: String
        let color: String?
        let fontSize: CGFloat
        let fontWeight: String
    }

    static let defaultProgressHeight: CGFloat = 4
    static let defaultBackLabelSize: CGFloat = 17
    static let defaultBackDiscSize: CGFloat = 40
    static let defaultAccessoryFontSize: CGFloat = 14
    static let defaultLogoHeight: CGFloat = 24
    static let defaultStepCounterText = "Step {current} of {total}"
    static let defaultPillBackground = "#F2F2F7"
    static let defaultIconGlyph = "⋯"
    static let defaultIconSize: CGFloat = 18
    /// an `icon` button's circle and ring when none is authored (what the host always drew).
    static let defaultIconButtonSize: CGFloat = 32
    static let defaultIconRingWidth: CGFloat = 1.5
    static let defaultTitleSize: CGFloat = 17
    static let defaultTitleWeight = "semibold"

    private static func nonBlank(_ s: String?) -> String? {
        guard let s, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return s
    }
    private static func positive(_ v: CGFloat?, _ fallback: CGFloat) -> CGFloat {
        guard let v, v.isFinite, v > 0 else { return fallback }
        return v
    }

    static func resolveAccessory(_ raw: NavAccessory?, stepIndex: Int, totalSteps: Int) -> Accessory? {
        guard let raw, let type = nonBlank(raw.type),
              ["step_counter", "link", "pill", "skip", "icon"].contains(type) else { return nil }
        var text: String
        switch type {
        case "step_counter": text = nonBlank(raw.text) ?? defaultStepCounterText
        case "skip": text = nonBlank(raw.text) ?? "Skip"
        case "icon": text = nonBlank(raw.text) ?? defaultIconGlyph
        default: text = raw.text ?? ""
        }
        text = text.replacingOccurrences(of: "{current}", with: String(stepIndex + 1))
            .replacingOccurrences(of: "{total}", with: String(max(totalSteps, 1)))
        let emphasis = type == "link" ? nonBlank(raw.emphasis_text) : nil
        let blankText = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if type == "link" && blankText && emphasis == nil { return nil }
        if type == "pill" && blankText { return nil }
        var action: String
        if type == "step_counter" {
            action = "none"
        } else if let a = nonBlank(raw.action), ["next", "skip", "link", "go_to_step", "dismiss"].contains(a) {
            action = a
        } else {
            action = type == "skip" ? "skip" : "none"
        }
        let value = nonBlank(raw.action_value)
        // An action that needs a target and has none does nothing, rather than guessing one.
        if (action == "link" || action == "go_to_step") && value == nil { action = "none" }
        // A JSON number only (a string decodes to nil), clamped; icon buttons only.
        let box = type == "icon" ? raw.button_size.map { min(64, max(16, $0)) } : nil
        let ring = type == "icon" ? raw.border_width.map { min(6, max(0.5, $0)) } : nil
        return Accessory(
            type: type, text: text, emphasis: emphasis,
            textColor: nonBlank(raw.text_color), emphasisColor: nonBlank(raw.emphasis_color),
            fontSize: positive(raw.font_size, type == "icon" ? defaultIconSize : defaultAccessoryFontSize),
            backgroundColor: type == "pill" ? (nonBlank(raw.background_color) ?? defaultPillBackground)
                : type == "icon" ? nonBlank(raw.background_color) : nil,
            borderColor: type == "icon" ? nonBlank(raw.border_color) : nil,
            buttonSize: box, borderWidth: ring,
            action: action, actionValue: action == "none" ? nil : value
        )
    }

    /// The authored ends of the bar: each 0 to 160 (anything else is unset), one alone counting for both sides.
    static func resolveEnds(_ settings: OnboardingSettings) -> ProgressEnds? {
        func side(_ v: CGFloat?) -> CGFloat? { v.flatMap { $0.isFinite && $0 >= 0 && $0 <= 160 ? $0 : nil } }
        let l = side(settings.progress_inset_left), r = side(settings.progress_inset_right)
        guard let left = l ?? r, let right = r ?? l else { return nil }
        return ProgressEnds(left: left, right: right)
    }

    static func resolve(settings: OnboardingSettings, step: OnboardingStep?, stepIndex: Int, totalSteps: Int) -> NavChrome {
        let placementRaw = settings.progress_placement
        let placement = (placementRaw == "nav_row" || placementRaw == "below_nav") ? placementRaw! : "top"
        // A step's own `back_button_style` overrides the flow's key by key.
        let own = step?.back_button_style
        let flowBbs = settings.back_button_style
        let bbs = BackButtonStyle(
            icon_size: own?.icon_size ?? flowBbs?.icon_size, icon_color: own?.icon_color ?? flowBbs?.icon_color,
            position: own?.position ?? flowBbs?.position, icon: own?.icon ?? flowBbs?.icon,
            close_on_first: own?.close_on_first ?? flowBbs?.close_on_first, label: own?.label ?? flowBbs?.label,
            label_color: own?.label_color ?? flowBbs?.label_color, label_size: own?.label_size ?? flowBbs?.label_size,
            background_color: own?.background_color ?? flowBbs?.background_color,
            background_size: own?.background_size ?? flowBbs?.background_size,
            show_on_first: own?.show_on_first ?? flowBbs?.show_on_first,
            icon_stroke_width: own?.icon_stroke_width ?? flowBbs?.icon_stroke_width,
            icon_width: own?.icon_width ?? flowBbs?.icon_width
        )
        let disc = nonBlank(bbs.background_color)
        let logo = step?.hide_nav_logo == true ? nil : nonBlank(settings.nav_logo_url)
        return NavChrome(
            placement: placement,
            progressHeight: positive(settings.progress_height, defaultProgressHeight),
            backLabel: nonBlank(bbs.label)?.trimmingCharacters(in: .whitespacesAndNewlines),
            backLabelColor: nonBlank(bbs.label_color),
            backLabelSize: positive(bbs.label_size, defaultBackLabelSize),
            backIconColor: nonBlank(bbs.icon_color),
            backOnFirst: bbs.show_on_first == true,
            backDiscColor: disc,
            backDiscSize: positive(bbs.background_size, defaultBackDiscSize),
            backStroke: NavBackGlyph.stroke(bbs.icon_stroke_width),
            backWidth: NavBackGlyph.width(bbs.icon_width),
            accessory: resolveAccessory(step?.nav_accessory ?? settings.nav_accessory, stepIndex: stepIndex, totalSteps: totalSteps),
            logoURL: logo,
            logoHeight: positive(settings.nav_logo_height, defaultLogoHeight),
            title: resolveTitle(step?.nav_title ?? settings.nav_title, stepIndex: stepIndex, totalSteps: totalSteps),
            progressFraction: resolveProgressOverride(step?.progress_override),
            progressHighlight: resolveHighlight(settings, barHeight: positive(settings.progress_height, defaultProgressHeight)),
            progressEnds: resolveEnds(settings)
        )
    }

    /// Unset or out-of-range sizes take the default (a quarter and a fifth of the bar); the strip never leaves the bar.
    static func resolveHighlight(_ settings: OnboardingSettings, barHeight: CGFloat) -> Highlight? {
        guard let color = nonBlank(settings.progress_highlight_color) else { return nil }
        let height: CGFloat = min(positive(settings.progress_highlight_height, barHeight / 4), barHeight)
        var top: CGFloat = barHeight / 5
        if let t = settings.progress_highlight_top, t.isFinite, t >= 0 { top = t }
        return Highlight(color: color, height: height, top: min(top, barHeight - height), side: barHeight / 2)
    }

    /// a step's `progress_override`: a finite number clamped to 0–1; nil (absent or not a number) = no override.
    static func resolveProgressOverride(_ raw: Double?) -> CGFloat? {
        guard let raw, raw.isFinite else { return nil }
        return CGFloat(min(1, max(0, raw)))
    }

    /// 400 and below → regular, 500 → medium, 600 → semibold, 700 and above → bold.
    static func titleWeight(ofNumber n: Int) -> String {
        if n >= 700 { return "bold" }
        if n >= 600 { return "semibold" }
        if n >= 500 { return "medium" }
        return "regular"
    }

    /// a blank text draws no title, so a step can hide the flow's with `{ "text": "" }`.
    static func resolveTitle(_ raw: NavTitle?, stepIndex: Int, totalSteps: Int) -> Title? {
        guard let raw, let text = nonBlank(raw.text) else { return nil }
        let weight = nonBlank(raw.font_weight).flatMap { w -> String? in
            if let n = Int(w) { return titleWeight(ofNumber: n) }
            return ["regular", "medium", "semibold", "bold"].contains(w) ? w : nil
        }
        return Title(
            text: text.replacingOccurrences(of: "{current}", with: String(stepIndex + 1))
                .replacingOccurrences(of: "{total}", with: String(max(totalSteps, 1))),
            color: nonBlank(raw.color),
            fontSize: positive(raw.font_size, defaultTitleSize),
            fontWeight: weight ?? defaultTitleWeight
        )
    }

    private func highlightSummary(_ fmt: (CGFloat) -> String) -> String {
        let strip: String = progressHighlight.map { "|hl=\($0.color)@\(fmt($0.height))/\(fmt($0.top))/\(fmt($0.side))" } ?? ""
        let ends: String = progressEnds.map { "|ends=\(fmt($0.left))/\(fmt($0.right))" } ?? ""
        return strip + ends
    }

    /// The one-line summary the shared fixture compares across the three renderers.
    var summary: String {
        func fmt(_ n: CGFloat) -> String {
            let d = Double(n)
            if d.rounded() == d { return String(Int(d)) }
            return String((d * 100).rounded() / 100)
        }
        let back = "\(backLabel.map { "\($0)@\(fmt(backLabelSize))" } ?? "-")/\(backDiscColor.map { "\($0)@\(fmt(backDiscSize))" } ?? "-")"
        let acc: String
        if let a = accessory {
            acc = "\(a.type):\(a.text)\(a.emphasis.map { "+\($0)" } ?? "")@\(fmt(a.fontSize))\(a.backgroundColor.map { "#bg=\($0)" } ?? "")\(a.borderColor.map { "#ring=\($0)" } ?? "")\(a.buttonSize.map { "#box=\(fmt($0))" } ?? "")\(a.borderWidth.map { "#rw=\(fmt($0))" } ?? "")>\(a.action)\(a.actionValue.map { "=\($0)" } ?? "")"
        } else {
            acc = "-"
        }
        let logo = logoURL.map { "\($0)@\(fmt(logoHeight))" } ?? "-"
        let t = title.map { "\($0.text)@\(fmt($0.fontSize))/\($0.fontWeight)\($0.color.map { "/c=\($0)" } ?? "")" } ?? "-"
        return [placement, fmt(progressHeight), back, acc, logo, t, "ink:\(backIconColor ?? "-"),\(backLabelColor ?? "-")"].joined(separator: "|") + (backOnFirst ? "|first" : "")
            + (progressFraction.map { "|progress=\(fmt($0))" } ?? "") + highlightSummary(fmt)
    }
}

// MARK: - Views

/// The back control's face: the glyph (optionally inside a filled disc) and an optional label beside it.
struct NavBackFace: View {
    let chrome: NavChrome
    let glyph: String?
    let color: Color
    let size: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            if let disc = chrome.backDiscColor {
                ZStack {
                    Circle().fill(Color(hex: disc))
                    glyphView
                }
                .frame(width: chrome.backDiscSize, height: chrome.backDiscSize)
            } else {
                glyphView
            }
            if let label = chrome.backLabel {
                Text(label)
                    .font(.system(size: chrome.backLabelSize))
                    .foregroundColor(chrome.backLabelColor.map { Color(hex: $0) } ?? color)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .frame(minWidth: 44, minHeight: 44)
    }

    @ViewBuilder private var glyphView: some View {
        if let glyph, !glyph.isEmpty {
            NavGlyph(glyph: glyph, color: color, size: size, stroke: chrome.backStroke, width: chrome.backWidth)
        } else if chrome.backStroke != nil || chrome.backWidth != nil {
            NavBackChevron(size: size, color: color, stroke: chrome.backStroke, width: chrome.backWidth)
        } else {
            Image(systemName: "chevron.left")
                .font(.system(size: size, weight: .semibold))
                .foregroundColor(color)
        }
    }
}

/// The nav row's trailing accessory. `plainInk` is the unstyled text colour on this step's backdrop; `accent` is
/// the brand / progress colour an emphasised run and Skip default to.
struct NavAccessoryView: View {
    let accessory: NavChrome.Accessory
    let plainInk: Color
    let accent: Color

    var body: some View {
        Group {
            switch accessory.type {
            case "pill":
                Text(accessory.text)
                    .font(.system(size: accessory.fontSize, weight: .medium))
                    .foregroundColor(accessory.textColor.map { Color(hex: $0) } ?? Color(hex: "#111827"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color(hex: accessory.backgroundColor ?? NavChrome.defaultPillBackground)))
            case "icon":
                Text(accessory.text)
                    .font(.system(size: accessory.fontSize, weight: .semibold))
                    .foregroundColor(accessory.textColor.map { Color(hex: $0) } ?? plainInk)
                    .frame(width: accessory.buttonSize ?? NavChrome.defaultIconButtonSize,
                           height: accessory.buttonSize ?? NavChrome.defaultIconButtonSize)
                    .background(Circle().fill(accessory.backgroundColor.map { Color(hex: $0) } ?? Color.clear))
                    .overlay(Circle().stroke(accessory.borderColor.map { Color(hex: $0) } ?? Color.clear,
                                             lineWidth: accessory.borderWidth ?? NavChrome.defaultIconRingWidth))
            case "skip":
                Text(accessory.text)
                    .font(.system(size: accessory.fontSize, weight: .medium))
                    .foregroundColor(accessory.textColor.map { Color(hex: $0) } ?? accent)
            default:
                linkText
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.trailing, 8)
    }

    private var linkText: Text {
        let plain = Text(accessory.text)
            .font(.system(size: accessory.fontSize))
            .foregroundColor(accessory.textColor.map { Color(hex: $0) } ?? plainInk)
        guard let emphasis = accessory.emphasis else { return plain }
        let run = Text((accessory.text.isEmpty ? "" : " ") + emphasis)
            .font(.system(size: accessory.fontSize, weight: .semibold))
            .foregroundColor(accessory.emphasisColor.map { Color(hex: $0) } ?? accent)
        return plain + run
    }
}

/// The logo centred in the nav row.
struct NavLogoView: View {
    let url: String
    let height: CGFloat

    var body: some View {
        BundledAsyncImage(url: URL(string: url)) { img in
            img.resizable().scaledToFit()
        } placeholder: {
            Color.clear
        }
        .frame(maxWidth: 160)
        .frame(height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// the title centred in the nav row.
struct NavTitleView: View {
    let title: NavChrome.Title
    let fallbackColor: Color

    var body: some View {
        // Resolved as a step's own text is (`{{responses.name | friend}}`, the fallback after `|` when unanswered).
        Text(title.text.interpolated())
            .font(.system(size: title.fontSize, weight: weight))
            .foregroundColor(title.color.map { Color(hex: $0) } ?? fallbackColor)
            .lineLimit(1)
            .frame(maxWidth: 240)
            .allowsHitTesting(false)
    }

    private var weight: Font.Weight {
        switch title.fontWeight {
        case "regular": return .regular
        case "medium": return .medium
        case "bold": return .bold
        default: return .semibold
        }
    }
}

// MARK: - Step presentation (swipe pager, page sheet, header band)

/**
 HOW THE HOST PRESENTS A STEP beyond its content. Twin of Android `StepPresentation` and the
 console's `resolveStepPresentation` (src/lib/onboarding/step-presentation.ts); shared fixture
 `dto_parsing/onboarding_step_presentation`. Every key unset presents the step as it shipped.
 */
struct StepPresentation: Equatable {
    struct Sheet: Equatable {
        let backdropColor: String
        let topInset: CGFloat
        let cornerRadius: CGFloat
        let peek: Bool
        let peekColor: String?
    }
    struct Band: Equatable {
        let color: String
        let bottomPadding: CGFloat
    }

    let swipeAdvances: Bool
    let pageSheet: Sheet?
    let headerBand: Band?
    /// `content_on_nav_row`: the step's content starts at the top of the chrome rows, which are drawn over it.
    var contentOnNavRow: Bool = false
    /// a hairline at the foot of the chrome column (a step's own `nav_divider`, else the flow's).
    var navDivider: NavLine? = nil

    /// the bottom zone floats over the scrolling content (which runs on under it), and the fade behind it.
    var bottomZoneFloats: Bool = false
    /// The centre zone is centred in the space between the top zone and the bottom zone (unset: 32 under the top zone).
    var centerZoneFill: Bool = false
    /// The step's background picture is pinned to the top at the screen's width (`background.image_pin_top`).
    var picturePinnedTop: Bool = false
    var bottomZoneFade: Fade? = nil

    struct Fade: Equatable {
        let color: String
        let height: CGFloat
    }
    static let defaultFadeHeight: CGFloat = 48

    /// the bottom zone's top edge (a step's own `bottom_zone_edge`, else the flow's): nil draws nothing. `line` runs along
    /// the edge, `shade` above it and `fill` from the edge down; the first block sits `topPadding` below.
    var bottomZoneEdge: ZoneEdge? = nil

    struct ZoneEdge: Equatable {
        let line: NavLine?
        let shade: Fade?
        let fill: String?
        let topPadding: CGFloat
    }
    static let defaultShadeHeight: CGFloat = 96
    static let defaultEdgePadding: CGFloat = 12

    private static func inRange(_ v: CGFloat?, _ range: ClosedRange<CGFloat>, _ fallback: CGFloat) -> CGFloat {
        guard let v, v.isFinite, range.contains(v) else { return fallback }
        return v
    }

    /// Any one of the three colours turns the edge on; `hidden` or no colour draws nothing and adds no gap.
    static func zoneEdge(settings: OnboardingSettings, step: OnboardingStep?) -> ZoneEdge? {
        guard let e = step?.bottom_zone_edge ?? settings.bottom_zone_edge, e.hidden != true else { return nil }
        let thickness: CGFloat = inRange(e.line_thickness, dividerThicknessRange, defaultDividerThickness)
        let shadeHeight: CGFloat = inRange(e.shade_height, 1...200, defaultShadeHeight)
        let line: NavLine? = nonBlank(e.line_color).map { NavLine(color: $0, thickness: thickness) }
        let shade: Fade? = nonBlank(e.shade_color).map { Fade(color: $0, height: shadeHeight) }
        let fill: String? = nonBlank(e.fill_color)
        if line == nil, shade == nil, fill == nil { return nil }
        return ZoneEdge(line: line, shade: shade, fill: fill, topPadding: inRange(e.top_padding, 0...80, defaultEdgePadding))
    }
    static let maxFadeHeight: CGFloat = 300

    /// a step's floating bottom zone and its fade (the fade only when the zone floats).
    static func bottomZone(step: OnboardingStep?) -> (floats: Bool, fade: Fade?) {
        let floats = step?.bottom_zone_floats == true
        guard floats, let color = nonBlank(step?.bottom_zone_fade?.color) else { return (floats, nil) }
        let h = step?.bottom_zone_fade?.height
        let height: CGFloat = {
            guard let h, h.isFinite, h >= 0, h <= maxFadeHeight else { return defaultFadeHeight }
            return h
        }()
        return (true, Fade(color: color, height: height))
    }

    struct NavLine: Equatable {
        let color: String
        let thickness: CGFloat
    }
    static let defaultDividerThickness: CGFloat = 1
    static let dividerThicknessRange: ClosedRange<CGFloat> = 0.25...8

    static let defaultBackdrop = "#F2F2F7"
    static let defaultTopInset: CGFloat = 12
    static let defaultCornerRadius: CGFloat = 12
    static let defaultBandPadding: CGFloat = 12
    /// A swipe must travel this far, mostly sideways, to count.
    static let swipeMinDistance: CGFloat = 60
    static let swipeDominance: CGFloat = 1.5

    private static func nonBlank(_ s: String?) -> String? {
        guard let s, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return s
    }
    private static func nonNegative(_ v: CGFloat?, _ fallback: CGFloat) -> CGFloat {
        guard let v, v.isFinite, v >= 0 else { return fallback }
        return v
    }

    static func resolve(settings: OnboardingSettings, step: OnboardingStep?) -> StepPresentation {
        let sheet = step?.page_sheet
        let band = step?.header_band ?? settings.header_band
        let bandColor = band?.hidden == true ? nil : nonBlank(band?.color)
        let zone = bottomZone(step: step)
        let divider = step?.nav_divider ?? settings.nav_divider
        let dividerColor = divider?.hidden == true ? nil : nonBlank(divider?.color)
        let dividerThickness: CGFloat = {
            guard let t = divider?.thickness, t.isFinite, dividerThicknessRange.contains(t) else { return defaultDividerThickness }
            return t
        }()
        return StepPresentation(
            swipeAdvances: step?.swipe_advances == true,
            pageSheet: sheet.map {
                Sheet(
                    backdropColor: nonBlank($0.backdrop_color) ?? defaultBackdrop,
                    topInset: nonNegative($0.top_inset, defaultTopInset),
                    cornerRadius: nonNegative($0.corner_radius, defaultCornerRadius),
                    peek: $0.peek != false,
                    peekColor: nonBlank($0.peek_color)
                )
            },
            headerBand: bandColor.map { Band(color: $0, bottomPadding: nonNegative(band?.bottom_padding, defaultBandPadding)) },
            contentOnNavRow: step?.content_on_nav_row == true,
            navDivider: dividerColor.map { NavLine(color: $0, thickness: dividerThickness) },
            bottomZoneFloats: zone.floats,
            centerZoneFill: step?.center_zone_fill == true,
            picturePinnedTop: step?.config.background?.type == "image" && step?.config.background?.image_pin_top == true,
            bottomZoneFade: zone.fade,
            bottomZoneEdge: zoneEdge(settings: settings, step: step)
        )
    }

    /// What a finished drag does on a swipe step: `next` (leading edge), `back` (trailing edge, when there is a step
    /// to go back to), else nil. Mostly-vertical and short drags never count.
    static func swipeDecision(dx: CGFloat, dy: CGFloat, swipeAdvances: Bool, canGoBack: Bool) -> String? {
        guard swipeAdvances else { return nil }
        guard abs(dx) >= swipeMinDistance, abs(dx) >= swipeDominance * abs(dy) else { return nil }
        if dx < 0 { return "next" }
        return canGoBack ? "back" : nil
    }

    var summary: String {
        func fmt(_ n: CGFloat) -> String { Double(n).rounded() == Double(n) ? String(Int(n)) : String(Double(n)) }
        let s = pageSheet.map { "\($0.backdropColor)@\(fmt($0.topInset))/r\(fmt($0.cornerRadius))/peek:\($0.peek ? ($0.peekColor ?? "default") : "off")" } ?? "-"
        let b = headerBand.map { "\($0.color)@\(fmt($0.bottomPadding))" } ?? "-"
        let d = navDivider.map { "|navdiv:\($0.color)@\(fmt($0.thickness))" } ?? ""
        let fl = bottomZoneFloats ? "|float" + (bottomZoneFade.map { ":\($0.color)@\(fmt($0.height))" } ?? "") : ""
        let e: String = bottomZoneEdge.map { z in
            let line = z.line.map { "\($0.color)@\(fmt($0.thickness))" } ?? "-"
            let shade = z.shade.map { "\($0.color)@\(fmt($0.height))" } ?? "-"
            return "|edge:\(line)/\(shade)/\(z.fill ?? "-")/pad:\(fmt(z.topPadding))"
        } ?? ""
        let centre: String = (centerZoneFill ? "|centerfill" : "") + (picturePinnedTop ? "|pictop" : "")
        return "swipe:\(swipeAdvances ? 1 : 0)|sheet:\(s)|band:\(b)\(contentOnNavRow ? "|onnav" : "")\(d)\(fl)\(e)\(centre)"
    }
}

// The page sheet's card uses `TopRoundedRectangle` (Core/SurfacePresentation.swift).

/**
 the host's step background, as shipped (full-bleed) or, for a page-sheet step, on a card with rounded top
 corners `topInset` below the top safe area over the backdrop colour, with an optional narrower card peeking above.
 */
struct PageSheetFrame<Background: View>: ViewModifier {
    let sheet: StepPresentation.Sheet?
    let background: Background

    func body(content: Content) -> some View {
        if let sheet {
            content
                .background(
                    background
                        .clipShape(TopRoundedRectangle(radius: sheet.cornerRadius))
                        .ignoresSafeArea(edges: .bottom)
                        .allowsHitTesting(false)
                )
                .padding(.top, sheet.topInset)
                .background(
                    ZStack(alignment: .top) {
                        Color(hex: sheet.backdropColor).ignoresSafeArea()
                        if sheet.peek {
                            RoundedRectangle(cornerRadius: sheet.cornerRadius)
                                .fill(sheet.peekColor.map { Color(hex: $0) } ?? Color.white.opacity(0.35))
                                .frame(height: 24)
                                .padding(.horizontal, 16)
                                .padding(.top, max(sheet.topInset - 8, 0))
                        }
                    }
                    .allowsHitTesting(false)
                )
        } else {
            content
                .background(
                    background
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                )
        }
    }
}

/// A page indicator dot's width: the active one `active_dot_width` (else `dot_size`), every other one
/// `inactive_dot_width` (else `dot_size`). A non-positive width is unset. Twin of Android `PageDotWidth` and the
/// console's `pageDotWidth`; shared fixture `dto_parsing/page_indicator_widths`.
enum PageDotWidth {
    static func width(isActive: Bool, dotSize: CGFloat, activeWidth: CGFloat?, inactiveWidth: CGFloat?) -> CGFloat {
        let w = isActive ? activeWidth : inactiveWidth
        guard let w, w.isFinite, w > 0 else { return dotSize }
        return w
    }
}

/// Where the chrome rows end, in global space.
struct HeaderBandBottomKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/**
 The header band, painted in the full-bleed background layer: from that layer's top edge (the screen's, behind the
 status bar) down to `bottom`, the global y where the chrome rows end. Read against the layer's own global top, so a
 host that does not start at the screen's top still gets a band that ends exactly under the chrome.
 */
struct HeaderBandFill: View {
    let color: Color
    let bottom: CGFloat

    var body: some View {
        GeometryReader { g in
            color
                .frame(width: g.size.width, height: max(0, bottom - g.frame(in: .global).minY))
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .allowsHitTesting(false)
    }
}

/// the height of the onboarding host's chrome rows, so a `content_on_nav_row` step can start its content under them.
struct NavChromeHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
