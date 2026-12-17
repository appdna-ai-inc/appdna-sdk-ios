import SwiftUI
import UIKit

/// Award laurels, big-number stats and a press-logo row.
///
/// One shape on every surface: the `social_proof` content block (onboarding, and a message's content blocks) carries
/// `field_config.sub_type` + `field_config.proof_items`, and a paywall `social_proof` section carries the same keys in
/// its config. Each item is `{ title, subtitle, image_url }`. The rules are pinned on every platform by the shared
/// fixture `dto_parsing/social_proof_variants` (Android `SocialProofVariants`, console `social-proof-variants.ts`).
enum SocialProofVariants {
    static let variants = ["award", "stats", "logos", "avatars"]

    struct Item: Equatable {
        let title: String?
        let subtitle: String?
        let imageUrl: String?
    }

    struct Resolved: Equatable {
        let variant: String
        let items: [Item]
    }

    static func maxItems(_ variant: String) -> Int { variant == "logos" || variant == "avatars" ? 5 : 3 }

    /// avatars: the photo diameter, `field_config.avatar_size` clamped 24…96, default 44 (console `avatarSize`).
    static func avatarSize(_ v: Any?) -> CGFloat {
        let n: Double
        if let d = v as? Double, d.isFinite { n = d } else if let i = v as? Int { n = Double(i) } else { n = 44 }
        return CGFloat(min(96, max(24, n)))
    }

    /// award: a laurel branch's height, `laurel_size` (a block's `field_config`, a paywall section's config) clamped
    /// 24…96, default 44; its width keeps the branch's 18 × 44 box (#2795, console `laurelSize`).
    static func laurelSize(_ v: Any?) -> CGFloat {
        let n: Double
        if let d = v as? Double, d.isFinite { n = d } else if let i = v as? Int { n = Double(i) } else if let f = v as? CGFloat, f.isFinite { n = Double(f) } else { n = 44 }
        return CGFloat(min(96, max(24, n)))
    }

    /// The laurel branch's width for a height (the 18 × 44 box).
    static func laurelWidth(_ height: CGFloat) -> CGFloat { height * 18 / 44 }

    /// avatars: how far each photo overlaps the previous one (console `avatarOverlap`).
    static func avatarOverlap(_ size: CGFloat) -> CGFloat { (size * 12 / 44).rounded() }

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

    /// The variant and the items to draw, or nil when `subType` is not award / stats / logos / avatars.
    /// Object entries only; strings trimmed, blank = absent; an image URL must be http(s); award and stats keep an
    /// item with a title, logos one with an image or a title, avatars one with an image; the first `maxItems` kept items
    /// are drawn.
    static func resolve(subType: Any?, proofItems: Any?) -> Resolved? {
        guard let v = subType as? String, variants.contains(v) else { return nil }
        let raw = proofItems as? [Any] ?? []
        var items: [Item] = []
        for entry in raw {
            guard let e = entry as? [String: Any] else { continue }
            let item = Item(title: text(e["title"]), subtitle: text(e["subtitle"]), imageUrl: imageUrl(e["image_url"]))
            let keep: Bool
            switch v {
            case "logos": keep = item.imageUrl != nil || item.title != nil
            case "avatars": keep = item.imageUrl != nil
            default: keep = item.title != nil
            }
            if keep { items.append(item) }
            if items.count >= maxItems(v) { break }
        }
        return Resolved(variant: v, items: items)
    }

    private static func stemAt(_ t: Double) -> (x: Double, y: Double) { (13 - 9 * sin(Double.pi * t * 0.9), 42 - 38 * t) }

    /// The stem of a laurel branch in an 18 × 44 box, 12 points bottom to top (console `laurelStem`).
    static func laurelStem(mirrored: Bool) -> [(x: Double, y: Double)] {
        (0..<12).map { i in let p = stemAt(Double(i) / 11); return (mirrored ? 18 - p.x : p.x, p.y) }
    }

    /// Seven outer and five inner leaves along the stem, each 40° off it (console `laurelLeaves`, Android `LaurelBranch`).
    static func laurelLeaves(mirrored: Bool) -> [(cx: Double, cy: Double, rx: Double, ry: Double, rotate: Double)] {
        var out: [(cx: Double, cy: Double, rx: Double, ry: Double, rotate: Double)] = []
        for i in 0..<7 {
            let t = (Double(i) + 0.5) / 7
            let p = stemAt(t)
            let dx = -9 * 0.9 * Double.pi * cos(Double.pi * t * 0.9), dy = -38.0
            let len = (dx * dx + dy * dy).squareRoot()
            let nx = dy / len, ny = -dx / len
            let phi = atan2(dx, -dy) * 180 / Double.pi
            out.append((p.x + 2.6 * nx, p.y + 2.6 * ny, 1.8, 4.6, phi - 40))
            if i >= 1 && i <= 5 { out.append((p.x - 2.2 * nx, p.y - 2.2 * ny, 1.5, 3.8, phi + 40)) }
        }
        return mirrored ? out.map { (18 - $0.cx, $0.cy, $0.rx, $0.ry, -$0.rotate) } : out
    }
}

/// One laurel branch: a curved stem with seven outer and five inner leaves.
struct LaurelBranch: Shape {
    var mirrored: Bool

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 18, sy = rect.height / 44
        var p = Path()
        let stem = SocialProofVariants.laurelStem(mirrored: mirrored).map { CGPoint(x: rect.minX + $0.x * sx, y: rect.minY + $0.y * sy) }
        var line = Path(); line.addLines(stem)
        p.addPath(line.strokedPath(StrokeStyle(lineWidth: max(1, sx), lineCap: .round)))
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
    /// avatars: `field_config.avatar_size` (a block; a paywall leaves it nil = 44).
    var avatarSizeValue: Any? = nil
    /// award: `laurel_size` (`SocialProofVariants.laurelSize`); nil = 44.
    var laurelSizeValue: Any? = nil
    /// avatars: `field_config.ring_color`, else `surfaceHex` (a paywall's page), else white under dark ink / black under light.
    var ringHex: String? = nil
    var surfaceHex: String? = nil

    private var fg: Color { textHex.map { Color(hex: $0) } ?? ink }
    private var strong: Color { accentHex.map { Color(hex: $0) } ?? fg }

    var body: some View {
        if !resolved.items.isEmpty {
            VStack(spacing: 8) {
                if resolved.variant != "avatars", let caption = caption?.trimmingCharacters(in: .whitespacesAndNewlines), !caption.isEmpty {
                    Text(caption.uppercased())
                        .font(.system(size: 12, weight: .medium))
                        .tracking(0.6)
                        .foregroundColor(fg.opacity(0.6))
                        .multilineTextAlignment(.center)
                }
                switch resolved.variant {
                case "award": awards
                case "stats": stats
                case "avatars": avatars
                default: logos
                }
                // avatars: the caption sits BELOW the row, sentence case.
                if resolved.variant == "avatars", let caption = caption?.trimmingCharacters(in: .whitespacesAndNewlines), !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(fg)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("social_proof.avatar_caption")
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("social_proof.\(resolved.variant)")
        }
    }

    private var awards: some View {
        let lh = SocialProofVariants.laurelSize(laurelSizeValue)
        let lw = SocialProofVariants.laurelWidth(lh)
        return HStack(spacing: 20) {
            ForEach(Array(resolved.items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 4) {
                    LaurelBranch(mirrored: false).fill(strong).frame(width: lw, height: lh)
                    VStack(spacing: 1) {
                        Text(item.title ?? "").font(.system(size: 15, weight: .semibold)).foregroundColor(fg)
                        if let s = item.subtitle { Text(s).font(.system(size: 11)).foregroundColor(fg.opacity(0.7)) }
                    }
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: 140)
                    LaurelBranch(mirrored: true).fill(strong).frame(width: lw, height: lh)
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

    /// The ring colour: authored, else the surface, else white under dark ink / black under light ink.
    private var ringColor: Color {
        if let h = ringHex?.trimmingCharacters(in: .whitespaces), !h.isEmpty { return Color(hex: h) }
        if let h = surfaceHex?.trimmingCharacters(in: .whitespaces), !h.isEmpty { return Color(hex: h) }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(fg).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (0.299 * r + 0.587 * g + 0.114 * b) < 0.5 ? .white : .black
    }

    private var avatars: some View {
        let size = SocialProofVariants.avatarSize(avatarSizeValue)
        let ring = ringColor
        return HStack(spacing: -SocialProofVariants.avatarOverlap(size)) {
            ForEach(Array(resolved.items.enumerated()), id: \.offset) { _, item in
                AsyncImage(url: item.imageUrl.flatMap(URL.init(string:))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        fg.opacity(0.12)
                    }
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(ring, lineWidth: 2))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.title ?? "")
                .accessibilityIdentifier("social_proof.avatar_item")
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
