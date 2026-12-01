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
        let backgroundColor: String?  // a pill's fill
        let action: String        // next | skip | link | go_to_step | dismiss | none
        let actionValue: String?
    }

    let placement: String         // top | nav_row | below_nav
    let progressHeight: CGFloat
    let backLabel: String?
    let backLabelColor: String?
    let backLabelSize: CGFloat
    let backDiscColor: String?
    let backDiscSize: CGFloat
    let accessory: Accessory?
    let logoURL: String?
    let logoHeight: CGFloat

    static let defaultProgressHeight: CGFloat = 4
    static let defaultBackLabelSize: CGFloat = 17
    static let defaultBackDiscSize: CGFloat = 40
    static let defaultAccessoryFontSize: CGFloat = 14
    static let defaultLogoHeight: CGFloat = 24
    static let defaultStepCounterText = "Step {current} of {total}"
    static let defaultPillBackground = "#F2F2F7"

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
              ["step_counter", "link", "pill", "skip"].contains(type) else { return nil }
        var text: String
        switch type {
        case "step_counter": text = nonBlank(raw.text) ?? defaultStepCounterText
        case "skip": text = nonBlank(raw.text) ?? "Skip"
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
        return Accessory(
            type: type, text: text, emphasis: emphasis,
            textColor: nonBlank(raw.text_color), emphasisColor: nonBlank(raw.emphasis_color),
            fontSize: positive(raw.font_size, defaultAccessoryFontSize),
            backgroundColor: type == "pill" ? (nonBlank(raw.background_color) ?? defaultPillBackground) : nil,
            action: action, actionValue: action == "none" ? nil : value
        )
    }

    static func resolve(settings: OnboardingSettings, step: OnboardingStep?, stepIndex: Int, totalSteps: Int) -> NavChrome {
        let placementRaw = settings.progress_placement
        let placement = (placementRaw == "nav_row" || placementRaw == "below_nav") ? placementRaw! : "top"
        let bbs = settings.back_button_style
        let disc = nonBlank(bbs?.background_color)
        let logo = nonBlank(settings.nav_logo_url)
        return NavChrome(
            placement: placement,
            progressHeight: positive(settings.progress_height, defaultProgressHeight),
            backLabel: nonBlank(bbs?.label)?.trimmingCharacters(in: .whitespacesAndNewlines),
            backLabelColor: nonBlank(bbs?.label_color),
            backLabelSize: positive(bbs?.label_size, defaultBackLabelSize),
            backDiscColor: disc,
            backDiscSize: positive(bbs?.background_size, defaultBackDiscSize),
            accessory: resolveAccessory(step?.nav_accessory ?? settings.nav_accessory, stepIndex: stepIndex, totalSteps: totalSteps),
            logoURL: logo,
            logoHeight: positive(settings.nav_logo_height, defaultLogoHeight)
        )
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
            acc = "\(a.type):\(a.text)\(a.emphasis.map { "+\($0)" } ?? "")@\(fmt(a.fontSize))\(a.backgroundColor.map { "#bg=\($0)" } ?? "")>\(a.action)\(a.actionValue.map { "=\($0)" } ?? "")"
        } else {
            acc = "-"
        }
        let logo = logoURL.map { "\($0)@\(fmt(logoHeight))" } ?? "-"
        return [placement, fmt(progressHeight), back, acc, logo].joined(separator: "|")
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
            NavGlyph(glyph: glyph, color: color, size: size)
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
