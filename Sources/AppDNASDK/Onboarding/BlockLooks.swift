import Foundation
import SwiftUI
import UIKit

/**
 Small, pure decisions behind four block looks, in ONE place each platform can be held to.

 Each look reads the block's `field_config` (the block is at the JVM 255-argument ceiling on
 Android, so new settings ride there) and returns a plain value the renderer draws. Android mirrors
 them in `BlockLooks.kt` and the console in `src/lib/onboarding/block-looks.ts`; the shared fixtures
 `dto_parsing/block_look_*` drive all three through the real block decode, so they cannot drift.

 Every look returns "nothing authored" for a block that sets none of its keys, and the renderers draw
 exactly what they drew before in that case.
 */
enum BlockLooks {
    /// A number as the console or an import may write it: Int, Double, NSNumber or a numeric string.
    static func number(_ raw: Any?) -> Double? {
        switch raw {
        case let d as Double: return d.isFinite ? d : nil
        case let i as Int: return Double(i)
        case let n as NSNumber: return n.doubleValue
        case let s as String:
            let t = s.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, let d = Double(t), d.isFinite else { return nil }
            return d
        default: return nil
        }
    }

    /// A non-empty string, else nil (the console writes "" when a picker is cleared).
    static func string(_ raw: Any?) -> String? {
        guard let s = raw as? String, !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return s
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(max(v, lo), hi) }
}

/**
 A button's icon from an icon library (`field_config.button_icon`, the `IconReference` shape the
 Icon block uses: `{ library, name, color?, size? }`), drawn before the label or after it
 (`button_icon_position`: `leading` | `trailing`, default `leading`).

 Before this a button could only carry an emoji (`icon_emoji`) or an uploaded image (`image_url`), so
 a "Continue" pill with a circled arrow could not be built. Absent, or with a library the SDK does not
 know, or with no name: nil, and the button draws exactly as before. Size defaults to 20 and is
 clamped to 8...64; colour nil means "the label's colour".
 */
enum ButtonIconLook {
    struct Resolved: Equatable {
        let library: String
        let name: String
        let color: String?
        let size: Double
        let trailing: Bool
    }

    static let libraries: Set<String> = ["lucide", "sf-symbols", "material", "emoji"]

    static func resolve(_ fc: [String: Any]?) -> Resolved? {
        guard let ref = fc?["button_icon"] as? [String: Any],
              let library = BlockLooks.string(ref["library"]), libraries.contains(library),
              let name = BlockLooks.string(ref["name"]) else { return nil }
        let size = BlockLooks.number(ref["size"]).map { BlockLooks.clamp($0, 8, 64) } ?? 20
        let trailing = (fc?["button_icon_position"] as? String) == "trailing"
        return Resolved(library: library, name: name, color: BlockLooks.string(ref["color"]), size: size, trailing: trailing)
    }

    /// The `IconReference` `IconView` draws, tinted with the label colour when the icon sets none.
    static func reference(_ r: Resolved, labelHex: String) -> IconReference {
        IconReference(library: r.library, name: r.name, color: r.color ?? labelHex, size: r.size)
    }
}

/**
 A chunky "3D" bottom edge: the face of a button or a stacked select option sits on a copy of its own shape, shifted
 down by `border_bottom_width` points and drawn in `border_bottom_color`, so a thicker, darker band shows under it.
 The edge takes layout space (the block grows by the width) so nothing it is drawn over can clip it.

 Button: `border_bottom_color`, else the fill darkened by 20%. Stacked option: `border_bottom_color` (unselected) /
 `selected_border_bottom_color` (selected), else the colour the option's own border is drawn in (`color == nil`).
 Width absent, zero, negative or unreadable: nil, and the look is exactly what it was. Clamped to 16.
 */
enum ChunkyEdge {
    struct Resolved: Equatable {
        let width: Double
        /// nil = the option's drawn border colour (the renderer knows it).
        let color: String?
    }

    static func width(_ fc: [String: Any]?) -> Double? {
        guard let w = BlockLooks.number(fc?["border_bottom_width"]), w > 0 else { return nil }
        return min(w, 16)
    }

    /// `disabled`: the button is drawn in its inactive look (`cta_dependencies` unmet, or the disabled colour of a
    /// consent CTA). The edge then goes flat — the fill's own colour, so the button reads as pressed in, not raised —
    /// whatever colour the edge has when active.
    static func button(_ fc: [String: Any]?, fillHex: String, disabled: Bool = false) -> Resolved? {
        guard let w = width(fc) else { return nil }
        if disabled { return Resolved(width: w, color: fillHex) }
        return Resolved(width: w, color: BlockLooks.string(fc?["border_bottom_color"]) ?? darken(fillHex))
    }

    static func option(_ fc: [String: Any]?, selected: Bool) -> Resolved? {
        guard let w = width(fc) else { return nil }
        let key = selected ? "selected_border_bottom_color" : "border_bottom_color"
        return Resolved(width: w, color: BlockLooks.string(fc?[key]))
    }

    /// `#RGB` / `#RRGGBB` / `#RRGGBBAA` darkened by 20% as `#RRGGBB` (alpha dropped); anything else → `#374151`.
    static func darken(_ hex: String) -> String {
        var h = hex.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        if h.count == 8 { h = String(h.prefix(6)) }
        let parsed: UInt32? = h.count == 6 ? UInt32(h, radix: 16) : nil
        return parsed.map { v in
            // Typed steps: the one-line literal + map took ~1.5 s to type-check on Xcode 16.4.
            let channels: [UInt32] = [(v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]
            let c: [UInt32] = channels.map { (x: UInt32) -> UInt32 in UInt32((Double(x) * 0.8).rounded()) }
            return String(format: "#%02X%02X%02X", c[0], c[1], c[2])
        } ?? "#374151"
    }
}

/// Draws `ChunkyEdge`: the face's own rounded shape, `width` points lower, behind it, plus that much room below.
struct ChunkyBottomEdge: ViewModifier {
    let width: CGFloat
    let color: Color
    let cornerRadius: CGFloat

    /// Only the part of the lowered copy that is NOT under the face is drawn — a CSS hard shadow, which is how the
    /// console draws it — so a transparent or translucent face does not show the edge through itself.
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(color)
                    .mask {
                        ZStack {
                            Rectangle()
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .offset(y: -width)
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                    }
                    .offset(y: width)
            )
            .padding(.bottom, width)
    }
}

extension View {
    /// `ChunkyBottomEdge` when an edge is authored, else the view untouched.
    @ViewBuilder
    func chunkyBottomEdge(_ width: Double?, color: Color, cornerRadius: CGFloat) -> some View {
        if let width, width > 0 {
            modifier(ChunkyBottomEdge(width: CGFloat(width), color: color, cornerRadius: cornerRadius))
        } else {
            self
        }
    }
}

/**
 A speech bubble's look (`speech_bubble`). `bubble_tail`: `left` / `center` / `right` put the tail under the bubble as
 before; `leading` puts it on the bubble's leading side, vertically centred, pointing at a mascot drawn to its left (a
 `row` holding an image and the bubble). `bubble_border_width` (0–8) and `bubble_border_color` (default `#E5E5E5`)
 outline the bubble and its tail; `bubble_font_size` (8–48, default 15) and `bubble_font_weight` (100–900, default 500)
 set the copy. Tail geometry stays `tail_width` (18) × `tail_length` (9). Nothing authored: the bubble as it was.
 A `[word](color:HEX)` run in the copy draws that word in its colour, as a heading does (`HeadingColorRuns`).
 */
enum SpeechBubbleLook {
    struct Resolved: Equatable {
        let tail: String
        let tailWidth: Double
        let tailLength: Double
        let borderWidth: Double
        let borderColor: String
        let fontSize: Double
        let fontWeight: Int
        /// `bubble_corner_radius` (0–40, default 16).
        let cornerRadius: Double
        /// The copy's line height as a multiple of its size (`bubble_line_height`, 1-3); nil = the font's own lines, as before.
        let lineHeight: Double?
        /// `bubble_padding_vertical` (0-48, default 12) and `bubble_padding_horizontal` (0-48, default 16).
        let paddingVertical: Double
        let paddingHorizontal: Double
        /// How far from the side a tail under the bubble starts: 24, or past a larger corner, so it hangs from the straight edge.
        var tailInset: Double { max(24, cornerRadius) }
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        let rawTail = fc?["bubble_tail"] as? String
        let tail = ["left", "center", "right", "leading"].contains(rawTail ?? "") ? rawTail! : "left"
        let tw = BlockLooks.number(fc?["tail_width"]).map { max(0, $0) } ?? 18
        let tl = BlockLooks.number(fc?["tail_length"]).map { max(0, $0) } ?? 9
        let bw = BlockLooks.number(fc?["bubble_border_width"]).map { BlockLooks.clamp($0, 0, 8) } ?? 0
        let size = BlockLooks.number(fc?["bubble_font_size"]).map { BlockLooks.clamp($0, 8, 48) } ?? 15
        let weight = BlockLooks.number(fc?["bubble_font_weight"]).map { Int((BlockLooks.clamp($0, 100, 900) / 100).rounded()) * 100 } ?? 500
        let radius: Double = BlockLooks.number(fc?["bubble_corner_radius"]).map { BlockLooks.clamp($0, 0, 40) } ?? 16
        let line: Double? = BlockLooks.number(fc?["bubble_line_height"]).map { BlockLooks.clamp($0, 1, 3) }
        let padV: Double = BlockLooks.number(fc?["bubble_padding_vertical"]).map { BlockLooks.clamp($0, 0, 48) } ?? 12
        let padH: Double = BlockLooks.number(fc?["bubble_padding_horizontal"]).map { BlockLooks.clamp($0, 0, 48) } ?? 16
        return Resolved(
            tail: tail, tailWidth: tw, tailLength: tl, borderWidth: bw,
            borderColor: BlockLooks.string(fc?["bubble_border_color"]) ?? "#E5E5E5",
            fontSize: size, fontWeight: weight, cornerRadius: radius,
            lineHeight: line, paddingVertical: padV, paddingHorizontal: padH
        )
    }
}

/// The dash of a `block_style` border drawn `dashed`: `border_dash_length` on and `border_dash_gap` off, 1 to 40 each; unset is the
/// 8 and 4 it always was. Mirrors Android `BlockBorderDash`, console `resolveBorderDash`; fixture `block_look_border_dash`.
enum BlockBorderDash {
    static func dash(_ s: BlockStyle?) -> Double { resolve(s?.border_dash_length, 8) }
    static func gap(_ s: BlockStyle?) -> Double { resolve(s?.border_dash_gap, 4) }
    private static func resolve(_ raw: Double?, _ unset: Double) -> Double {
        guard let raw, raw.isFinite else { return unset }
        return min(max(raw, 1), 40)
    }
}

/**
 A speech bubble's tail, filled in the bubble colour and, with a border, stroked on its two outer edges. It overlaps
 the bubble by the border width so it covers the bubble's border where they join. `leading`: a box `tail_length +
 border` wide and `tail_width` tall, apex on the left; otherwise a box `tail_width` wide and `tail_length + border`
 tall, apex at the bottom. Mirrors Android `SpeechBubbleTail` and the console's SVG point for point.
 */
struct SpeechBubbleTail: View {
    let leading: Bool
    let tailWidth: CGFloat
    let tailLength: CGFloat
    let border: CGFloat
    let fill: Color
    let stroke: Color

    var body: some View {
        let reach = tailLength + border
        let inset = reach > 0 ? (tailWidth / 2) * border / reach : 0
        ZStack {
            Path { p in
                if leading {
                    p.move(to: CGPoint(x: reach, y: 0)); p.addLine(to: CGPoint(x: reach, y: tailWidth)); p.addLine(to: CGPoint(x: 0, y: tailWidth / 2))
                } else {
                    p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: tailWidth, y: 0)); p.addLine(to: CGPoint(x: tailWidth / 2, y: reach))
                }
                p.closeSubpath()
            }
            .fill(fill)
            if border > 0 {
                Path { p in
                    if leading {
                        p.move(to: CGPoint(x: tailLength, y: inset)); p.addLine(to: CGPoint(x: 0, y: tailWidth / 2)); p.addLine(to: CGPoint(x: tailLength, y: tailWidth - inset))
                    } else {
                        p.move(to: CGPoint(x: inset, y: border)); p.addLine(to: CGPoint(x: tailWidth / 2, y: reach)); p.addLine(to: CGPoint(x: tailWidth - inset, y: border))
                    }
                }
                .stroke(stroke, style: StrokeStyle(lineWidth: border, lineJoin: .round))
            }
        }
        .frame(width: leading ? reach : tailWidth, height: leading ? tailWidth : reach)
    }
}

/**
 An `image` that reaches both side edges of the screen (`field_config.bleed_sides: true`), as a hero photo does. It is
 the block background bleed applied to the image itself: the side "edge" cancels the step's horizontal inset
 (`BlockFullBleed`), the image fills the wider box, its corner radius goes to 0, and the blocks around it do not move.
 Absent or false: the image as it was. Top and bottom bleed are NOT part of this look (they need the step host to
 draw the image outside the scrolling content and under the status bar).
 */
enum ImageBleed {
    static func sides(_ fc: [String: Any]?) -> Bool { BlockFullBleed.isOn(fc?["bleed_sides"]) }

    /// The field_config `BlockFullBleed.resolve` reads for this block: an image's `bleed_sides` is its two-sided bleed.
    static func blockBleedConfig(type: String, _ fc: [String: Any]?) -> [String: Any]? {
        guard type == "image", sides(fc) else { return fc }
        var out = fc ?? [:]
        out["background_bleed_left"] = "edge"
        out["background_bleed_right"] = "edge"
        return out
    }
}

/**
 Two looks for a stacked select option row (`display_style: "stacked"`).

 - `option_image_position: "trailing_flush"` draws the option's image on the TRAILING side, flush with the card's top,
   bottom and trailing edges (no inset), filling the row's height, cropped, clipped by the card's corner radius. Its
   width is `option_image_size` (default 88), so a row authored `option_height` 88 shows a square photo. Anything
   else keeps the leading image as it was.
 - `option_accessory: "chevron"` draws a trailing chevron (">") in the option's title colour, for rows that move on
   when tapped. Anything else draws none.
 */
enum OptionRowLook {
    struct Resolved: Equatable {
        let trailingFlushImage: Bool
        let flushImageWidth: Double
        let chevron: Bool
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        let flush = (fc?["option_image_position"] as? String) == "trailing_flush"
        let width = BlockLooks.number(fc?["option_image_size"]).map { BlockLooks.clamp($0, 24, 200) } ?? 88
        return Resolved(trailingFlushImage: flush, flushImageWidth: width, chevron: (fc?["option_accessory"] as? String) == "chevron")
    }
}

// MARK: - More looks

/**
 How a stacked select option shows that it is selected.

 - `selection_indicator`: `radio` (default), `border`, `both`, `none`, or `check` — no indicator on unselected rows
   and a trailing check mark (✓) on the selected one, in the check-mark colour.
 - `radio_shape`: `square` / `rounded` draws the indicator as a checkbox (a square or rounded-square box, outlined in
   `radio_border_color`, default `#374151`; filled in the check-mark colour with a white ✓ when selected) instead of
   a circle. `circle` or absent: the indicator as it was.
 - `radio_unselected_fill_color`: an UNSELECTED indicator is filled with it — a round one draws as a solid 22pt disc
   (no ring), a box keeps its outline and fills inside it. Unset: an empty ring / box, as before.
 */
enum OptionIndicatorLook {
    struct Resolved: Equatable {
        let indicator: String
        let box: Bool
        let boxRadius: Double
        let boxBorder: String
        var unselectedFill: String? = nil
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        let raw = fc?["selection_indicator"] as? String ?? "radio"
        let indicator = ["radio", "border", "both", "none", "check"].contains(raw) ? raw : "radio"
        let shape = fc?["radio_shape"] as? String
        return Resolved(
            indicator: indicator,
            box: shape == "square" || shape == "rounded",
            boxRadius: shape == "rounded" ? 6 : 0,
            boxBorder: BlockLooks.string(fc?["radio_border_color"]) ?? "#374151",
            unselectedFill: BlockLooks.string(fc?["radio_unselected_fill_color"])
        )
    }
}

/**
 An option's icon from an icon library (`option.icon_ref`, `{ library, name, color? }`), drawn as a monochrome glyph
 in its own colour or the option's title colour, `option_icon_size` points (default 20, 12–48), optionally centred in
 a tinted disc (`option_icon_disc_color`; the disc is the icon size + 16). No `icon_ref`: the `icon` emoji as before.
 */
enum OptionIconLook {
    struct Resolved: Equatable {
        let library: String
        let name: String
        let color: String?
        let size: Double
        let disc: String?
        /// `option_icon_style: "outline"`: every Lucide glyph in the list draws as Lucide's own stroke (one weight),
        /// never a filled silhouette or an SF Symbol stand-in.
        var outline: Bool = false
    }

    static func resolve(_ ref: IconReference?, _ fc: [String: Any]?) -> Resolved? {
        guard let ref, let library = ref.library, ButtonIconLook.libraries.contains(library),
              let name = ref.name, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let size = BlockLooks.number(fc?["option_icon_size"]).map { BlockLooks.clamp($0, 12, 48) } ?? 20
        return Resolved(library: library, name: name, color: BlockLooks.string(ref.color), size: size,
                        disc: BlockLooks.string(fc?["option_icon_disc_color"]),
                        outline: BlockLooks.string(fc?["option_icon_style"]) == "outline")
    }

    /// Under `option_icon_style: "outline"` a Lucide name draws Lucide's own stroke glyph: its nodes; else nil (the usual ladder).
    static func strokeNodes(_ look: Resolved) -> [LucideNode]? {
        guard look.outline, look.library == "lucide" else { return nil }
        return LucideGlyphs.nodes[IconMapping.lucideKey(look.name)]
    }
}

/// Whether a speech bubble's copy carries inline runs — a `[word](color:HEX)` colour run or a `**bold**` run — and so is
/// drawn through the markdown parser. Copy with neither draws exactly as before.
enum BubbleRuns {
    static func has(_ text: String) -> Bool {
        HeadingColorRuns.has(text) || text.range(of: #"\*\*[^*\n]+\*\*"#, options: .regularExpression) != nil
    }
}

/**
 A button that stores an answer: `field_config.answer_field` + `answer_value`. A tap writes the value into the
 step's answers under that field (as if a field of that id had been filled), then runs the button's action, so a
 Yes / No pair can store `yes` / `no` and next-step rules can route on it. Either key missing or blank: nil, and the
 button does what it always did.
 */
enum ButtonAnswer {
    static func resolve(_ fc: [String: Any]?) -> (field: String, value: String)? {
        guard let field = BlockLooks.string(fc?["answer_field"])?.trimmingCharacters(in: .whitespaces),
              let value = BlockLooks.string(fc?["answer_value"]) else { return nil }
        return (field, value)
    }
}

/// A `button` with `cta_dependencies`: `field_config.cta_unmet_display` says how it looks while they do not hold.
/// `disabled` (default, anything else too): drawn inactive, as before. `hidden`: not drawn at all (its space is kept, so
/// nothing moves when it appears) and not read by VoiceOver, until the dependencies hold. Mirrors Android
/// `CtaUnmetDisplay` and the console's `resolveCtaUnmetDisplay`.
/// A `button` drawn inactive (its `cta_dependencies` unmet, or a consent CTA in its `cta_disabled_bg_color`):
/// `field_config.cta_disabled_text_color` is the ink of its label and its button icon until it turns active. Trimmed,
/// non-blank; anything else keeps the label's own colour. Mirrors Android `CtaDisabledInk` and the console's
/// `resolveCtaDisabledText`.
enum CtaDisabledInk {
    static func resolve(_ fc: [String: Any]?) -> String? {
        guard let v = (fc?["cta_disabled_text_color"] as? String)?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        return v
    }
    /// The button icon drawn inactive takes the disabled ink over its own colour; otherwise `ButtonIconLook.reference`.
    static func icon(_ r: ButtonIconLook.Resolved, labelHex: String, disabledInk: String?) -> IconReference {
        guard let ink = disabledInk else { return ButtonIconLook.reference(r, labelHex: labelHex) }
        return IconReference(library: r.library, name: r.name, color: ink, size: r.size)
    }
}

/// flows10 v10 — an `input_password` block's show / hide toggle. `field_config.show_reveal_toggle: false` draws none;
/// unset or anything else keeps it. Android `PasswordRevealToggle`, console `resolvePasswordRevealToggle`; shared
/// fixture `dto_parsing/block_look_password_reveal_toggle`.
/// a button's label drawn underlined (a link-style "log in"). `field_config.button_underline` true (or the
/// string "true") underlines the label on every variant; unset or anything else draws it as before. The icon is never
/// underlined. Android `ButtonUnderline`, console `resolveButtonUnderline`; shared fixture `dto_parsing/block_look_button_underline`.
/// a soft drop shadow on a button's own shape (a shadowed pill CTA), active and inactive alike.
/// `field_config.button_shadow_color` (hex, `#RRGGBBAA` for a translucent shadow) turns it on; `button_shadow_blur` in
/// points as a CSS box-shadow blur, clamped 0–40 (unset 8), drawn as a SwiftUI shadow of radius `blur / 2`;
/// `button_shadow_x` / `button_shadow_y` clamped -20–20 (unset 0 / 2). No colour: nil, no shadow. Not drawn on a `text`
/// button (it has no shape). Android `ButtonShadowLook`, console `resolveButtonShadow`; shared fixture
/// `dto_parsing/block_look_button_shadow`.
struct ButtonShadowLook: Equatable {
    let color: String
    let blur: Double
    let x: Double
    let y: Double

    static func resolve(_ fc: [String: Any]?) -> ButtonShadowLook? {
        guard let color = BlockLooks.string(fc?["button_shadow_color"]) else { return nil }
        return ButtonShadowLook(
            color: color,
            blur: BlockLooks.clamp(BlockLooks.number(fc?["button_shadow_blur"]) ?? 8, 0, 40),
            x: BlockLooks.clamp(BlockLooks.number(fc?["button_shadow_x"]) ?? 0, -20, 20),
            y: BlockLooks.clamp(BlockLooks.number(fc?["button_shadow_y"]) ?? 2, -20, 20)
        )
    }
}

extension View {
    /// Draws `ButtonShadowLook` under the view's composited silhouette (the button's filled, clipped shape). nil: untouched.
    @ViewBuilder
    func buttonDropShadow(_ look: ButtonShadowLook?) -> some View {
        if let look {
            self.compositingGroup()
                .shadow(color: Color(hex: look.color), radius: CGFloat(look.blur / 2), x: CGFloat(look.x), y: CGFloat(look.y))
        } else {
            self
        }
    }
}

enum ButtonUnderline {
    static func resolve(_ fc: [String: Any]?) -> Bool {
        let v = fc?["button_underline"]
        if let b = v as? Bool { return b }
        if let s = v as? String { return s == "true" }
        return false
    }
}

enum PasswordRevealToggle {
    static func resolve(_ fc: [String: Any]?) -> Bool {
        let v = fc?["show_reveal_toggle"]
        if let b = v as? Bool { return b }
        if let s = v as? String { return s != "false" }
        return true
    }
}

/// the password field's show / hide eye (SF `eye` / `eye.slash`, a line icon). `field_config.reveal_icon_color`
/// (hex) tints it; `reveal_icon_size` is the icon's box in points, clamped 12–40 (the symbol scaled to fit it). Unset:
/// nil, the eye drawn as before (the body-size symbol in the unstyled icon ink). Android `PasswordRevealIconLook`,
/// console `resolvePasswordRevealIcon`; shared fixture `dto_parsing/block_look_password_reveal_icon`.
struct PasswordRevealIconLook: Equatable {
    let color: String?
    let size: Double?

    static func resolve(_ fc: [String: Any]?) -> PasswordRevealIconLook {
        PasswordRevealIconLook(
            color: BlockLooks.string(fc?["reveal_icon_color"]),
            size: BlockLooks.number(fc?["reveal_icon_size"]).map { BlockLooks.clamp($0, 12, 40) }
        )
    }
}

enum CtaUnmetDisplay {
    static func resolve(_ fc: [String: Any]?) -> String {
        (fc?["cta_unmet_display"] as? String) == "hidden" ? "hidden" : "disabled"
    }
}

/// A `social_login` block's `field_config.provider_layout`: `icon_row` draws every provider as a round, icon-only
/// button (its label is the accessibility name) in one centred row, `icon_button_size` across (default 44, clamped
/// 32–72), spaced by the block's `spacing`. `stack` or anything else: one full-width labelled button per provider.
/// Mirrors Android `SocialLayoutLook` and the console's `resolveSocialLayout`.
enum SocialLayoutLook {
    struct Resolved: Equatable {
        let iconRow: Bool
        let size: Double
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        let size = BlockLooks.number(fc?["icon_button_size"]).map { BlockLooks.clamp($0, 32, 72) } ?? 44
        return Resolved(iconRow: (fc?["provider_layout"] as? String) == "icon_row", size: size)
    }
}

/// A `social_login` provider's glyph, from its `type` and its own `show_icon`: `false` draws no glyph at all (a custom
/// `icon_url` included); `true` on the `email` provider draws an envelope, which email otherwise omits; anything else
/// keeps the provider's default (its brand mark, or its `icon_url`). Mirrors Android `SocialProviderGlyph` and the
/// console's `socialProviderGlyph`.
enum SocialProviderGlyph {
    static func resolve(type: String, showIcon: Bool?) -> String {
        if showIcon == false { return "none" }
        if type == "email" { return showIcon == true ? "envelope" : "none" }
        return "default"
    }
}

/// a `social_login` provider's own `font_weight`: a CSS-style weight (a number or numeric string, rounded to the
/// nearest 100, clamped 100–900). Unset or unreadable is 600, the semibold every surface drew before the key existed.
/// Android `SocialLabelWeightLook`, console `resolveSocialLabelWeight`; shared fixture
/// `dto_parsing/block_look_social_label_weight`.
/// a `social_login` provider's own `icon_size`: the glyph's size in points (a number or numeric string), clamped
/// 10–48. Unset or unreadable is nil: the glyph keeps the size it drew before the key existed. Android
/// `SocialIconSizeLook`, console `resolveSocialIconSize`; shared fixture `dto_parsing/block_look_social_icon_size`.
enum SocialIconSizeLook {
    static func resolve(_ raw: Any?) -> Double? {
        guard let n = BlockLooks.number(raw), n > 0 else { return nil }
        return BlockLooks.clamp(n, 10, 48)
    }
}

/// A `social_login` provider's own `icon_spacing`: the space between its glyph and its label in points (a number or
/// numeric string), clamped 0–40. Unset, negative or unreadable is nil: the button keeps the space it drew before the key
/// existed. Android `SocialIconSpacingLook`, console `resolveSocialIconSpacing`; shared fixture
/// `dto_parsing/block_look_social_icon_spacing`.
enum SocialIconSpacingLook {
    static func resolve(_ raw: Any?) -> Double? {
        guard let n = BlockLooks.number(raw), n >= 0 else { return nil }
        return BlockLooks.clamp(n, 0, 40)
    }
}

enum SocialLabelWeightLook {
    static let defaultWeight = 600

    static func resolve(_ raw: Any?) -> Int {
        guard let w = BlockLooks.number(raw) else { return defaultWeight }
        return Int(BlockLooks.clamp((w / 100).rounded() * 100, 100, 900))
    }

    /// The weight as SwiftUI's.
    static func fontWeight(_ w: Int) -> Font.Weight {
        switch w {
        case ..<150: return .ultraLight
        case ..<250: return .thin
        case ..<350: return .light
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        case ..<750: return .bold
        case ..<850: return .heavy
        default: return .black
        }
    }
}

/// An `orbiting_icons` loader: `orbit_duration_ms` 0 (or below) keeps the icons still at their authored
/// `icon_orbit_angle`s (any positive value is the period of one turn, default 6000), and `show_progress_line: true`
/// draws a thin progress line above the orbit — a 2pt track in `ring_color` (default #D1D5DB), filled in the loader's
/// `progress_color` as it runs. Mirrors Android `OrbitLook` and the console's `resolveOrbitLook`.
enum OrbitLook {
    struct Resolved: Equatable {
        let still: Bool
        let progressLine: Bool
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        let duration = BlockLooks.number(fc?["orbit_duration_ms"])
        let still = duration.map { $0 <= 0 } ?? false
        return Resolved(still: still, progressLine: (fc?["show_progress_line"] as? Bool) == true)
    }
}

/// `field_config.input_text_align` on a text-like input (text, email, phone, URL, password, location): `left`, `center`
/// or `right` aligns the placeholder and the typed text. Anything else: nil, the field's own default (the reading
/// direction's start). Mirrors Android `InputTextAlign` and the console's `resolveInputTextAlign`.
enum InputTextAlign {
    static func resolve(_ fc: [String: Any]?) -> String? {
        guard let raw = fc?["input_text_align"] as? String else { return nil }
        return ["left", "center", "right"].contains(raw) ? raw : nil
    }

    /// The `UITextField` alignment for a resolved value; nil keeps `.natural`.
    static func ns(_ resolved: String?) -> NSTextAlignment {
        switch resolved {
        case "left": return .left
        case "center": return .center
        case "right": return .right
        default: return .natural
        }
    }

    /// The same, read straight off a block's `field_config`.
    static func ns(block fc: [String: AnyCodable]?) -> NSTextAlignment {
        ns(resolve(fc?.mapValues { $0.value }))
    }
}

/// `field_config.text_transform` on a text input: `uppercase` / `lowercase` applied to what the user types (the stored
/// answer and what the field shows). Anything else: the text as typed.
enum InputTextTransform {
    static func apply(_ text: String, _ mode: Any?) -> String {
        switch mode as? String {
        case "uppercase": return text.uppercased()
        case "lowercase": return text.lowercased()
        default: return text
        }
    }
}

/// Whether an option badge is drawn as a tab flush with the card's top-trailing corner (`badge.position: "corner_tab"`,
/// ): no offset, the card's corner radius on its top-trailing corner, 8 on its bottom-leading one, square elsewhere.
enum OptionBadgeLook {
    static func isCornerTab(_ position: String?) -> Bool { position == "corner_tab" }
}

/// A rectangle with its own radius per corner (iOS 16 has no `UnevenRoundedRectangle`).
struct CornerTabShape: Shape {
    let topTrailing: CGFloat
    let bottomLeading: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        let tt = min(topTrailing, r.width / 2, r.height / 2)
        let bl = min(bottomLeading, r.width / 2, r.height / 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - tt, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - tt, y: r.minY + tt), radius: tt, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + bl, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + bl, y: r.maxY - bl), radius: bl, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/**
 How a child of a horizontal `row` (no `column_ratios`) takes its width, from its `element_width` and the row's
 `row_child_fill` (default true): `fixed` (a px width, `"36"` or `"36px"`), `percent`, `hug` (`"auto"`: as wide as its
 content — an icon cell hugs its glyph), `fill` (`"fill"`, or unsized in a filling row: shares the remaining width)
 or `content` (unsized in a row that does not fill). An `auto` or px child used to share the row equally under
 `row_child_fill`, which squeezed the text beside a small icon to half the width.
 */
enum RowChildSizing {
    static func mode(_ elementWidth: String?, childFill: Bool) -> String {
        switch SizeValue.parse(elementWidth) {
        case .px?: return "fixed"
        case .percent?: return "percent"
        case .auto_?: return "hug"
        case .fill?: return "fill"
        case nil: return childFill ? "fill" : "content"
        }
    }

    /// Whether a child takes only the width its siblings leave: a content-sized (`content` / `hug`) `text`, `heading`
    /// or `rich_text`. SwiftUI's HStack already does this for text; Android has to say so (`Modifier.weight(fill =
    /// false)`), or a full-width text measured first leaves a button beside it 0 wide.
    static func yieldsWidth(_ type: String, mode: String) -> Bool {
        ["text", "heading", "rich_text"].contains(type) && (mode == "content" || mode == "hug")
    }
}

/**
 the `row_child_fill` a row draws with. Authored true / false keep their meaning. UNSET, a horizontal row (no
 `column_ratios`) whose children are only a small mark (an `icon`, or an `image` / `lottie` at most 64 pt wide or,
 unsized, at most 64 pt tall) and text (`text` / `heading` / `rich_text`), with at least one of each, is
 content-sized (false): an equal share drew a 24 pt icon in the left half and its label in the right half, ~140 pt
 apart. Every other unset row keeps the old default, true. Android `RowChildFill`, console `resolveRowChildFill`;
 shared fixture `dto_parsing/row_child_fill_default`.
 */
enum RowChildFill {
    static let smallMarkMax: Double = 64

    static func isSmallMark(_ c: ContentBlock) -> Bool {
        switch c.type {
        case .icon: return true
        case .image, .lottie: break
        default: return false
        }
        switch SizeValue.parse(c.element_width) {
        case .px(let w)?: return Double(w) <= smallMarkMax
        case .fill?, .percent?: return false
        case .auto_?, nil: break
        }
        let own = c.type == .lottie ? (c.lottie_width ?? c.lottie_height ?? c.height) : c.height
        guard let h = own else { return false }
        return h <= smallMarkMax
    }

    static func resolve(_ block: ContentBlock) -> Bool {
        if let authored = block.row_child_fill { return authored }
        if (block.row_direction ?? "horizontal") == "vertical" { return true }
        let ratios = (block.field_config?["column_ratios"]?.value as? String) ?? block.column_ratios ?? ""
        if !ratios.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        let kids = (block.children?.isEmpty == false ? block.children : nil) ?? block.stack_children ?? []
        guard kids.count >= 2 else { return true }
        let isText: (ContentBlock) -> Bool = { [.text, .heading, .rich_text].contains($0.type) }
        let onlyMarkAndText = kids.allSatisfy { isSmallMark($0) || isText($0) }
        return !(onlyMarkAndText && kids.contains(where: isSmallMark) && kids.contains(where: isText))
    }
}

/// A button label's font, from its own `font_size`, then `style.font_size`, then 17; `style.font_weight`, then 600;
/// `style.font_family`. With none of them authored it is `.body` semibold, as it always was. Android parity
/// (`ButtonBlock`: 17sp semibold merged with the style, the button's `font_size` winning).
enum ButtonLabelFont {
    static func resolve(style: TextStyleConfig?, fontSize: Double?) -> (family: String?, size: Double, weight: Int)? {
        let own = fontSize.flatMap { $0 > 0 ? $0 : nil }
        guard own != nil || style?.font_size != nil || style?.font_weight != nil || style?.font_family != nil else { return nil }
        return (style?.font_family, own ?? style?.font_size ?? 17, style?.font_weight ?? 600)
    }

    static func font(style: TextStyleConfig?, fontSize: Double?) -> Font {
        guard let r = resolve(style: style, fontSize: fontSize) else { return .body.weight(.semibold) }
        return FontResolver.font(family: r.family, size: r.size, weight: r.weight)
    }
}

/**
 A speech bubble's copy with its inline runs. A `**bold**` run is given the bubble's own font at bold weight as an
 explicit run font: the bubble's font is set with a weight, and a weighted font on the Text beats the markdown's
 bold intent, so the run drew regular.
 */
enum SpeechBubbleRuns {
    @available(iOS 15.0, *)
    static func attributed(_ text: String, linkColor: Color, boldFont: Font) -> AttributedString {
        var attr = MarkdownText.attributed(text, linkColor: linkColor, textColor: nil, underlineMarkers: false)
        for run in attr.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            attr[run.range].font = boldFont
        }
        return attr
    }

    /// Whether a run of the attributed copy is drawn bold (tests read it back).
    @available(iOS 15.0, *)
    static func boldRanges(_ attr: AttributedString) -> [String] {
        attr.runs.filter { $0.font != nil }.map { String(attr[$0.range].characters) }
    }
}

// MARK: - flows10 v12 — cards

/// a `carousel` block's page geometry. `field_config.peek` (0–120, default 0) narrows every page so that much
/// of the next one shows at the trailing edge; `field_config.spacing` (0–48, default 0) is the gap between pages;
/// `field_config.show_indicators: false` draws no dots. Unset keeps one full-width page and the dots. A page is
/// `width - peek - spacing` wide. Android `CarouselLook`, console `resolveCarouselLook`; shared fixture
/// `dto_parsing/block_look_carousel`.
enum CarouselLook {
    struct Resolved: Equatable {
        let peek: Double
        let spacing: Double
        let indicators: Bool
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        let ind = fc?["show_indicators"]
        let off = (ind as? Bool) == false || (ind as? String) == "false"
        return Resolved(
            peek: BlockLooks.number(fc?["peek"]).map { BlockLooks.clamp($0, 0, 120) } ?? 0,
            spacing: BlockLooks.number(fc?["spacing"]).map { BlockLooks.clamp($0, 0, 48) } ?? 0,
            indicators: !off
        )
    }

    /// The width one page takes in a carousel `width` wide.
    static func pageWidth(_ r: Resolved, width: CGFloat) -> CGFloat {
        max(width - CGFloat(r.peek + r.spacing), 1)
    }
}

/// a `timeline` block as a list of cards joined by a connector. `field_config.item_card_color` draws every item
/// on a card of that colour (`item_card_radius`, default 8, 0–40), the current item's card outlined 2pt in
/// `current_card_border_color`, a not-completed item's `icon` in its disc, and the connector between two cards in the
/// completed colour below a completed item. `field_config.line_width` (1–12, default 2) is the connector's thickness on
/// either layout. Unset keeps today's dots-and-line timeline. Android `TimelineLook`, console `resolveTimelineLook`;
/// shared fixture `dto_parsing/block_look_timeline`.
enum TimelineLook {
    struct Resolved: Equatable {
        let cardColor: String?
        let cardRadius: Double
        let currentBorderColor: String?
        let lineWidth: Double
        var cards: Bool { cardColor != nil }
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        Resolved(
            cardColor: BlockLooks.string(fc?["item_card_color"]),
            cardRadius: BlockLooks.number(fc?["item_card_radius"]).map { BlockLooks.clamp($0, 0, 40) } ?? 8,
            currentBorderColor: BlockLooks.string(fc?["current_card_border_color"]),
            lineWidth: BlockLooks.number(fc?["line_width"]).map { BlockLooks.clamp($0, 1, 12) } ?? 2
        )
    }
}

/// what a card-layout timeline item draws in its disc, in order: a completed item's check; else its `image_url` (any
/// non-blank value, trimmed) filling the disc, clipped to the circle; else its `icon` text; else the current item's
/// white dot; else nothing. Android `TimelineItemMarker`, console `resolveTimelineItemMarker`; shared fixture
/// `dto_parsing/block_look_timeline_marker`.
enum TimelineItemMarker: Equatable {
    case check
    case image(String)
    case icon(String)
    case dot
    case none

    static func resolve(status: String?, imageURL: String?, icon: String?) -> TimelineItemMarker {
        if status == "completed" { return .check }
        if let u = imageURL?.trimmingCharacters(in: .whitespacesAndNewlines), !u.isEmpty { return .image(u) }
        if let i = icon, !i.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .icon(i) }
        if status == "current" { return .dot }
        return .none
    }

    /// The fixture's spelling: `check`, `image:<url>`, `icon:<text>`, `dot`, `none`.
    var summary: String {
        switch self {
        case .check: return "check"
        case .image(let u): return "image:\(u)"
        case .icon(let i): return "icon:\(i)"
        case .dot: return "dot"
        case .none: return "none"
        }
    }
}

/// where one child of a `stack` sits: `field_config.stack_align` on the CHILD, one of nine places in the
/// spellings the stack's own `alignment` takes. It wins over the stack's alignment for that child only (a badge
/// top-left, a caption bottom-left and a lock glyph in the centre of one card). Unset or unknown: nil, and the child
/// sits where the stack puts it, as before. Android `StackPlace`, console `resolveStackPlace`; shared fixture
/// `dto_parsing/block_look_stack_place`.
enum StackPlace {
    static func resolve(_ fc: [String: Any]?) -> String? {
        guard let raw = BlockLooks.string(fc?["stack_align"]) else { return nil }
        switch raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "-", with: "_") {
        case "top_left", "topLeading", "top_leading": return "top_left"
        case "top", "top_center", "topCenter": return "top"
        case "top_right", "topTrailing", "top_trailing": return "top_right"
        case "left", "leading", "center_left": return "left"
        case "center", "centre": return "center"
        case "right", "trailing", "center_right": return "right"
        case "bottom_left", "bottomLeading", "bottom_leading": return "bottom_left"
        case "bottom", "bottom_center", "bottomCenter": return "bottom"
        case "bottom_right", "bottomTrailing", "bottom_trailing": return "bottom_right"
        default: return nil
        }
    }

    static func alignment(_ place: String) -> Alignment {
        switch place {
        case "top_left": return .topLeading
        case "top": return .top
        case "top_right": return .topTrailing
        case "left": return .leading
        case "right": return .trailing
        case "bottom_left": return .bottomLeading
        case "bottom": return .bottom
        case "bottom_right": return .bottomTrailing
        default: return .center
        }
    }
}

/// a tilted card and a layer that pops out of its corner. `field_config.rotation` (−45…45 degrees, default 0)
/// turns any block about its centre without moving its neighbours; `field_config.stack_offset_x` / `stack_offset_y`
/// (−200…200, default 0) nudge a STACK CHILD from its place, past the stack's edge if need be (a stack does not clip).
/// Unset keeps today's look. Android `BlockTransform`, console `resolveBlockTransform`; shared fixture
/// `dto_parsing/block_look_transform`.
enum BlockTransform {
    struct Resolved: Equatable {
        let rotation: Double
        let offsetX: Double
        let offsetY: Double
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        Resolved(
            rotation: BlockLooks.number(fc?["rotation"]).map { BlockLooks.clamp($0, -45, 45) } ?? 0,
            offsetX: BlockLooks.number(fc?["stack_offset_x"]).map { BlockLooks.clamp($0, -200, 200) } ?? 0,
            offsetY: BlockLooks.number(fc?["stack_offset_y"]).map { BlockLooks.clamp($0, -200, 200) } ?? 0
        )
    }
}

/// a date wheel's columns. `field_config.wheel_column_order` `dmy` / `mdy` / `ymd` fixes the order of the day,
/// month and year columns; unset (or anything else) keeps the locale's order (`DateWheelModel.dateColumns`).
/// `field_config.wheel_month_format: "full"` names the months in full; unset keeps the short names. Android
/// `DateWheelColumnsLook`, console `resolveDateWheelColumns`; shared fixture `dto_parsing/block_look_date_wheel_columns`.
enum DateWheelColumnsLook {
    struct Resolved: Equatable {
        let order: [DateWheelModel.Column]?
        let fullMonthNames: Bool
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        let raw = BlockLooks.string(fc?["wheel_column_order"])?.trimmingCharacters(in: .whitespaces).lowercased()
        let order: [DateWheelModel.Column]?
        switch raw {
        case "dmy": order = [.day, .month, .year]
        case "mdy": order = [.month, .day, .year]
        case "ymd": order = [.year, .month, .day]
        default: order = nil
        }
        let month = BlockLooks.string(fc?["wheel_month_format"])?.trimmingCharacters(in: .whitespaces).lowercased()
        return Resolved(order: order, fullMonthNames: month == "full")
    }
}

/// a select option's round radio drawn as an authored ring. `field_config.radio_size` (diameter, default 22,
/// clamped 12–40) and `field_config.radio_stroke_width` (default 2, clamped 0.5–6); once either is set the unselected
/// ring takes `radio_border_color` (default `#9CA3AF`) and a selected one is drawn in the option's fill colour (a ring
/// with a dot half its size; a disc with a check for multi-select or `radio_fill: "checkmark"`). Neither set: nil, the
/// radio as before. Android `RadioRingLook`, console `resolveRadioRing`; shared fixture `dto_parsing/block_look_radio_ring`.
enum RadioRingLook {
    struct Resolved: Equatable {
        let size: Double
        let stroke: Double
        let color: String
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved? {
        let size = BlockLooks.number(fc?["radio_size"])
        let stroke = BlockLooks.number(fc?["radio_stroke_width"])
        if size == nil && stroke == nil { return nil }
        return Resolved(
            size: size.map { BlockLooks.clamp($0, 12, 40) } ?? 22,
            stroke: stroke.map { BlockLooks.clamp($0, 0.5, 6) } ?? 2,
            color: BlockLooks.string(fc?["radio_border_color"]) ?? "#9CA3AF"
        )
    }
}

/// The ring `RadioRingLook` resolves: unselected, a ring in its colour; selected, a ring and a dot half its size in the
/// option's fill (single), or a filled disc with a white check (multi-select / `radio_fill: "checkmark"`).
struct RadioRingView: View {
    let look: RadioRingLook.Resolved
    let isSelected: Bool
    let check: Bool
    let fill: Color

    var body: some View {
        let size = CGFloat(look.size), stroke = CGFloat(look.stroke)
        ZStack {
            if isSelected && check {
                Circle().fill(fill)
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundColor(.white)
            } else {
                Circle().strokeBorder(isSelected ? fill : Color(hex: look.color), lineWidth: stroke)
                if isSelected { Circle().fill(fill).frame(width: size * 0.5, height: size * 0.5) }
            }
        }
        .frame(width: size, height: size)
        .accessibilityIdentifier(isSelected ? "select_indicator_authored_ring_selected" : "select_indicator_authored_ring")
    }
}

/// the inset between a styled row container's edge and its children. `field_config.row_padding` (0–48) sets it,
/// and an authored one also clips the children to the row's corner shape and draws its border over them, so a child
/// with its own fill runs flush to the card's edge. Unset: 12 inside a bordered row, else 0, unclipped (as before).
/// Android `RowPaddingLook`, console `resolveRowPadding`; shared fixture `dto_parsing/block_look_row_padding`.
enum RowPaddingLook {
    struct Resolved: Equatable {
        let padding: Double
        let clip: Bool
    }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        if let p = BlockLooks.number(fc?["row_padding"]) { return Resolved(padding: BlockLooks.clamp(p, 0, 48), clip: true) }
        return Resolved(padding: (BlockLooks.number(fc?["border_width"]) ?? 0) > 0 ? 12 : 0, clip: false)
    }
}

/// A styled row container's chrome (fill, blur, border) around its children, with `RowPaddingLook`'s inset. Unclipped,
/// the border is drawn under the children as it always was; an authored `row_padding` clips them to the corner shape
/// and draws the border over them.
struct RowContainerChrome: ViewModifier {
    let inset: RowPaddingLook.Resolved
    let corner: CGFloat
    let fill: Color?
    let fillOpacity: CGFloat
    let blur: Bool
    let borderWidth: CGFloat
    let borderColor: Color?
    /// How far the row's background reaches past it up and down (`background_bleed_top/_bottom`), given back to the
    /// children so only the fill grows: `renderBlock` pulls the box out by the same amount. Without it the
    /// row kept its height and the negative padding MOVED it, so a bottom-zone sheet bleeding to the edge dropped its
    /// content into the home-indicator area.
    var bleedTop: CGFloat = 0
    var bleedBottom: CGFloat = 0

    @ViewBuilder
    private var backdrop: some View {
        ZStack {
            if blur { RoundedRectangle(cornerRadius: corner).fill(.ultraThinMaterial) }
            if let fill { RoundedRectangle(cornerRadius: corner).fill(fill.opacity(fillOpacity)) }
            if !inset.clip, borderWidth > 0, let borderColor { RoundedRectangle(cornerRadius: corner).strokeBorder(borderColor, lineWidth: borderWidth) }
        }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if inset.clip {
            content
                .padding(CGFloat(inset.padding))
                .padding(.top, bleedTop)
                .padding(.bottom, bleedBottom)
                .background { backdrop }
                .clipShape(RoundedRectangle(cornerRadius: corner))
                .overlay {
                    if borderWidth > 0, let borderColor { RoundedRectangle(cornerRadius: corner).strokeBorder(borderColor, lineWidth: borderWidth) }
                }
        } else {
            content
                .padding(CGFloat(inset.padding))
                .padding(.top, bleedTop)
                .padding(.bottom, bleedBottom)
                .background { backdrop }
        }
    }
}

/// whether a markdown link is underlined: in an onboarding text block (`rich_text`, a `heading` with a link, an
/// `agreement`'s copy, read from `field_config.link_underline`) and a paywall `legal` section (`config.link_underline`).
/// `false` (or the string "false") draws the link in its colour with no underline; unset or anything else keeps today's
/// underlined link. `++text++` still underlines. Android `LinkUnderline`, console `resolveLinkUnderline`; shared fixture
/// `dto_parsing/link_underline`.
enum LinkUnderline {
    static func resolveValue(_ v: Any?) -> Bool {
        if let b = v as? Bool { return b }
        if let s = v as? String { return s != "false" }
        return true
    }

    static func resolve(_ fc: [String: Any]?) -> Bool { resolveValue(fc?["link_underline"]) }

    /// The block's own setting, from its decoded `field_config`.
    static func resolve(block: ContentBlock) -> Bool { resolve(block.field_config?.mapValues { $0.value }) }
}

/// the space between a stacked select option's radio / checkbox and the next thing in its row, on the side the
/// indicator sits. `field_config.option_indicator_gap` in points, clamped 0–40. Unset: nil, the row's own spacing as
/// before. Android `OptionIndicatorGapLook`, console `resolveOptionIndicatorGap`; shared fixture
/// `dto_parsing/block_look_option_indicator_gap`.
enum OptionIndicatorGapLook {
    static func resolve(_ fc: [String: Any]?) -> Double? {
        BlockLooks.number(fc?["option_indicator_gap"]).map { BlockLooks.clamp($0, 0, 40) }
    }
}

/// an `agreement` block's checkbox size, corner and consent text size. `field_config.checkbox_size` in points, clamped
/// 16–40 (unset 22); `field_config.checkbox_corner_radius` in points, clamped 0 to half the side (unset 6); `field_config.agreement_font_size` in points, clamped 10–24 (unset nil: the footnote style as
/// before). The single consent and every row of `consents`. Android `AgreementLook`, console `resolveAgreementLook`;
/// shared fixture `dto_parsing/block_look_agreement`.
struct AgreementLook: Equatable {
    let checkboxRadius: Double
    let fontSize: Double?
    var checkboxSize: Double = 22

    static func resolve(_ fc: [String: Any]?) -> AgreementLook {
        let size = BlockLooks.number(fc?["checkbox_size"]).map { BlockLooks.clamp($0, 16, 40) } ?? 22
        return AgreementLook(
            checkboxRadius: min(BlockLooks.number(fc?["checkbox_corner_radius"]).map { max(0, $0) } ?? 6, size / 2),
            fontSize: BlockLooks.number(fc?["agreement_font_size"]).map { BlockLooks.clamp($0, 10, 24) },
            checkboxSize: size
        )
    }

    static func resolve(block: ContentBlock) -> AgreementLook { resolve(block.field_config?.mapValues { $0.value }) }

    /// The consent copy's font: the authored size, else the footnote style the block always used.
    var font: Font { fontSize.map { Font.system(size: CGFloat($0)) } ?? .footnote }
}

/// the weight of the row in a `date_wheel_picker`'s band: `field_config.wheel_selected_font_weight`, a CSS-style
/// weight rounded to the nearest 100 and clamped 100–900. Unset: nil, the row stays bold as before. Android
/// `DateWheelWeightLook`, console `resolveDateWheelSelectedWeight`; shared fixture `dto_parsing/block_look_date_wheel_weight`.
enum DateWheelWeightLook {
    static func resolve(_ fc: [String: Any]?) -> Int? {
        BlockLooks.number(fc?["wheel_selected_font_weight"]).map { Int(BlockLooks.clamp(($0 / 100).rounded() * 100, 100, 900)) }
    }

    /// A CSS weight as UIKit's.
    static func uiWeight(_ w: Int) -> UIFont.Weight {
        switch w {
        case ..<150: return .ultraLight
        case ..<250: return .thin
        case ..<350: return .light
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        case ..<750: return .bold
        case ..<850: return .heavy
        default: return .black
        }
    }
}

/// where a `rating` block's stars and label sit inside the block: its `horizontal_align` (`left` / `leading` /
/// `start` → leading, `right` / `trailing` / `end` → trailing), else centred as before. Android `RatingAlignLook`,
/// console `resolveRatingAlignment`; shared fixture `dto_parsing/block_look_rating_align`.
enum RatingAlignLook {
    static func resolve(_ horizontalAlign: String?) -> String {
        switch horizontalAlign?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "left", "leading", "start": return "leading"
        case "right", "trailing", "end": return "trailing"
        default: return "center"
        }
    }

    static func horizontal(_ horizontalAlign: String?) -> HorizontalAlignment {
        switch resolve(horizontalAlign) {
        case "leading": return .leading
        case "trailing": return .trailing
        default: return .center
        }
    }
}

/// the diameter of a round indicator's unselected disc (`radio_unselected_fill_color`): the authored ring's size
/// (`RadioRingLook`) so disc and selected ring match, else 22 as before; nil when no unselected fill is authored. Android
/// `RadioDiscLook`, console `resolveRadioDiscSize`; shared fixture `dto_parsing/block_look_radio_disc`.
enum RadioDiscLook {
    static func size(_ fc: [String: Any]?) -> Double? {
        guard BlockLooks.string(fc?["radio_unselected_fill_color"]) != nil else { return nil }
        return RadioRingLook.resolve(fc)?.size ?? 22
    }
}

/// a `date_wheel_picker`'s rows on a drum: `field_config.wheel_row_height` (points, 24–60; nil keeps 38) and
/// `field_config.wheel_row_angle` (degrees per row, 0–30; 0 keeps the flat wheel). A row `d` rows from the band is drawn
/// R·sin(d·angle) from it (R = row height / angle in radians), scaled by cos(d·angle); at 90° or more it is not drawn.
/// Android `WheelCurveLook`, console `resolveWheelCurve` / `wheelRowTransform`; shared fixture
/// `dto_parsing/block_look_wheel_curve`.
enum WheelCurveLook {
    struct Transform: Equatable { let offset: Double; let scale: Double; let visible: Bool }

    static func rowHeight(_ fc: [String: Any]?) -> Double? {
        BlockLooks.number(fc?["wheel_row_height"]).map { BlockLooks.clamp($0, 24, 60) }
    }

    static func angle(_ fc: [String: Any]?) -> Double {
        BlockLooks.number(fc?["wheel_row_angle"]).map { BlockLooks.clamp($0, 0, 30) } ?? 0
    }

    static func transform(d: Double, rowHeight: Double, angle: Double) -> Transform {
        guard angle > 0 else { return Transform(offset: 0, scale: 1, visible: true) }
        let a = angle * .pi / 180
        let theta = d * a
        guard abs(theta) < .pi / 2 else { return Transform(offset: 0, scale: 0, visible: false) }
        return Transform(offset: rowHeight / a * sin(theta) - d * rowHeight, scale: cos(theta), visible: true)
    }
}

/// where a grid `input_select` tile's content sits up and down a tile taller than it
/// (`field_config.grid_cell_vertical_alignment`: `top` | `center` | `bottom`). Unset or anything else is `center`, as iOS
/// always drew it; the console and Android now draw the same default. Android `GridCellVerticalAlignment`, console
/// `resolveGridCellVerticalAlignment`; shared fixture `dto_parsing/block_look_grid_cell_vertical_alignment`.
enum GridCellVerticalAlignment {
    static func resolve(_ fc: [String: Any]?) -> String {
        let v = ((fc?["grid_cell_vertical_alignment"] as? String) ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        return v == "top" || v == "bottom" ? v : "center"
    }

    static func vertical(_ fc: [String: Any]?) -> VerticalAlignment {
        switch resolve(fc) {
        case "top": return .top
        case "bottom": return .bottom
        default: return .center
        }
    }
}

/// a `date_wheel_picker`'s selection band and columns. `field_config.wheel_band_shape: "capsule"` rounds the band
/// to half the row pitch; anything else keeps radius 8. `field_config.wheel_column_layout: "packed"` sizes each column to
/// its widest value (`sizer`) at the wheel's font size and band weight, `field_config.wheel_column_gap` (0–80, default 24)
/// apart, the group centred; anything else keeps today's even columns. Android `WheelLayoutLook`, console
/// `resolveWheelLayout`; shared fixture `dto_parsing/block_look_wheel_layout`.
/// `field_config.wheel_band_color`: the date wheel's selection band in that colour, drawn as authored (its own
/// alpha); absent, blank or not a string = nil, the highlight at `DateWheelBand.opacity` (today's look). Android
/// `WheelBandColorLook`, console `resolveWheelBandColor`; shared fixture `dto_parsing/block_look_wheel_band_color`.
enum WheelBandColorLook {
    static func resolve(_ fc: [String: Any]?) -> String? {
        guard let v = BlockLooks.string(fc?["wheel_band_color"])?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return nil }
        return v
    }
}

enum WheelLayoutLook {
    struct Look: Equatable {
        let capsule: Bool
        let packed: Bool
        let gap: Double
    }

    static let roundedRadius: Double = 8
    static let defaultGap: Double = 24

    static func resolve(_ fc: [String: Any]?) -> Look {
        let shape = BlockLooks.string(fc?["wheel_band_shape"])?.trimmingCharacters(in: .whitespaces).lowercased()
        let layout = BlockLooks.string(fc?["wheel_column_layout"])?.trimmingCharacters(in: .whitespaces).lowercased()
        let gap = BlockLooks.number(fc?["wheel_column_gap"]).map { BlockLooks.clamp($0, 0, 80) } ?? defaultGap
        return Look(capsule: shape == "capsule", packed: layout == "packed", gap: gap)
    }

    static func bandRadius(_ look: Look, rowHeight: Double) -> Double {
        look.capsule ? rowHeight / 2 : roundedRadius
    }

    /// The text a packed column is measured by: "0000" for the year, "00" for the day, hour and minute (system digits are
    /// equal width); nil for the month and AM/PM columns, which measure their own widest label.
    static func sizer(_ column: String) -> String? {
        switch column {
        case "year": return "0000"
        case "day", "hour", "minute": return "00"
        default: return nil
        }
    }
}

/// a `date_wheel_picker`'s band row and the drum's squash. `field_config.wheel_selected_font_size` (points, a number
/// or numeric string, clamped 10–48) is the font size of the row in the band; nil keeps every row at `font_size`.
/// `field_config.wheel_row_scale: "vertical"` (trimmed, any case) squashes rows on a curved drum only vertically, so the
/// edge rows keep their width; anything else keeps the uniform shrink. Android `WheelRowLook`, console `resolveWheelRows` /
/// `wheelRowScaleX`; shared fixture `dto_parsing/block_look_wheel_rows`.
enum WheelRowLook {
    struct Look: Equatable { let selectedFontSize: Double?; let verticalOnly: Bool }

    static func resolve(_ fc: [String: Any]?) -> Look {
        let raw = (fc?["wheel_row_scale"] as? String)?.trimmingCharacters(in: .whitespaces).lowercased()
        return Look(selectedFontSize: BlockLooks.number(fc?["wheel_selected_font_size"]).map { BlockLooks.clamp($0, 10, 48) },
                    verticalOnly: raw == "vertical")
    }

    /// The horizontal scale of a row the drum scales by `scale`: 1 when the squash is vertical only.
    static func scaleX(_ look: Look, scale: Double) -> Double { look.verticalOnly ? 1 : scale }
}

/// an `orbiting_icons` loader item's `icon`: an all-ASCII value is an SF Symbol NAME (`sparkles`, `heart.fill`), drawn as
/// its glyph (nothing when there is no such symbol); any other value is text, an emoji. Android `OrbitIcon`; shared
/// fixture `dto_parsing/block_look_orbit_icon`.
enum OrbitIcon {
    static func kind(_ icon: String?) -> String {
        guard let icon, !icon.isEmpty else { return "none" }
        return icon.allSatisfy({ $0.isASCII }) ? "symbol" : "text"
    }
}

/// an `orbiting_icons` loader's spacing and ring. `field_config.progress_line_gap` (points, a number or numeric
/// string, clamped 20–120, default 20) is the space between the progress line and the orbit; the caption stays
/// `stackSpacing` below the orbit, so the two can differ. `field_config.ring_opacity` (0–1, default 0.5) is the orbit
/// ring's opacity. Android `OrbitSpacing`, console `resolveOrbitSpacing`; shared fixture `dto_parsing/block_look_orbit_spacing`.
enum OrbitSpacing {
    static let stackSpacing: Double = 20
    struct Resolved: Equatable { let lineGap: Double; let ringOpacity: Double }

    static func resolve(_ fc: [String: Any]?) -> Resolved {
        Resolved(lineGap: BlockLooks.number(fc?["progress_line_gap"]).map { BlockLooks.clamp($0, stackSpacing, 120) } ?? stackSpacing,
                 ringOpacity: BlockLooks.number(fc?["ring_opacity"]).map { BlockLooks.clamp($0, 0, 1) } ?? 0.5)
    }
}

/// a segmented `progress_bar`'s fill and track. `field_config.segment_fill: "proportional"` fills the segments
/// continuously to `fraction` — `progress_value` (0–1, or 0–100 when above 1; clamped) when set, else `filled / total` —
/// so the fill can end part-way through a segment; anything else fills whole segments, as before.
/// `field_config.segment_track_shape: "capsule"` rounds only the track's two outer ends (half the bar height) and leaves
/// every inner segment end square; anything else rounds each segment by `corner_radius`, as before. Android
/// `SegmentedBarLook`, console `resolveSegmentedBar`; shared fixture `dto_parsing/block_look_segmented_bar`.
enum SegmentedBarLook {
    struct Look: Equatable {
        let proportional: Bool
        let capsule: Bool
        let fraction: Double
    }

    static func resolve(_ fc: [String: Any]?, progressValue: Any?, filled: Int, total: Int) -> Look {
        let proportional = BlockLooks.string(fc?["segment_fill"])?.trimmingCharacters(in: .whitespaces).lowercased() == "proportional"
        let capsule = BlockLooks.string(fc?["segment_track_shape"])?.trimmingCharacters(in: .whitespaces).lowercased() == "capsule"
        let fraction: Double
        if !proportional {
            fraction = total > 0 ? BlockLooks.clamp(Double(min(filled, total)) / Double(total), 0, 1) : 0
        } else if let pv = BlockLooks.number(progressValue) {
            fraction = BlockLooks.clamp(pv > 1 ? pv / 100 : pv, 0, 1)
        } else {
            fraction = total > 0 ? BlockLooks.clamp(Double(filled) / Double(total), 0, 1) : 0
        }
        return Look(proportional: proportional, capsule: capsule, fraction: fraction)
    }

    /// How much of segment `index` (0-based, of `total`) is filled, 0–1. Whole segments unless proportional. With
    /// `weights`, a proportional fill runs over the weighted track: segment `index` holds `fraction × sum − (weights before
    /// it)` of its own weight.
    static func fill(_ look: Look, index: Int, total: Int, filled: Int, weights: [Double]? = nil) -> Double {
        guard look.proportional else { return index < filled ? 1 : 0 }
        if let w = weights {
            let before = w.prefix(index).reduce(0, +)
            return BlockLooks.clamp((look.fraction * w.reduce(0, +) - before) / w[index], 0, 1)
        }
        return BlockLooks.clamp(look.fraction * Double(total) - Double(index), 0, 1)
    }

    /// `field_config.segment_weights`: one positive number (or numeric string) per segment, each segment's share of the
    /// track proportional to its weight; the count is then the number of weights. Entries that are not positive numbers
    /// are dropped; fewer than 2 kept (or not an array) is nil and the track keeps `total_segments` equal parts. At most
    /// 50. Android `SegmentedBarLook.weights`, console `resolveSegmentWeights`; shared fixture
    /// `dto_parsing/block_look_segment_weights`.
    static func weights(_ fc: [String: Any]?) -> [Double]? {
        guard let raw = fc?["segment_weights"] as? [Any] else { return nil }
        var out: [Double] = []
        for v in raw {
            if let n = BlockLooks.number(v), n > 0 { out.append(n) }
            if out.count >= 50 { break }
        }
        return out.count >= 2 ? out : nil
    }
}

/**
 The fixed icon column of a left-aligned sign-in block (`button_text_align: "leading"`): as wide as its widest drawn glyph,
 so every label starts on one line. Each glyph sits centred in it, and a button with no glyph leaves it empty. `gap` is the
 space to the label for a provider that sets no `icon_spacing`: 10 when a Facebook mark is in the block (its clear space),
 else nil and this surface keeps its own. Android `SocialIconColumn`, console `resolveSocialIconColumn`; fixture
 `dto_parsing/block_look_social_icon_column`.
 */
struct SocialIconColumn: Equatable {
    let width: Double
    let gap: Double?

    /// A sign-in button's glyph width in points; nil when it draws none. `chip` = the white disc a coloured Google mark sits on.
    private static func glyphWidth(_ p: SocialProviderConfig, chip: Bool) -> Double? {
        if p.show_icon == false { return nil }
        let size: Double? = SocialIconSizeLook.resolve(p.icon_size?.value)
        if let url = p.icon_url, !url.trimmingCharacters(in: .whitespaces).isEmpty { return size ?? 20 }
        let type: String = (p.type ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        switch type {
        case "facebook": return size ?? 20
        case "google": return (size ?? 18) + (chip ? 6 : 0)
        case "apple": return size ?? 18
        case "email": return p.show_icon == true ? (size ?? 20) : nil
        default: return nil
        }
    }

    /// Nil = no button draws a glyph, so there is no column.
    static func resolve(_ providers: [SocialProviderConfig], chip: (SocialProviderConfig) -> Bool) -> SocialIconColumn? {
        let widths: [Double] = providers.compactMap { glyphWidth($0, chip: chip($0)) }
        guard let width = widths.max() else { return nil }
        let meta: Bool = providers.contains { p in
            let type: String = (p.type ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            guard type == "facebook", glyphWidth(p, chip: false) != nil, (p.icon_url ?? "").isEmpty else { return false }
            return SocialIconSpacingLook.resolve(p.icon_spacing?.value) == nil
        }
        return SocialIconColumn(width: width, gap: meta ? 10 : nil)
    }
}
