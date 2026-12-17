import SwiftUI

/// #2795 (owner, 17 Dec: "draw the check ourselves"): a paywall features list's check, drawn as a stroked path at the
/// section's authored `icon_weight` (`thin` / `regular` / `bold`) rather than as a font glyph whose weight Android
/// cannot set (its Material icons are filled shapes with no weight). The path is the console's own check (lucide
/// `check`: the polyline 20,6 → 9,17 → 4,12 in a 24-unit box, round caps and joins), so all three surfaces draw one
/// shape; the weight is the stroke in that box: thin 1.25, regular 2 (the console's default stroke), bold 3. An unset
/// or unknown weight, or an icon that is not a check, keeps today's glyph. Android `PaywallCheckWeight`; console
/// `paywall-check-weight.ts`; fixture `dto_parsing/paywall_check_weight`.
enum PaywallCheckWeight {
    /// The stroke width in the 24-unit box, or nil (draw today's glyph).
    static func strokeWidth(_ raw: String?) -> CGFloat? {
        switch raw?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "thin": return 1.25
        case "regular": return 2
        case "bold": return 3
        default: return nil
        }
    }

    /// Whether a feature item's `icon` names the check (`check`, the console's name, or `checkmark`, the SF name).
    static func isCheck(_ icon: String?) -> Bool {
        let n = icon?.trimmingCharacters(in: .whitespaces).lowercased()
        return n == "check" || n == "checkmark"
    }

    /// The width a feature item's check is drawn with: a stroke when it is a check and a weight is authored, else nil.
    static func resolve(icon: String?, weight: String?) -> CGFloat? {
        isCheck(icon) ? strokeWidth(weight) : nil
    }
}

/// The check's centre line in a 24-unit box (lucide `check`), scaled to the rect.
struct CheckGlyphShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24, sy = rect.height / 24
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 20 * sx, y: rect.minY + 6 * sy))
        p.addLine(to: CGPoint(x: rect.minX + 9 * sx, y: rect.minY + 17 * sy))
        p.addLine(to: CGPoint(x: rect.minX + 4 * sx, y: rect.minY + 12 * sy))
        return p
    }
}

/// The check, `size` square, stroked `weight` (in the 24-unit box) in `color`.
struct CheckGlyph: View {
    let weight: CGFloat
    let size: CGFloat
    let color: Color

    var body: some View {
        CheckGlyphShape()
            .stroke(color, style: StrokeStyle(lineWidth: weight * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
