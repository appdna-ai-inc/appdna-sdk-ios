import SwiftUI

/// The `input_slider` "headline" style: the value drawn large above the track ("1.0 kg") and up to three stop icons
/// over the track, the one nearest the value highlighted. Keys under `field_config`: `slider_style: "headline"`,
/// `value_font_size` (24–72, default 36), `value_color`, `stop_icons` (emoji / symbol strings or IconRefs, ≤ 3),
/// `stop_icon_active_color` (default: the fill colour; the others draw at 35% opacity). Android `SliderHeadline` and
/// console `src/lib/slider-headline.ts` are the same rules, pinned by `dto_parsing/slider_headline`.
/// a stop may be an image, `{ "image_url": "…" }` (non-blank, trimmed; an `IconReference` of library `image`
/// whose name is the URL), drawn at the stop size as authored, never tinted; `stop_icon_inactive_opacity` (0–1, unset
/// 0.35) is the other stops' opacity.
enum SliderHeadline {
    static let defaultSize: Double = 36
    static let stopIconSize: CGFloat = 32
    static let inactiveOpacity: Double = 0.35
    /// the layout height of a headline slider's track, as the console lays it out: the track itself. The thumb overhangs it.
    static let trackHeight: CGFloat = 4
    /// the space between the row above the track and the track (`space-y-3` in the console).
    static let trackGap: CGFloat = 12
    /// the touch area's least height, centred on the track and taking no layout.
    static let touchHeight: CGFloat = 44

    static func isHeadline(_ fc: [String: Any]?) -> Bool { (fc?["slider_style"] as? String) == "headline" }

    static func valueFontSize(_ fc: [String: Any]?) -> Double {
        let v = fc?["value_font_size"]
        if v is Bool { return defaultSize }
        if let d = v as? Double, d.isFinite { return min(72, max(24, d)) }
        if let i = v as? Int { return min(72, max(24, Double(i))) }
        return defaultSize
    }

    /// The value's line height: the font size itself (the console's `leading-none`), so the big value adds no leading
    /// above the stop icons. Android `SliderHeadline.valueLineHeight`; fixture `dto_parsing/slider_headline_value_line`.
    static func valueLineHeight(_ fc: [String: Any]?) -> Double { valueFontSize(fc) }

    /// The kept stops: a non-blank string, or an object with a string `library` and a non-blank `name`; the first 3.
    static func stopIcons(_ fc: [String: Any]?) -> [IconReference] {
        var out: [IconReference] = []
        for e in (fc?["stop_icons"] as? [Any]) ?? [] {
            if let s = (e as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                let first = s.unicodeScalars.first
                let isEmoji = first?.properties.isEmojiPresentation == true || first?.properties.generalCategory == .otherSymbol
                out.append(IconReference(library: isEmoji ? "emoji" : "sf-symbols", name: s))
            } else if let o = e as? [String: Any], let url = (o["image_url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
                out.append(IconReference(library: "image", name: url))
            } else if let o = e as? [String: Any], let lib = o["library"] as? String,
                      let name = (o["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                out.append(IconReference(library: lib, name: name))
            }
            if out.count >= 3 { break }
        }
        return out
    }

    /// the inactive stops' opacity: `stop_icon_inactive_opacity` (a number) clamped 0–1; unset 0.35.
    static func inactiveStopOpacity(_ fc: [String: Any]?) -> Double {
        let v = fc?["stop_icon_inactive_opacity"]
        if v is Bool { return inactiveOpacity }
        if let d = v as? Double, d.isFinite { return min(1, max(0, d)) }
        if let i = v as? Int { return min(1, max(0, Double(i))) }
        return inactiveOpacity
    }

    /// the stop glyph box: `stop_icon_size` (points, a number or numeric string) clamped 16–72; else 32.
    static func stopSize(_ fc: [String: Any]?) -> CGFloat {
        guard let n = geoNum(fc?["stop_icon_size"]), n > 0 else { return stopIconSize }
        return CGFloat(min(72, max(16, n)))
    }

    /// `slider_track_inset`: the track (and its thumb) inset from each side, points, clamped 0–80; else 0.
    static func trackInset(_ fc: [String: Any]?) -> CGFloat {
        guard let n = geoNum(fc?["slider_track_inset"]), n > 0 else { return 0 }
        return CGFloat(min(80, n))
    }

    /// `slider_thumb_size`: the thumb's diameter, points (a number or numeric string), clamped 12–48; else nil (the
    /// slider's own 24-point thumb). Console `sliderThumbSize`, Android `SliderHeadline.thumbSize`.
    static func thumbSize(_ fc: [String: Any]?) -> CGFloat? {
        guard let n = geoNum(fc?["slider_thumb_size"]), n > 0 else { return nil }
        return CGFloat(min(48, max(12, n)))
    }

    /// The thumb's drop shadow, the shape of a button's (`ButtonShadowLook`): `slider_thumb_shadow_color` turns it on;
    /// `slider_thumb_shadow_blur` (a CSS blur, 0–40, unset 8; drawn as a radius of `blur / 2`), `slider_thumb_shadow_x` /
    /// `slider_thumb_shadow_y` (-20–20, unset 0 / 2). No colour: nil, the slider's own faint shadow. Console
    /// `sliderThumbShadow`, Android `SliderHeadline.thumbShadow`; shared fixture `dto_parsing/slider_headline_thumb`.
    static func thumbShadow(_ fc: [String: Any]?) -> ButtonShadowLook? {
        guard let raw = fc?["slider_thumb_shadow_color"] as? String else { return nil }
        let color = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !color.isEmpty else { return nil }
        func n(_ k: String, _ d: Double, _ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, geoNum(fc?[k]) ?? d)) }
        return ButtonShadowLook(color: color, blur: n("slider_thumb_shadow_blur", 8, 0, 40),
                                x: n("slider_thumb_shadow_x", 0, -20, 20), y: n("slider_thumb_shadow_y", 2, -20, 20))
    }

    private static func geoNum(_ v: Any?) -> Double? {
        if v is Bool { return nil }
        if let d = v as? Double, d.isFinite { return d }
        if let i = v as? Int { return Double(i) }
        if let s = (v as? String)?.trimmingCharacters(in: .whitespaces), let d = Double(s), d.isFinite { return d }
        return nil
    }

    /// Which of `count` stops is nearest `value`: floor(frac × (count − 1) + 0.5), frac clamped 0…1.
    static func activeStop(value: Double, min lo: Double, max hi: Double, count: Int) -> Int {
        guard count > 1 else { return 0 }
        let frac = hi > lo ? Swift.min(1, Swift.max(0, (value - lo) / (hi - lo))) : 0
        return Int((frac * Double(count - 1) + 0.5).rounded(.down))
    }

    /// One decimal for a fractional step, else floor(value + 0.5); then the unit as authored.
    static func valueText(_ value: Double, step: Double, unit: String?) -> String {
        let fractional = step > 0 && step.truncatingRemainder(dividingBy: 1) != 0
        let n = fractional ? String(format: "%.1f", value) : "\(Int((value + 0.5).rounded(.down)))"
        return n + (unit ?? "")
    }
}
