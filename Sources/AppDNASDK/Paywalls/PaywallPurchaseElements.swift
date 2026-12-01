import SwiftUI

/// Three paywall elements that sit around the purchase: the consent checkbox that gates the CTA, the CTA's second
/// line, and the timeline's icon-disc look. The decisions live here so the renderer's arms and the shared fixture
/// `dto_parsing/paywall_purchase_elements` read one rule. Mirrors Android `PaywallPurchaseElements.kt` and the console
/// preview.
///
/// Absent keys draw exactly what was drawn before: no checkbox, a one-line CTA, the small dot timeline.
enum PaywallPurchaseElements {
    static let defaultConsentFontSize: CGFloat = 13
    static let defaultSubtitleFontSize: CGFloat = 12
    static let defaultDiscSize: CGFloat = 32
    static let defaultConnectorWidth: CGFloat = 4

    private static func nonBlank(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    /// The consent line, or nil for no checkbox.
    static func consentText(_ d: PaywallSectionData?) -> String? { nonBlank(d?.consentText) }

    /// Whether the CTA can be tapped: nothing in flight, a plan to buy, and the consent ticked when there is one.
    static func ctaEnabled(isPurchasing: Bool, hasPlan: Bool, consentRequired: Bool, consentGiven: Bool) -> Bool {
        !isPurchasing && hasPlan && (!consentRequired || consentGiven)
    }

    /// The CTA's second line, or nil for a one-line button.
    static func ctaSubtitle(_ d: PaywallSectionData?) -> String? { nonBlank(d?.ctaSubtitle) }

    static func ctaSubtitleFontSize(_ d: PaywallSectionData?) -> CGFloat {
        min(max(d?.ctaSubtitleFontSize ?? defaultSubtitleFontSize, 8), 24)
    }

    static func consentFontSize(_ d: PaywallSectionData?) -> CGFloat {
        min(max(d?.consentFontSize ?? defaultConsentFontSize, 9), 20)
    }

    // MARK: timeline

    static func isIconDisc(_ d: PaywallSectionData?) -> Bool {
        d?.markerStyle?.trimmingCharacters(in: .whitespaces).lowercased() == "icon_disc"
    }

    static func discSize(_ d: PaywallSectionData?) -> CGFloat { min(max(d?.discSize ?? defaultDiscSize, 16), 72) }

    static func connectorWidth(_ d: PaywallSectionData?) -> CGFloat {
        min(max(d?.connectorWidth ?? defaultConnectorWidth, 1), 16)
    }

    /// The solid connector colour: `line_color`, else the console's `connector_color`; nil = the page's ink.
    static func connectorHex(_ d: PaywallSectionData?) -> String? { nonBlank(d?.lineColor) ?? nonBlank(d?.connectorColor) }

    /// The connector's gradient stops (colour, 0…1), top to bottom, when two or more are coloured; else nil.
    static func connectorStops(_ d: PaywallSectionData?) -> [(String, Double)]? {
        let stops = (d?.connectorGradient?.stops ?? []).compactMap { s -> (String, Double)? in
            guard let c = nonBlank(s.color) else { return nil }
            return (c, min(max((s.position ?? 0) / 100.0, 0), 1))
        }
        return stops.count >= 2 ? stops : nil
    }

    /// The status colour both timeline looks use.
    static func statusHex(_ status: String?, _ d: PaywallSectionData?) -> String {
        switch status {
        case "completed": return d?.completedColor ?? "#22C55E"
        case "current": return d?.currentColor ?? (AppDNA.brandAccentHex ?? "#6366F1")
        default: return d?.upcomingColor ?? "#666666"
        }
    }

    /// A disc's fill: the item's `icon_bg_color`, else its `color`, else its status colour.
    static func discFillHex(_ item: PaywallGenericItem, _ d: PaywallSectionData?) -> String {
        nonBlank(item.icon_bg_color) ?? nonBlank(item.color) ?? statusHex(item.status, d)
    }

    /// The glyph's colour on the disc (default white).
    static func discIconHex(_ item: PaywallGenericItem) -> String { nonBlank(item.icon_color) ?? "#FFFFFF" }
}

/// The checkbox row above the CTA. The box toggles; with no link in the text the whole row toggles, with a link the
/// link opens and only the box toggles (a tap on the words must not do two things).
struct PaywallConsentRow: View {
    let text: String
    @Binding var checked: Bool
    let data: PaywallSectionData?
    let accentHex: String
    let pageBackgroundHex: String?

    private var hasLink: Bool { text.range(of: #"\[[^\]]+\]\([^)]+\)"#, options: .regularExpression) != nil }

    var body: some View {
        let ink = data?.consentTextColor.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex)
        let boxHex = data?.consentCheckboxColor ?? accentHex
        let size = PaywallPurchaseElements.consentFontSize(data)
        HStack(alignment: .top, spacing: 10) {
            Button { checked.toggle() } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(checked ? Color(hex: boxHex) : Color.clear)
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(checked ? Color(hex: boxHex) : ink.opacity(0.5), lineWidth: 1.5)
                    if checked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(PaywallTextDefaults.readable(on: boxHex))
                    }
                }
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(text.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)))
            .accessibilityAddTraits(checked ? [.isSelected] : [])

            Text(legalMarkdownLinks(text, linkColor: Color(hex: data?.consentLinkColor ?? accentHex)))
                .font(.system(size: size))
                .foregroundColor(ink)
                .tint(Color(hex: data?.consentLinkColor ?? accentHex))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { if !hasLink { checked.toggle() } }
        }
        .padding(.horizontal)
        .padding(.bottom, 4)
    }
}

/// The CTA's label with its optional second line, centred.
struct PaywallCTALabel<Title: View>: View {
    let title: Title
    let subtitle: String?
    let subtitleColor: Color
    let subtitleSize: CGFloat

    var body: some View {
        if let subtitle {
            VStack(spacing: 2) {
                title
                Text(subtitle)
                    .font(.system(size: subtitleSize))
                    .foregroundColor(subtitleColor)
                    .multilineTextAlignment(.center)
            }
        } else {
            title
        }
    }
}

/// The timeline's `icon_disc` look: each item an icon in a filled disc, joined by a solid or gradient connector, with
/// its title and subtitle beside it. Vertical only (`orientation` is not read in this look).
struct PaywallIconDiscTimeline: View {
    let items: [PaywallGenericItem]
    let data: PaywallSectionData?
    let pageBackgroundHex: String?
    /// Localises (and fills plan tokens in) an item's text: (key, fallback).
    let text: (String, String) -> String

    var body: some View {
        let disc = PaywallPurchaseElements.discSize(data)
        let width = PaywallPurchaseElements.connectorWidth(data)
        let showLine = data?.showLine ?? true
        let gap: CGFloat = (data?.compact ?? false) ? 10 : 18
        let ink = PaywallTextDefaults.readable(on: pageBackgroundHex)
        let titleColor = data?.titleTextColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? ink
        let subtitleColor = data?.subtitleTextColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? ink.opacity(0.7)
        let titleSize = data?.titleFontSize ?? 16
        let segments = max(items.count - 1, 1)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        ZStack {
                            Circle().fill(Color(hex: PaywallPurchaseElements.discFillHex(item, data)))
                            if let ref = NamedIcon.reference(item.icon, color: PaywallPurchaseElements.discIconHex(item),
                                                             size: Double(disc * 0.5)) {
                                IconView(ref: ref, size: disc * 0.5)
                                    .foregroundColor(Color(hex: PaywallPurchaseElements.discIconHex(item)))
                            }
                        }
                        .frame(width: disc, height: disc)
                        if showLine && index < items.count - 1 {
                            connector(index: index, segments: segments)
                                .frame(width: width)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(width: disc)
                    VStack(alignment: .leading, spacing: 2) {
                        if let title = item.title, !title.isEmpty {
                            Text(text("timeline.\(index).title", title))
                                .font(.system(size: titleSize, weight: resolvePaywallFontWeight(data?.titleFontWeight, default: .semibold)))
                                .foregroundColor(titleColor)
                        }
                        if let subtitle = item.subtitle, !subtitle.isEmpty {
                            Text(text("timeline.\(index).subtitle", subtitle))
                                .font(.system(size: 14))
                                .foregroundColor(subtitleColor)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, max(0, (disc - titleSize * 1.25) / 2))
                    .padding(.bottom, index < items.count - 1 ? gap : 0)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Segment `index` of the rail: a gradient shows only its own slice, so the segments read as one rail.
    @ViewBuilder
    private func connector(index: Int, segments: Int) -> some View {
        if let stops = PaywallPurchaseElements.connectorStops(data) {
            Rectangle().fill(LinearGradient(
                stops: stops.map { Gradient.Stop(color: Color(hex: $0.0), location: $0.1) },
                startPoint: UnitPoint(x: 0.5, y: -CGFloat(index)),
                endPoint: UnitPoint(x: 0.5, y: CGFloat(segments - index))))
        } else {
            Rectangle().fill(PaywallPurchaseElements.connectorHex(data).map { Color(hex: $0) }
                ?? PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.25))
        }
    }
}
