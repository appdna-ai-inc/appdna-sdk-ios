import SwiftUI

/*
 the chrome tokens an in-app message and a survey draw.

 Every chrome colour (option card fill and stroke, the selected stroke and fill, the INK-2 caption
 colour, the progress track and fill, the close disc) is DERIVED from the surface's own background,
 ink and accent unless the author set an override. Nothing is a hard-coded grey, white or red.

 One pure function, held identical on iOS, Android (`SurfaceChrome.resolve`) and the console preview
 (`resolveSurfaceChrome`) by `sdk-shared-fixtures/dto_parsing/surface_chrome_tokens.fixture.json`.
 Change the arithmetic in all three, and the fixture, together.
*/

/// The resolved tokens. Colours are `#RRGGBB` uppercase; numbers are points.
struct SurfaceChromeTokens: Equatable {
    let surface: String
    let stroke: String
    let strokeWidth: Double
    let selectedStroke: String
    let selectedStrokeWidth: Double
    let selectedFill: String
    let ink2: String
    let progressTrack: String
    let progressFill: String
    let ctaHeight: Double
    let closeTarget: Double
    let closeDisc: String
    /// the free-text field (a survey's `theme.input_*`, each derived when unset).
    var inputFill: String = "#FFFFFF"
    var inputStroke: String = "#DBDCDF"
    var inputStrokeWidth: Double = 1
    var inputFocusStroke: String = "#6366F1"
    var inputFocusStrokeWidth: Double = 2
    /// nil = the surface's own text colour (what the field drew before).
    var inputInk: String? = nil
    var inputPlaceholder: String = "#6B7280"
    var inputRadius: Double = 12

    /// The fixture's shape: the same keys the TypeScript resolver returns.
    var dictionary: [String: Any] {
        [
            "surface": surface, "stroke": stroke, "strokeWidth": strokeWidth,
            "selectedStroke": selectedStroke, "selectedStrokeWidth": selectedStrokeWidth,
            "selectedFill": selectedFill, "ink2": ink2, "progressTrack": progressTrack,
            "progressFill": progressFill, "ctaHeight": ctaHeight, "closeTarget": closeTarget,
            "closeDisc": closeDisc,
            "inputFill": inputFill, "inputStroke": inputStroke, "inputStrokeWidth": inputStrokeWidth,
            "inputFocusStroke": inputFocusStroke, "inputFocusStrokeWidth": inputFocusStrokeWidth,
            "inputInk": inputInk.map { $0 as Any } ?? NSNull(), "inputPlaceholder": inputPlaceholder, "inputRadius": inputRadius,
        ]
    }

    var surfaceColor: Color { Color(hex: surface) }
    var strokeColor: Color { Color(hex: stroke) }
    var selectedStrokeColor: Color { Color(hex: selectedStroke) }
    var selectedFillColor: Color { Color(hex: selectedFill) }
    var ink2Color: Color { Color(hex: ink2) }
    var progressTrackColor: Color { Color(hex: progressTrack) }
    var progressFillColor: Color { Color(hex: progressFill) }
    var closeDiscColor: Color { Color(hex: closeDisc) }
    var inputFillColor: Color { Color(hex: inputFill) }
    var inputStrokeColor: Color { Color(hex: inputStroke) }
    var inputFocusStrokeColor: Color { Color(hex: inputFocusStroke) }
    var inputPlaceholderColor: Color { Color(hex: inputPlaceholder) }
}

enum SurfaceChrome {
    typealias RGB = (r: Int, g: Int, b: Int)

    static let fallbackBackground = "#FFFFFF"
    static let fallbackText = "#111827"
    static let fallbackAccent = "#6366F1"

    /// `#RGB`, `#RRGGBB`, `#RRGGBBAA` (CSS order; alpha ignored), `#` optional, any case. Anything else → nil.
    static func parse(_ raw: String?) -> RGB? {
        guard var h = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        if h.hasPrefix("#") { h.removeFirst() }
        guard !h.isEmpty, h.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        else if h.count == 8 { h = String(h.prefix(6)) }
        else if h.count != 6 { return nil }
        guard let v = Int(h, radix: 16) else { return nil }
        return ((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF)
    }

    /// Per sRGB channel `floor(a + (b - a) * t + 0.5)`, clamped 0…255; `t` is the share of `b`.
    static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
        func ch(_ x: Int, _ y: Int) -> Int {
            let v = Int((Double(x) + Double(y - x) * t + 0.5).rounded(.down))
            return min(255, max(0, v))
        }
        return (ch(a.r, b.r), ch(a.g, b.g), ch(a.b, b.b))
    }

    static func hex(_ c: RGB) -> String { String(format: "#%02X%02X%02X", c.r, c.g, c.b) }

    /// WCAG relative luminance and contrast, for the secondary ink below.
    static func luminance(_ c: RGB) -> Double {
        func ch(_ v: Int) -> Double {
            let s = Double(v) / 255
            return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b)
    }
    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// The secondary ink (captions, scale end labels, "Not now"): the text mixed 40% toward the background, unless
    /// that falls below WCAG AA (4.5:1) on it; then the mix steps back toward the text in 5% steps until it clears,
    /// down to the text itself. A near-black brand ink measured 4.39:1 at 40%. Same arithmetic in the console and on
    /// Android (`secondaryInk`), held by the shared fixture `dto_parsing/surface_chrome_tokens`.
    static let secondaryInkMix = 0.4
    static let secondaryInkMinContrast = 4.5
    static func secondaryInk(_ T: RGB, _ B: RGB) -> RGB {
        var step = Int((secondaryInkMix * 20).rounded())
        while step >= 0 {
            let c = mix(T, B, Double(step) / 20)
            if contrast(c, B) >= secondaryInkMinContrast { return c }
            step -= 1
        }
        return T
    }

    /// `mix` on hex strings, for callers outside the token set (the onboarding progress track).
    static func mixHex(_ a: String?, _ b: String?, _ t: Double, fallbackA: String, fallbackB: String) -> String {
        hex(mix(parse(a) ?? parse(fallbackA)!, parse(b) ?? parse(fallbackB)!, t))
    }

    static func resolve(
        background: String?,
        text: String?,
        accent: String?,
        optionStrokeColor: String? = nil,
        optionStrokeWidth: Double? = nil,
        optionSelectedColor: String? = nil,
        progressTrackColor: String? = nil,
        progressFillColor: String? = nil,
        ctaHeight: Double? = nil,
        inputBackgroundColor: String? = nil,
        inputBorderColor: String? = nil,
        inputBorderWidth: Double? = nil,
        inputFocusColor: String? = nil,
        inputTextColor: String? = nil,
        inputPlaceholderColor: String? = nil,
        inputCornerRadius: Double? = nil
    ) -> SurfaceChromeTokens {
        let B = parse(background) ?? (255, 255, 255)
        let T = parse(text) ?? (17, 24, 39)
        let A = parse(accent) ?? (99, 102, 241)
        let stroke = parse(optionStrokeColor) ?? mix(T, B, 0.85)
        let rawWidth = optionStrokeWidth.flatMap { $0.isFinite ? $0 : nil } ?? 1
        let strokeWidth = min(4, max(0, rawWidth))
        let selected = parse(optionSelectedColor) ?? A
        let rawCta = ctaHeight.flatMap { $0.isFinite ? $0 : nil } ?? Double(RenderDefaults.surfaceCtaHeight)
        let cta = min(Double(RenderDefaults.surfaceCtaMaxHeight), max(Double(RenderDefaults.surfaceCtaMinHeight), rawCta))
        // the free-text field: width clamps 0…4 (focused never under 2), radius 0…32; a bad ink is the surface's.
        let inWidth = inputBorderWidth.flatMap { $0.isFinite ? min(4, max(0, $0)) : nil }
        let inRadius = inputCornerRadius.flatMap { $0.isFinite ? min(32, max(0, $0)) : nil } ?? 12
        return SurfaceChromeTokens(
            surface: hex(mix(B, T, 0.06)),
            stroke: hex(stroke),
            strokeWidth: strokeWidth,
            selectedStroke: hex(selected),
            selectedStrokeWidth: max(2, strokeWidth),
            selectedFill: hex(mix(selected, B, 0.85)),
            ink2: hex(secondaryInk(T, B)),
            progressTrack: hex(parse(progressTrackColor) ?? mix(T, B, 0.88)),
            progressFill: hex(parse(progressFillColor) ?? A),
            ctaHeight: cta,
            closeTarget: Double(RenderDefaults.surfaceCloseTarget),
            closeDisc: hex(mix(B, T, 0.08)),
            inputFill: hex(parse(inputBackgroundColor) ?? mix(B, T, 0.06)),
            inputStroke: hex(parse(inputBorderColor) ?? stroke),
            inputStrokeWidth: inWidth ?? 1,
            inputFocusStroke: hex(parse(inputFocusColor) ?? selected),
            inputFocusStrokeWidth: max(2, inWidth ?? strokeWidth),
            inputInk: parse(inputTextColor).map(hex),
            inputPlaceholder: hex(parse(inputPlaceholderColor) ?? mix(T, B, 0.4)),
            inputRadius: inRadius
        )
    }
}

// MARK: - The close control both message and survey surfaces draw

/// A 44×44 hit target holding a 30pt disc and a 14pt ✕ glyph. Over a hero the disc is
/// black at 40% and the glyph white; otherwise the disc is `closeDisc` and the glyph the surface ink.
/// `plain` drops the disc and keeps the target.
struct SurfaceCloseButton: View {
    let tokens: SurfaceChromeTokens
    let ink: Color
    var overHero: Bool = false
    var plain: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if !plain {
                    Circle()
                        .fill(overHero ? Color.black.opacity(0.4) : tokens.closeDiscColor)
                        .frame(width: RenderDefaults.surfaceCloseDisc, height: RenderDefaults.surfaceCloseDisc)
                }
                Image(systemName: "xmark")
                    .font(.system(size: RenderDefaults.surfaceCloseGlyph, weight: .semibold))
                    .foregroundColor(overHero ? .white : ink)
            }
            .frame(width: CGFloat(tokens.closeTarget), height: CGFloat(tokens.closeTarget))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }
}
