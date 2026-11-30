import SwiftUI

/// Award laurels, big-number stats and a press-logo row (#2430).
///
/// One shape on every surface: the `social_proof` content block (onboarding, and a message's content blocks) carries
/// `field_config.sub_type` + `field_config.proof_items`, and a paywall `social_proof` section carries the same keys in
/// its config. Each item is `{ title, subtitle, image_url }`. The rules are pinned on every platform by the shared
/// fixture `dto_parsing/social_proof_variants` (Android `SocialProofVariants`, console `social-proof-variants.ts`).
enum SocialProofVariants {
    static let variants = ["award", "stats", "logos"]

    struct Item: Equatable {
        let title: String?
        let subtitle: String?
        let imageUrl: String?
    }

    struct Resolved: Equatable {
        let variant: String
        let items: [Item]
    }

    static func maxItems(_ variant: String) -> Int { variant == "logos" ? 5 : 3 }

    private static func text(_ v: Any?) -> String? {
        guard let s = v as? String else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    private static func imageUrl(_ v: Any?) -> String? {
        guard let t = text(v) else { return nil }
        let lower = t.lowercased()
        return (lower.hasPrefix("http://") || lower.hasPrefix("https://")) ? t : nil
    }

    /// The variant and the items to draw, or nil when `subType` is not award / stats / logos.
    /// Object entries only; strings trimmed, blank = absent; an image URL must be http(s); award and stats keep an
    /// item with a title, logos one with an image or a title; the first `maxItems` kept items are drawn.
    static func resolve(subType: Any?, proofItems: Any?) -> Resolved? {
        guard let v = subType as? String, variants.contains(v) else { return nil }
        let raw = proofItems as? [Any] ?? []
        var items: [Item] = []
        for entry in raw {
            guard let e = entry as? [String: Any] else { continue }
            let item = Item(title: text(e["title"]), subtitle: text(e["subtitle"]), imageUrl: imageUrl(e["image_url"]))
            let keep = v == "logos" ? (item.imageUrl != nil || item.title != nil) : item.title != nil
            if keep { items.append(item) }
            if items.count >= maxItems(v) { break }
        }
        return Resolved(variant: v, items: items)
    }

    /// The six leaves of a laurel branch in a 14 × 40 box (console `laurelLeaves`, Android `LaurelBranch`).
    static func laurelLeaves(mirrored: Bool) -> [(cx: Double, cy: Double, rx: Double, ry: Double, rotate: Double)] {
        (0..<6).map { i in
            let t = (Double(i) + 0.5) / 6
            let x = 10 - 6 * sin(Double.pi * t * 0.85)
            let y = 38 - 34 * t
            let r = -35 + 50 * t
            return (mirrored ? 14 - x : x, y, 2.2, 4.4, mirrored ? -r : r)
        }
    }
}

/// One laurel branch: a stem and six leaves along a curve that bulges outwards.
struct LaurelBranch: Shape {
    var mirrored: Bool

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 14, sy = rect.height / 40
        var p = Path()
        for l in SocialProofVariants.laurelLeaves(mirrored: mirrored) {
            let leaf = Path(ellipseIn: CGRect(x: -l.rx, y: -l.ry, width: l.rx * 2, height: l.ry * 2))
            let t = CGAffineTransform(translationX: rect.minX + l.cx * sx, y: rect.minY + l.cy * sy)
                .scaledBy(x: sx, y: sy)
                .rotated(by: l.rotate * .pi / 180)
            p.addPath(leaf, transform: t)
        }
        return p
    }
}

/// The row a `social_proof` block or section draws for award / stats / logos. `ink` is the surface's unstyled text
/// colour; `accentHex` colours the laurels / the numbers / the logos, `textHex` the words. Unset: both follow the ink.
struct SocialProofVariantView: View {
    let resolved: SocialProofVariants.Resolved
    var caption: String? = nil
    let ink: Color
    var accentHex: String? = nil
    var textHex: String? = nil

    private var fg: Color { textHex.map { Color(hex: $0) } ?? ink }
    private var strong: Color { accentHex.map { Color(hex: $0) } ?? fg }

    var body: some View {
        if !resolved.items.isEmpty {
            VStack(spacing: 8) {
                if let caption = caption?.trimmingCharacters(in: .whitespacesAndNewlines), !caption.isEmpty {
                    Text(caption.uppercased())
                        .font(.system(size: 12, weight: .medium))
                        .tracking(0.6)
                        .foregroundColor(fg.opacity(0.6))
                        .multilineTextAlignment(.center)
                }
                switch resolved.variant {
                case "award": awards
                case "stats": stats
                default: logos
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("social_proof.\(resolved.variant)")
        }
    }

    private var awards: some View {
        HStack(spacing: 20) {
            ForEach(Array(resolved.items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 4) {
                    LaurelBranch(mirrored: false).fill(strong).frame(width: 14, height: 40)
                    VStack(spacing: 1) {
                        Text(item.title ?? "").font(.system(size: 15, weight: .semibold)).foregroundColor(fg)
                        if let s = item.subtitle { Text(s).font(.system(size: 11)).foregroundColor(fg.opacity(0.7)) }
                    }
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: 96)
                    LaurelBranch(mirrored: true).fill(strong).frame(width: 14, height: 40)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([item.title, item.subtitle].compactMap { $0 }.joined(separator: ", "))
                .accessibilityIdentifier("social_proof.award_item")
            }
        }
    }

    private var stats: some View {
        HStack(spacing: 0) {
            ForEach(Array(resolved.items.enumerated()), id: \.offset) { i, item in
                if i > 0 { Rectangle().fill(fg.opacity(0.15)).frame(width: 1, height: 32) }
                VStack(spacing: 4) {
                    Text(item.title ?? "").font(.system(size: 28, weight: .bold)).foregroundColor(strong)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if let s = item.subtitle {
                        Text(s).font(.system(size: 13)).foregroundColor(fg.opacity(0.7)).multilineTextAlignment(.center).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([item.title, item.subtitle].compactMap { $0 }.joined(separator: " "))
                .accessibilityIdentifier("social_proof.stat_item")
            }
        }
    }

    private var logos: some View {
        let tint = accentHex.map { Color(hex: $0) } ?? fg.opacity(0.6)
        return HStack(spacing: 16) {
            ForEach(Array(resolved.items.enumerated()), id: \.offset) { _, item in
                Group {
                    if let url = item.imageUrl.flatMap(URL.init(string:)) {
                        // Monochrome: the logo is a template, filled with one colour.
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image.renderingMode(.template).resizable().scaledToFit().foregroundColor(tint)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(maxWidth: 88, maxHeight: 22)
                    } else {
                        Text(item.title ?? "").font(.system(size: 15, weight: .bold)).tracking(0.5).foregroundColor(tint).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.title ?? "Logo")
                .accessibilityIdentifier("social_proof.logo_item")
            }
        }
    }
}
