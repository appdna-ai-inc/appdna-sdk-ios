import SwiftUI

/// `dismiss.nav_title`: the authored title for the top row. Lenient: a wrong-typed field is absent, never a failed
/// paywall decode.
struct PaywallNavTitle: Codable {
    let text: String?
    let color: String?
    let fontSize: Double?
    let fontWeight: String?

    private enum CodingKeys: String, CodingKey {
        case text, color
        case fontSize = "font_size"
        case fontWeight = "font_weight"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try? c.decodeIfPresent(String.self, forKey: .text)
        color = try? c.decodeIfPresent(String.self, forKey: .color)
        if let d = try? c.decodeIfPresent(Double.self, forKey: .fontSize) { fontSize = d }
        else if let s = try? c.decodeIfPresent(String.self, forKey: .fontSize) { fontSize = Double(s.trimmingCharacters(in: .whitespaces)) }
        else { fontSize = nil }
        if let d = try? c.decodeIfPresent(Double.self, forKey: .fontWeight) { fontWeight = String(d) }
        else { fontWeight = try? c.decodeIfPresent(String.self, forKey: .fontWeight) }
    }
}

/// Paywall variant looks: one resolver per look, the same rules as Android `PaywallVariantLooks` and the console's
/// `paywall-variant-looks.ts`, pinned by the shared fixture `dto_parsing/paywall_variant_looks`. Absent or unknown
/// values keep today's look.
enum PaywallVariantLooks {
    struct NavTitle: Equatable {
        let text: String
        let colorHex: String?
        let fontSize: CGFloat
        let fontWeight: Int
        var weight: Font.Weight {
            switch fontWeight {
            case ..<350: return .light
            case ..<450: return .regular
            case ..<550: return .medium
            case ..<650: return .semibold
            case ..<750: return .bold
            default: return .heavy
            }
        }
    }

    static let defaultStarHex = "#FBBF24"
    /// The avatar's side in a leading-avatar testimonial.
    static let testimonialAvatar: CGFloat = 40

    private static func isHex(_ s: String) -> Bool {
        guard s.hasPrefix("#") else { return false }
        let body = s.dropFirst()
        return [3, 6, 8].contains(body.count) && body.allSatisfy { $0.isHexDigit }
    }

    static func navTitle(_ raw: PaywallNavTitle?) -> NavTitle? {
        guard let raw, let text = raw.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let c = raw.color?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let size = raw.fontSize.map { min(34, max(10, $0)) } ?? 17
        let weights = ["regular": 400, "normal": 400, "medium": 500, "semibold": 600, "bold": 700, "heavy": 800]
        let w: Int
        if let s = raw.fontWeight?.trimmingCharacters(in: .whitespaces), let d = Double(s) {
            w = min(900, max(100, Int((d / 100).rounded()) * 100))
        } else if let s = raw.fontWeight?.trimmingCharacters(in: .whitespaces).lowercased(), let named = weights[s] {
            w = named
        } else { w = 600 }
        return NavTitle(text: text, colorHex: isHex(c) ? c.uppercased() : nil, fontSize: CGFloat(size), fontWeight: w)
    }

    /// The room the body leaves at its top for a nav-row title: the close control's row (`PaywallCloseGeometry`: its top
    /// inset plus its box), 8 under it, less the page padding the body already has. Android / console the same.
    static func navTitleReserve(_ dismiss: PaywallDismiss?, layoutPadding: CGFloat) -> CGFloat {
        let g = PaywallCloseGeometry.of(dismiss)
        return max(0, g.top + g.box + 8 - layoutPadding)
    }

    /// A `grouped_list` row: (`price_first`, `check`) or today's (`standard`, `radio`).
    static func planRow(rowStyle: String?, indicator: String?) -> (priceFirst: Bool, check: Bool) {
        let r = rowStyle?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let i = indicator?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return (r == "price_first", i == "check")
    }

    /// The `app_rating` look: the stars' colour and whether the caption sits below them.
    static func rating(starColor: String?, captionPosition: String?) -> (starHex: String, captionBelow: Bool) {
        let c = starColor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (isHex(c) ? c.uppercased() : defaultStarHex,
                captionPosition?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "below")
    }

    /// A testimonial with the avatar left of a left-aligned quote.
    static func testimonialAvatarLeading(_ layout: String?) -> Bool {
        layout?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "avatar_leading"
    }
}

/// A testimonial with `layout: avatar_leading`: the avatar (40pt circle; the author's initials without one) LEFT of a
/// left-aligned quote, "— author_name" under the quote, on the card the `card` layout draws. Its own view so a test can
/// host it; `PaywallRenderer` draws exactly this for the layout.
struct PaywallAvatarLeadingTestimonial: View {
    let data: PaywallSectionData?
    let style: SectionStyleConfig?
    let loc: (String, String) -> String
    let pageBackgroundHex: String?

    private var accent: Color { Color(hex: AppDNA.brandAccentHex ?? "#6366F1") }

    private func initials(_ name: String) -> String {
        let parts = name.split(separator: " ")
        let first = parts.first.map { String($0.prefix(1)) } ?? ""
        let last = parts.count > 1 ? (parts.last.map { String($0.prefix(1)) } ?? "") : ""
        return (first + last).uppercased()
    }

    var body: some View {
        let side = PaywallVariantLooks.testimonialAvatar
        let ink = PaywallTextDefaults.readable(on: pageBackgroundHex)
        let card = PaywallTextDefaults.testimonialCard(on: pageBackgroundHex)
        HStack(alignment: .top, spacing: 12) {
            Group {
                if let avatarUrl = data?.avatarUrl, let url = URL(string: avatarUrl) {
                    BundledAsyncPhaseImage(url: url) { phase in
                        if case .success(let image) = phase { image.resizable().aspectRatio(contentMode: .fill) }
                        else { Circle().fill(accent.opacity(0.2)) }
                    }
                } else {
                    Circle().fill(accent.opacity(0.2))
                        .overlay(Text(initials(data?.authorName ?? "")).font(.caption.bold()).foregroundColor(accent))
                }
            }
            .frame(width: side, height: side)
            .clipShape(Circle())
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(loc("testimonial.quote", data?.quote ?? data?.testimonial ?? ""))
                    .applyTextStyleOrDefault(style?.elements?["quote"]?.textStyle, font: .subheadline, color: ink, size: 15, alignment: "left")
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .applyElementStyle(style?.elements?["quote"]?.container)
                if let name = data?.authorName, !name.isEmpty {
                    Text("— \(loc("testimonial.author_name", name))")
                        .applyTextStyleOrDefault(style?.elements?["author_name"]?.textStyle, font: .caption, color: ink.opacity(0.6), size: 12, alignment: "left")
                        .applyElementStyle(style?.elements?["author_name"]?.container)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        // The card follows the page as the `card` layout's does (`PaywallTextDefaults.testimonialCard`): a faint tint of
        // the page's readable ink, so a dark page does not get a near-white card under light text.
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: card.fill).opacity(card.fillAlpha)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: card.border).opacity(card.borderAlpha), lineWidth: 1))
        .accessibilityIdentifier("paywall.testimonial.avatar_leading")
        .padding(.horizontal)
        .applyContainerStyle(style?.container)
    }
}
