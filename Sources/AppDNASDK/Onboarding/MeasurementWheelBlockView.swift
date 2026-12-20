import SwiftUI

// MARK: - Wheel-picker measurement mode
//
// Opt-in measurement branch for the `wheel_picker` content block. Enabled only
// when `block.field_config["measurement_type"]` is present AND the `units[]`
// resolve to a usable set (runtime guards below); otherwise the legacy drum
// renders UNCHANGED (see `WheelPickerBlockView`).
//
// EVERYTHING here lives under the generic `field_config` passthrough map — no
// new top-level `ContentBlock` field (Android is at the 255-ctor-arg ceiling).
//
// The measurement wrapper OWNS persistence for ALL four styles (ruler / gauge /
// dial / wheel): it holds an unrounded BASE value (`units[0]`), and on every
// interaction snaps+clamps the base and writes the self-consistent sibling keys.
// The `wheel` style therefore uses a RENDER-ONLY drum that never self-persists.

// MARK: Pure model (unit-tested — see MeasurementPersistenceTests.swift)

/// A single measurement unit resolved from `field_config.units[]`.
/// `units[0]` is the canonical BASE unit (`factor==1`, `offset==0` by convention).
struct MeasurementUnit: Equatable {
    let id: String
    let label: String
    let min: Double
    let max: Double
    let step: Double
    let decimals: Int
    let factor: Double
    let offset: Double
    /// `units[].parts`: the unit drawn as two columns (feet + inches); nil = one column. `measurementCompound`.
    var compound: MeasurementCompound? = nil
}

/// Pinned half-away-from-zero rounding: `sign(x) * floor(abs(x) + 0.5)`.
/// This is the ONE algorithm shared across iOS/Android/JS — it deliberately does
/// NOT use Swift's bare `.rounded()` (which is half-to-even) so negatives match.
/// `sign(0) == 0`.
@inline(__always)
func measurementRoundHalfAway(_ x: Double) -> Double {
    if x > 0 { return floor(x + 0.5) }
    if x < 0 { return -floor(-x + 0.5) }
    return 0
}

/// Snap a value to `unit.step`/`unit.decimals`, THEN clamp to `[unit.min, unit.max]`.
/// Clamp is the FINAL op and uses `min(max(d,lo),hi)` (never a throwing clamp) so
/// non-step-aligned custom ranges still land exactly on the boundary.
func measurementSnap(_ value: Double, _ unit: MeasurementUnit) -> Double {
    let step = unit.step > 0 ? unit.step : 1
    // step-snap in integer domain
    let q = value / step
    let n = measurementRoundHalfAway(q)
    let s = n * step
    // decimal-normalize in integer domain
    let decimals = max(0, unit.decimals)
    let p = pow(10.0, Double(decimals))
    let d = measurementRoundHalfAway(s * p) / p
    // clamp LAST — non-throwing form (safe even if lo > hi upstream)
    return Swift.min(Swift.max(d, unit.min), unit.max)
}

/// Convert a value expressed in `unit` to the canonical base: `(value - offset) / factor`.
func measurementToBase(_ value: Double, _ unit: MeasurementUnit) -> Double {
    let f = unit.factor != 0 ? unit.factor : 1
    return (value - unit.offset) / f
}

/// Convert a base value into `unit`: `base * factor + offset`.
func measurementFromBase(_ base: Double, _ unit: MeasurementUnit) -> Double {
    return base * unit.factor + unit.offset
}

/// Persist as `Int` when whole (matches the legacy drum + keeps `answer_equals`
/// numeric routing type-exact on iOS), `Double` otherwise.
func measurementScalar(_ v: Double) -> Any {
    return v == v.rounded() ? Int(v) : v
}

/// The canonical persist + delegate-payload derivation. Given an (unrounded) base
/// and the current display unit, produces:
///   - the `inputValues` patch: `{ fieldId: snapped+clamped BASE, _unit: base id,
///     _display_unit: display id, _display_value: snapped display }`
///   - the `onElementInteraction` payload: `{ value: base, display_value, unit: display id }`
/// The persisted scalar is UNIT-STABLE — flipping the toggle holds the base constant
/// so the scalar does not change; only the display keys / payload change.
struct MeasurementSnapshot {
    let inputValues: [String: Any]
    let payload: [String: Any]
    let snappedBase: Double
    let display: Double
}

func measurementSnapshot(
    fieldId: String,
    base: Double,
    baseUnit: MeasurementUnit,
    displayUnit: MeasurementUnit
) -> MeasurementSnapshot {
    let snappedBase = measurementSnap(base, baseUnit)
    let display = measurementSnap(measurementFromBase(base, displayUnit), displayUnit)
    let baseScalar = measurementScalar(snappedBase)
    let displayScalar = measurementScalar(display)

    var iv: [String: Any] = [:]
    iv[fieldId] = baseScalar                          // BASE scalar (units[0])
    iv["\(fieldId)_unit"] = baseUnit.id               // annotates the BASE scalar
    iv["\(fieldId)_display_unit"] = displayUnit.id     // user's chosen unit
    iv["\(fieldId)_display_value"] = displayScalar      // value in the display unit

    let payload: [String: Any] = [
        "value": baseScalar,
        "display_value": displayScalar,
        "unit": displayUnit.id,
    ]
    return MeasurementSnapshot(inputValues: iv, payload: payload, snappedBase: snappedBase, display: display)
}

/// The `value` a measurement commit hands to `onElementInteraction` as its (stringly-typed) value
/// argument. `onInteract` is `(blockId, action, value: String?)` on both platforms, so the base scalar
/// crosses as a string and the richer `{display_value, unit}` reach the delegate through `inputValues`
/// (`<field>_display_value` / `<field>_display_unit`), which the fire-seam passes verbatim.
///
/// Mirrors Android `MeasurementWheel.kt:367` — `snap.payload["value"]?.toString()`. An Int stays
/// integral ("70", never "70.0") so `answer_equals` numeric routing stays type-exact across platforms.
func measurementInteractionValue(_ snapshot: MeasurementSnapshot) -> String? {
    switch snapshot.payload["value"] {
    case let i as Int: return String(i)
    case let d as Double: return String(d)
    default: return nil
    }
}

/// The action name a measurement commit fires. Pinned to Android's `"value_changed"`
/// (`MeasurementWheel.kt:367`) — the wheel and the legacy drum emit the same action, so a host that
/// switches on it does not have to know which renderer the console picked.
let measurementInteractionAction = "value_changed"

/// Resolved measurement configuration parsed from `field_config`.
struct MeasurementConfig {
    let type: String
    let units: [MeasurementUnit]
    let initialUnitIndex: Int
    let style: String        // ruler | gauge | dial | wheel
    let defaultBase: Double
    let tickColorHex: String?
    let trackColorHex: String?
    let needleColorHex: String?
    let toggleActiveColorHex: String?
    let majorTickInterval: Int
    let valueFontSize: Double
    let unitFontSize: Double
    /// The ruler's numbers under its major ticks: drawn unless
    /// `field_config.ruler_labels` is `false` (absent = today's look). `measurementRulerLabels`,
    /// fixture `dto_parsing/measurement_ruler_labels`.
    var rulerLabels: Bool = true
    /// flows10 — `field_config.unit_toggle_style: "pill"`: a small hugging pill; anything else = today's segmented bar.
    var unitTogglePill: Bool = false
    /// `field_config.ruler_fill_color`: the ruler band shaded from its leading edge to the needle; nil = no shade
    /// (today's look). `measurementRulerFill`, fixture `dto_parsing/measurement_ruler_labels`.
    var rulerFill: String? = nil
    /// tick width / lengths / pitch, the major interval and the unit label's weight; unset = today's look.
    /// `measurementRulerTicks`, fixture `dto_parsing/measurement_ruler_ticks`.
    var rulerTicks: MeasurementRulerTicks = measurementRulerTicks(nil)
    /// the centre needle's width / length; nil = today's 2 x 46. `measurementRulerNeedle`, fixture
    /// `dto_parsing/measurement_ruler_needle`.
    var rulerNeedle: MeasurementRulerNeedle = measurementRulerNeedle(nil)
    /// `field_config.major_tick_color`: the major ticks' own colour; nil = `tick_color` (today's look).
    /// `measurementRulerMajorTickColor`, fixture `dto_parsing/measurement_ruler_major_tick_color`.
    var rulerMajorTickColor: String? = nil
    /// `field_config.show_value`: false hides the value echoed above the picker, and the drum rows carry the unit
    /// label instead. `measurementShowValue`, fixture `dto_parsing/measurement_compound`.
    var showValue: Bool = true
    /// `field_config.unit_source`: the unit follows another answer on the step (and the wheel draws no toggle of its
    /// own). `measurementUnitSource`, fixture `dto_parsing/measurement_compound`.
    var unitSource: MeasurementUnitSource? = nil
}

/// a measurement ruler's centre needle. Console / Android `measurementRulerNeedle`.
struct MeasurementRulerNeedle: Equatable {
    /// Width (pt), 0.5-12; nil = 2.
    let width: Double?
    /// Length (pt), 1-200; nil = 46. The ruler grows to hold it (never shorter than its 84pt).
    let height: Double?
}

/// `needle_width` / `needle_height`: a positive number (or a numeric string) wins, clamped to 0.5-12 / 1-200;
/// else nil (today's needle). Console / Android `measurementRulerNeedle`, fixture `measurement_ruler_needle`.
func measurementRulerNeedle(_ cfg: [String: Any]?) -> MeasurementRulerNeedle {
    func pos(_ k: String) -> Double? {
        guard let n = measurementNum(cfg?[k]), n.isFinite, n > 0 else { return nil }
        return n
    }
    return MeasurementRulerNeedle(
        width: pos("needle_width").map { min(12, max(0.5, $0)) },
        height: pos("needle_height").map { min(200, max(1, $0)) }
    )
}

/// a measurement ruler's tick geometry and its unit label's weight. Console / Android `measurementRulerTicks`.
struct MeasurementRulerTicks: Equatable {
    let width: Double
    let height: Double
    let majorHeight: Double
    let interval: Int
    /// Centre-to-centre pitch; nil = this platform's own (12 spacing + the 2pt tick, today's look).
    let spacing: Double?
    let unitWeight: Int

    /// The SwiftUI weight for `unitWeight` (100-900).
    var unitFontWeight: Font.Weight {
        switch unitWeight {
        case ...100: return .ultraLight
        case 200: return .thin
        case 300: return .light
        case 400: return .regular
        case 500: return .medium
        case 600: return .semibold
        case 700: return .bold
        case 800: return .heavy
        default: return .black
        }
    }
}

/// `tick_width`, `tick_height`, `major_tick_height`, `tick_spacing`, `major_tick_interval`: a positive number (or a
/// numeric string) wins, else 2 / 18 / 32 / none / 5; the interval is floored and must be >= 1. `unit_font_weight`:
/// 100-900, rounded to a hundred, else 500. Console / Android `measurementRulerTicks`, fixture `measurement_ruler_ticks`.
func measurementRulerTicks(_ cfg: [String: Any]?) -> MeasurementRulerTicks {
    func pos(_ k: String) -> Double? {
        guard let n = measurementNum(cfg?[k]), n.isFinite, n > 0 else { return nil }
        return n
    }
    let iv = pos("major_tick_interval").map { Int($0.rounded(.down)) } ?? 0
    let w = pos("unit_font_weight")
    return MeasurementRulerTicks(
        width: pos("tick_width") ?? 2,
        height: pos("tick_height") ?? 18,
        majorHeight: pos("major_tick_height") ?? 32,
        interval: iv >= 1 ? iv : 5,
        spacing: pos("tick_spacing"),
        unitWeight: w.flatMap { $0 >= 100 && $0 <= 900 ? Int(($0 / 100).rounded()) * 100 : nil } ?? 500
    )
}

/// Coerce a JSON-decoded value (Int/Double/String) to Double. `field_config`
/// numerics MAY arrive as strings when not passed through `normalize-step-numerics`
/// (e.g. nested in a stack), so we tolerate String too.
private func measurementNum(_ v: Any?) -> Double? {
    if let d = v as? Double { return d }
    if let i = v as? Int { return Double(i) }
    if let s = v as? String { return Double(s) }
    return nil
}

private let measurementValidStyles: Set<String> = ["ruler", "gauge", "dial", "wheel", "linear"]

// MARK: Linear style — a vertical slider, bottom = min, top = max (pinned by `resolve_measurement_linear`)

/// The snapped value at `fraction` of the slider's height (0 = bottom = `min`, 1 = top = `max`), clamped last.
func measurementLinearValue(_ fraction: Double, _ unit: MeasurementUnit) -> Double {
    let f = fraction.isFinite ? Swift.min(1, Swift.max(0, fraction)) : 0
    return measurementSnap(unit.min + f * (unit.max - unit.min), unit)
}

/// Where `value` sits on the slider, 0 (bottom, `min`) to 1 (top, `max`); 0 for a range with no width.
func measurementLinearFraction(_ value: Double, _ unit: MeasurementUnit) -> Double {
    let range = unit.max - unit.min
    guard range > 0 else { return 0 }
    return Swift.min(1, Swift.max(0, (value - unit.min) / range))
}

/// The `linear` style's sizes from `field_config`: `linear_height` (240, 120…480), `track_width` (8, 2…40),
/// `thumb_size` (28, 12…64). A number written as a string is read; zero, negative or not a number is unset.
func measurementLinearSizes(_ cfg: [String: Any]) -> (height: Double, trackWidth: Double, thumbSize: Double) {
    func n(_ k: String, _ d: Double, _ lo: Double, _ hi: Double) -> Double {
        let raw: Double? = {
            switch cfg[k] {
            case let x as Double: return x
            case let x as Int: return Double(x)
            case let x as String: return Double(x.trimmingCharacters(in: .whitespaces))
            default: return nil
            }
        }()
        guard let x = raw, x.isFinite, x > 0 else { return d }
        return Swift.min(hi, Swift.max(lo, x))
    }
    return (n("linear_height", 240, 120, 480), n("track_width", 8, 2, 40), n("thumb_size", 28, 12, 64))
}

/// Parse + validate the measurement config. Returns `nil` (→ legacy drum fallback)
/// when `measurement_type` is unset, `units` is empty/unresolvable, or ANY unit is
/// degenerate (`factor==0`, `step<=0`, `min>=max`). A `unit_default` that matches no
/// unit is NOT a fallback trigger — it resolves to `units[0]` and stays in mode.
func parseMeasurementConfig(_ block: ContentBlock) -> MeasurementConfig? {
    guard let cfg = block.field_config else { return nil }
    guard let type = cfg["measurement_type"]?.value as? String, !type.isEmpty else { return nil }
    guard let rawUnits = cfg["units"]?.value as? [Any], !rawUnits.isEmpty else { return nil }

    var units: [MeasurementUnit] = []
    for el in rawUnits {
        guard let d = el as? [String: Any] else { return nil }          // unresolvable → fallback
        guard let id = d["id"] as? String, !id.isEmpty,
              let mn = measurementNum(d["min"]),
              let mx = measurementNum(d["max"]),
              let st = measurementNum(d["step"]),
              let fc = measurementNum(d["factor"]) else { return nil }    // missing numeric → fallback
        // Runtime guards → unit unusable → fall back to the legacy drum.
        if fc == 0 || st <= 0 || mn >= mx { return nil }
        let label = (d["label"] as? String) ?? id
        let decimals = Int(measurementNum(d["decimals"]) ?? 0)
        let offset = measurementNum(d["offset"]) ?? 0
        units.append(MeasurementUnit(
            id: id, label: label, min: mn, max: mx, step: st,
            decimals: max(0, decimals), factor: fc, offset: offset,
            compound: measurementCompound(d["parts"], step: st, decimals: max(0, decimals))
        ))
    }
    guard !units.isEmpty else { return nil }

    // find-or-default (never `first(where:)!`)
    let unitDefault = cfg["unit_default"]?.value as? String
    let initialIndex = unitDefault.flatMap { ud in units.firstIndex(where: { $0.id == ud }) } ?? 0

    let rawStyle = (cfg["measurement_style"]?.value as? String) ?? "ruler"
    let style = measurementValidStyles.contains(rawStyle) ? rawStyle : "ruler"

    let base = units[0]
    let defaultBase = measurementNum(cfg["measurement_default"]?.value) ?? ((base.min + base.max) / 2)

    let vfsRaw = measurementNum(cfg["value_font_size"]?.value) ?? 34
    let vfs = vfsRaw > 0 ? vfsRaw : 34
    let ufsRaw = measurementNum(cfg["unit_font_size"]?.value) ?? 15
    let ufs = ufsRaw > 0 ? ufsRaw : 15

    return MeasurementConfig(
        type: type,
        units: units,
        initialUnitIndex: initialIndex,
        style: style,
        defaultBase: defaultBase,
        tickColorHex: cfg["tick_color"]?.value as? String,
        trackColorHex: cfg["track_color"]?.value as? String,
        needleColorHex: cfg["needle_color"]?.value as? String,
        toggleActiveColorHex: cfg["toggle_active_color"]?.value as? String,
        majorTickInterval: measurementRulerTicks(cfg.mapValues { $0.value }).interval,
        valueFontSize: vfs,
        unitFontSize: ufs,
        rulerLabels: measurementRulerLabels(cfg.mapValues { $0.value }),
        unitTogglePill: measurementUnitTogglePill(cfg.mapValues { $0.value }),
        rulerFill: measurementRulerFill(cfg.mapValues { $0.value }),
        rulerTicks: measurementRulerTicks(cfg.mapValues { $0.value }),
        rulerNeedle: measurementRulerNeedle(cfg.mapValues { $0.value }),
        rulerMajorTickColor: measurementRulerMajorTickColor(cfg.mapValues { $0.value }),
        showValue: measurementShowValue(cfg.mapValues { $0.value }),
        unitSource: measurementUnitSource(cfg.mapValues { $0.value })
    )
}

/// `field_config.ruler_fill_color`: a non-blank string (trimmed) is the shade's colour; absent, blank or not a
/// string = no shade. Console `measurementRulerFill`, Android `measurementRulerFill`.
func measurementRulerFill(_ cfg: [String: Any]?) -> String? {
    guard let s = cfg?["ruler_fill_color"] as? String else { return nil }
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.isEmpty ? nil : t
}

/// `field_config.major_tick_color`: a non-blank string (trimmed) colours the major ticks (every `major_tick_interval`);
/// absent, blank or not a string = nil, and they keep `tick_color`. Console / Android `measurementRulerMajorTickColor`.
func measurementRulerMajorTickColor(_ cfg: [String: Any]?) -> String? {
    guard let s = cfg?["major_tick_color"] as? String else { return nil }
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.isEmpty ? nil : t
}

/// `field_config.ruler_labels`: only a real `false` hides the ruler's numbers (absent = drawn, today's look).
func measurementRulerLabels(_ cfg: [String: Any]?) -> Bool { (cfg?["ruler_labels"] as? Bool) != false }

/// `field_config.unit_toggle_style`: only `"pill"` draws the hugging pill; anything else is the segmented bar.
func measurementUnitTogglePill(_ cfg: [String: Any]?) -> Bool { (cfg?["unit_toggle_style"] as? String) == "pill" }

// MARK: Palette — every colour the measurement picker draws, one key each

/// The colour of every part of a measurement picker, resolved from `field_config`.
///
/// Before, the drum styles (`wheel`, `dial`) drew their band, the value on the band and the rows
/// around it from keys named for the ruler (`track_color`, `needle_color`, `tick_color`), the unit
/// label and the inactive toggle in the system's secondary grey, and the active toggle's label in
/// white, so an author could not set those at all. Each part now has its own key, and an unset key
/// falls back to exactly what was drawn before. Shared with Android and the console preview through
/// the `resolve_measurement_palette` fixture.
struct MeasurementPalette: Equatable {
    let value: String
    let unit: String
    let label: String
    let toggleActive: String
    let toggleActiveText: String
    let toggleText: String
    let tick: String
    let track: String
    /// `nil` = the track colour at 60% opacity, the band drawn before the key existed.
    let band: String?
    let bandText: String
    let rowText: String
    /// The `linear` style's thumb.
    let thumb: String

    /// The fixture's view of the palette: role name → hex, `band` `nil` when derived.
    var roles: [String: Any] {
        [
            "value": value, "unit": unit, "label": label,
            "toggle_active": toggleActive, "toggle_active_text": toggleActiveText, "toggle_text": toggleText,
            "tick": tick, "track": track, "band": band.map { $0 as Any } ?? NSNull(), "band_text": bandText, "row_text": rowText,
            "thumb": thumb,
        ]
    }
}

/// `field_config` keys of the palette, in role order. The console writes each one.
let measurementPaletteKeys = [
    "needle_color", "unit_color", "label_color", "toggle_active_color", "toggle_active_text_color",
    "toggle_text_color", "tick_color", "track_color", "band_color", "band_text_color", "row_text_color",
    "thumb_color",
]

/// One rule for every platform: an authored, non-blank string wins; otherwise the pinned default.
func measurementPalette(_ cfg: [String: Any], highlight: String?, dark: Bool) -> MeasurementPalette {
    let c = MeasurementPaletteSource(cfg: cfg, highlight: highlight)
    // Every default is written as the fallback of the key that overrides it, so each colour on screen is authorable.
    let value = c.key("needle_color") ?? c.highlight ?? "#6366F1"
    let tick = c.key("tick_color") ?? (dark ? "#475569" : "#CBD5E1")
    return MeasurementPalette(
        value: value,
        unit: c.key("unit_color") ?? (dark ? "#94A3B8" : "#64748B"),
        label: c.key("label_color") ?? (dark ? "#94A3B8" : "#64748B"),
        toggleActive: c.key("toggle_active_color") ?? c.highlight ?? "#6366F1",
        toggleActiveText: c.key("toggle_active_text_color") ?? "#FFFFFF",
        toggleText: c.key("toggle_text_color") ?? (dark ? "#94A3B8" : "#64748B"),
        tick: tick,
        track: c.key("track_color") ?? (dark ? "#334155" : "#E2E8F0"),
        band: c.key("band_color"),
        bandText: c.key("band_text_color") ?? value,
        rowText: c.key("row_text_color") ?? tick,
        thumb: c.key("thumb_color") ?? value
    )
}

/// The authored strings the palette reads: a key's value, or the block's `highlight_color`, trimmed; blank = unset.
private struct MeasurementPaletteSource {
    let cfg: [String: Any]
    let highlight: String?

    init(cfg: [String: Any], highlight: String?) {
        self.cfg = cfg
        let h = highlight?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.highlight = (h?.isEmpty ?? true) ? nil : h
    }

    func key(_ k: String) -> String? {
        guard let v = cfg[k] as? String else { return nil }
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

// MARK: - Measurement view

struct MeasurementWheelBlockView: View {
    let block: ContentBlock
    let config: MeasurementConfig
    @Binding var inputValues: [String: Any]
    /// Fired `("value_changed", <base value>)` on a real user commit (a pick from any
    /// style, or a unit switch), NEVER on the pristine onAppear seed and never per drag tick.
    ///
    /// This used to be dead: `writeSnapshot()` computed `snap.payload` and threw it away
    /// (`_ = snap.payload`), so no host on any device ever received a measurement interaction even
    /// though Android fired one (`MeasurementWheel.kt:367`).
    var onInteract: (String, String, String?) -> Void = { _, _, _ in }

    // NB: the SDK defines a public `enum Environment` (Configuration.swift) that
    // shadows SwiftUI's `@Environment` property wrapper here — fully qualify it.
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    /// Unrounded BASE value (`units[0]`) — the single source of truth. Display in
    /// any unit is derived; the persisted scalar is snapped+clamped from this.
    @State private var holdBase: Double = 0
    @State private var unitIndex: Int = 0
    /// Required-field gate parity: for a required field we do NOT persist the seeded
    /// default until the user actually interacts (matches the legacy drum).
    @State private var hasUserInteracted: Bool = false
    @State private var didInit = false

    /// The gap between tick columns: 12 (today's look), or 0 when `tick_spacing` sets each column's width.
    private var tickSpacing: CGFloat { config.rulerTicks.spacing == nil ? 12 : 0 }

    private var baseUnit: MeasurementUnit { config.units[0] }
    private var currentUnit: MeasurementUnit {
        (unitIndex >= 0 && unitIndex < config.units.count) ? config.units[unitIndex] : config.units[0]
    }
    private var fieldId: String { block.field_id ?? block.id }

    /// Snapped display value in the current unit (base held constant + re-clamped).
    private var currentDisplay: Double {
        measurementSnap(measurementFromBase(holdBase, currentUnit), currentUnit)
    }

    // Colors — one key per drawn part, through the shared palette rule.
    private var palette: MeasurementPalette {
        measurementPalette(
            block.field_config?.mapValues { $0.value } ?? [:],
            highlight: block.highlight_color,
            dark: colorScheme == .dark
        )
    }
    private var tickColor: Color { Color(hex: palette.tick) }
    private var majorTickColor: Color { config.rulerMajorTickColor.map { Color(hex: $0) } ?? tickColor }
    private var trackColor: Color { Color(hex: palette.track) }
    private var accentColor: Color { Color(hex: palette.value) }
    private var toggleColor: Color { Color(hex: palette.toggleActive) }
    private var bandFill: Color { palette.band.map { Color(hex: $0) } ?? trackColor.opacity(0.6) }

    var body: some View {
        VStack(spacing: 16) {
            if let label = block.field_label ?? block.rating_label ?? block.text, !label.isEmpty {
                Text(label)
                    .font(.subheadline)
                    .foregroundColor(Color(hex: palette.label))
            }

            if config.style == "linear" {
                // The slider on the left, the value and its unit on the right.
                HStack(alignment: .center, spacing: 16) {
                    linearVisual
                    valueDisplay.frame(maxWidth: .infinity)
                }
            } else if config.showValue {
                valueDisplay
            }

            // A wheel whose unit follows another answer (`unit_source`) draws no toggle of its own.
            if config.units.count > 1 && config.unitSource == nil {
                unitToggle
            }

            if config.style != "linear" {
                styleVisual
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { initializeIfNeeded() }
        .onChange(of: sourcedUnitIndex) { idx in followSource(idx) }
    }

    /// The unit `unit_source`'s answer selects right now; nil = no source, or its answer names no unit.
    private var sourcedUnitIndex: Int? {
        guard let s = config.unitSource else { return nil }
        return measurementSourcedUnitIndex(s, answer: inputValues[s.fieldId], units: config.units)
    }

    // MARK: Value + unit label

    private var valueDisplay: some View {
        // The numeric scale is LTR-locked; only the toggle row follows layout direction.
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let c = currentUnit.compound {
                // A compound unit reads as one value: "5 ft 11 in".
                Text(measurementCompoundText(currentDisplay, c))
                    .font(.system(size: CGFloat(config.valueFontSize), weight: .bold, design: .rounded))
                    .foregroundColor(accentColor)
                    .monospacedDigit()
            } else {
                Text(formattedDisplay(currentDisplay))
                    .font(.system(size: CGFloat(config.valueFontSize), weight: .bold, design: .rounded))
                    .foregroundColor(accentColor)          // value text = needle color
                    .monospacedDigit()
                Text(currentUnit.label)
                    .font(.system(size: CGFloat(config.unitFontSize), weight: config.rulerTicks.unitFontWeight))
                    .foregroundColor(Color(hex: palette.unit))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: Unit toggle

    /// The unit toggle: today's segmented bar, or with `unit_toggle_style: "pill"` a small pill that hugs its labels,
    /// the active unit a filled capsule inside it (the console's look). Android `MeasurementWheel` is
    /// the same.
    @ViewBuilder
    private var unitToggle: some View {
        if config.unitTogglePill {
            HStack(spacing: 0) {
                ForEach(config.units.indices, id: \.self) { i in
                    let selected = i == unitIndex
                    Button {
                        selectUnit(i)
                    } label: {
                        Text(config.units[i].label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Color(hex: selected ? palette.toggleActiveText : palette.toggleText))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(selected ? toggleColor : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Capsule().fill(trackColor))
            .accessibilityIdentifier("measurement.unit_toggle")
        } else {
            HStack(spacing: 0) {
                ForEach(config.units.indices, id: \.self) { i in
                    let selected = i == unitIndex
                    Button {
                        selectUnit(i)
                    } label: {
                        Text(config.units[i].label)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(hex: selected ? palette.toggleActiveText : palette.toggleText))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(selected ? toggleColor : Color.clear)
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(trackColor)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .frame(maxWidth: 220)
        }
    }

    // MARK: Style visuals

    @ViewBuilder
    private var styleVisual: some View {
        switch config.style {
        case "gauge": gaugeVisual
        case "dial":  drumVisual(perspective: true)
        case "wheel": drumVisual(perspective: false)
        default:      rulerVisual   // "ruler"
        }
    }

    // MARK: Ruler (horizontal tick tape + fixed center caret)

    /// The ruler's band, as the console's `MRuler` sizes it: at least 56, tall enough for a major tick (and its
    /// number, 16 more), and for the needle. The ticks stand on its foot; the needle hangs from its top.
    private var rulerBandHeight: CGFloat {
        max(56, CGFloat(config.rulerTicks.majorHeight) + (config.rulerLabels ? 16 : 0), rulerNeedleHeight)
    }

    /// The authored length, else 46; with numbers on, an unset needle stops at the ticks' foot, clear of the number under it.
    private var rulerNeedleHeight: CGFloat {
        if let height = config.rulerNeedle.height { return CGFloat(height) }
        let foot: CGFloat = max(56, CGFloat(config.rulerTicks.majorHeight) + 16) - 16
        return config.rulerLabels ? min(46, foot) : 46
    }

    /// One tick column's width: the authored pitch, else the tick itself (the 12pt gap sits between columns).
    private var rulerColumnWidth: CGFloat { config.rulerTicks.spacing.map { CGFloat($0) } ?? CGFloat(config.rulerTicks.width) }

    @ViewBuilder
    private var rulerVisual: some View {
        let vals = displayValues
        GeometryReader { geo in
            // The content inset puts a column's CENTRE on the needle: a snapped column's leading edge sits on the inset,
            // so the inset is half a column short of the middle. It was the middle, so the selected tick drew half a
            // pitch right of the needle, a second line beside it.
            let sidePad = max(0, geo.size.width / 2 - rulerColumnWidth / 2)
            ZStack(alignment: .top) {
                // the passed side of the tape: the band from the leading edge to the needle, behind the ticks.
                if let fill = config.rulerFill {
                    Rectangle()
                        .fill(Color(hex: fill))
                        .frame(width: geo.size.width / 2, height: geo.size.height)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("measurement.ruler_fill")
                }
                if #available(iOS 17.0, *) {
                    // The tape opens on the selection. `.scrollPosition(id:)` alone does not move it when the view first
                    // appears, so the needle sat on the FIRST tick with every tick to its right; scroll there explicitly.
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .bottom, spacing: tickSpacing) {
                                ForEach(vals.indices, id: \.self) { i in
                                    rulerTick(index: i, values: vals)
                                        .id(i)
                                }
                            }
                            .frame(height: rulerBandHeight, alignment: .bottom)
                            .scrollTargetLayout()
                        }
                        .contentMargins(.horizontal, sidePad, for: .scrollContent)
                        .scrollTargetBehavior(.viewAligned)
                        .scrollPosition(id: rulerScrollBinding(values: vals))
                        .onAppear {
                            proxy.scrollTo(nearestIndex(to: currentDisplay, in: vals), anchor: .center)
                        }
                    }
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .bottom, spacing: tickSpacing) {
                                ForEach(vals.indices, id: \.self) { i in
                                    rulerTick(index: i, values: vals)
                                        .id(i)
                                        .onTapGesture { pick(vals[i]) }
                                }
                            }
                            .frame(height: rulerBandHeight, alignment: .bottom)
                            .padding(.horizontal, sidePad)
                        }
                        .onAppear {
                            proxy.scrollTo(nearestIndex(to: currentDisplay, in: vals), anchor: .center)
                        }
                    }
                }
                // Fixed center caret (`needle_width` / `needle_height`, else 2 x 46), hanging from the band's top.
                Rectangle()
                    .fill(accentColor)
                    .frame(width: CGFloat(config.rulerNeedle.width ?? 2), height: rulerNeedleHeight)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityIdentifier("measurement.ruler_needle")
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(height: rulerBandHeight)
    }

    @ViewBuilder
    private func rulerTick(index i: Int, values vals: [Double]) -> some View {
        let sel = nearestIndex(to: currentDisplay, in: vals)
        let isMajor = i % max(1, config.majorTickInterval) == 0
        // As the console's column: the tick, and with numbers on a 4 + 12 row under EVERY tick, holding the number under a
        // major one. So all ticks stand on one foot and no tick stands between the numbers: with the row under the major
        // ticks only, the short ones stood beside the numbers. Numbers off: the tick alone, on the band's foot.
        VStack(spacing: 4) {
            Rectangle()
                .fill(i == sel ? accentColor : (isMajor ? majorTickColor : tickColor))
                .frame(width: CGFloat(config.rulerTicks.width),
                       height: CGFloat(isMajor ? config.rulerTicks.majorHeight : config.rulerTicks.height))
            if config.rulerLabels {
                if isMajor {
                    Text(formattedDisplay(vals[i]))
                        .font(.system(size: 10))
                        .foregroundColor(tickColor)
                        .fixedSize()
                        .frame(height: 12)
                } else {
                    Color.clear.frame(width: 1, height: 12)
                }
            }
        }
        // Every column is the same width, `tick_spacing` or else the tick's own with 12 between (a wider number overflows
        // it, centred). A number used to widen its column, so the ticks sat unevenly and the selected one beside the needle.
        .frame(width: rulerColumnWidth)
    }

    @available(iOS 17.0, *)
    private func rulerScrollBinding(values vals: [Double]) -> Binding<Int?> {
        Binding(
            get: { nearestIndex(to: currentDisplay, in: vals) },
            set: { new in
                if let n = new, n >= 0, n < vals.count { pick(vals[n]) }
            }
        )
    }

    // MARK: Drum (wheel = flat; dial = perspective) — render-only, wrapper persists

    // Custom drum (NOT SwiftUI Picker(.wheel), which forces a UIKit white edge-fade
    // + fixed intrinsic height that overflows on a dark background). Rows fade by
    // distance to the page background via opacity; `dial` tilts each row for a
    // rotary-perspective look; `wheel` is flat. Render-only — the wrapper persists.
    @ViewBuilder
    private func drumVisual(perspective: Bool) -> some View {
        if let c = currentUnit.compound {
            compoundDrum(c, perspective: perspective)
        } else {
            singleDrum(perspective: perspective)
        }
    }

    /// A compound unit's drum: a major and a minor column side by side (feet, inches), each with its own chip. A pick
    /// in either column keeps the other column's part and lands on the composed value, clamped to the unit's range.
    @ViewBuilder
    private func compoundDrum(_ c: MeasurementCompound, perspective: Bool) -> some View {
        let parts = measurementCompoundSplit(currentDisplay, c)
        let unit = currentUnit
        HStack(spacing: 12) {
            drumColumn(values: measurementCompoundMajors(unit, c), selected: parts.major, label: c.majorLabel,
                       perspective: perspective, identifier: "measurement.compound.major") { m in
                pick(measurementCompoundCompose(major: m, minor: parts.minor, c, unit))
            }
            drumColumn(values: measurementCompoundMinors(c), selected: parts.minor, label: c.minorLabel,
                       perspective: perspective, identifier: "measurement.compound.minor") { n in
                pick(measurementCompoundCompose(major: parts.major, minor: n, c, unit))
            }
        }
    }

    /// One column of the compound drum: five 40pt rows centred on `selected`, a chip behind the centre row, rows
    /// written "N label" in the regular weight, tap a row or drag to pick.
    private func drumColumn(values: [Int], selected: Int, label: String, perspective: Bool, identifier: String,
                            onPick: @escaping (Int) -> Void) -> some View {
        let sel = values.firstIndex(of: selected) ?? (selected < (values.first ?? 0) ? 0 : max(0, values.count - 1))
        let rowH: CGFloat = 40
        let half = 2
        return ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(bandFill)
                .frame(height: rowH)
            VStack(spacing: 0) {
                ForEach(-half...half, id: \.self) { off in
                    let idx = sel + off
                    let inRange = idx >= 0 && idx < values.count
                    let scale = perspective ? max(0.62, 1 - Double(abs(off)) * 0.16) : 1.0
                    Text(inRange ? "\(values[idx]) \(label)" : " ")
                        .font(.system(size: off == 0 ? 20 : 17, weight: .regular))
                        .foregroundColor(Color(hex: off == 0 ? palette.bandText : palette.rowText))
                        .opacity(off == 0 ? 1 : max(0.18, 1 - Double(abs(off)) * 0.30))
                        .scaleEffect(scale)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(height: rowH)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { if inRange && off != 0 { onPick(values[idx]) } }
                }
            }
        }
        .frame(height: rowH * 5)
        .frame(maxWidth: .infinity)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture().onEnded { g in
                let steps = Int((-g.translation.height / rowH).rounded())
                let ni = min(max(sel + steps, 0), values.count - 1)
                if ni != sel { onPick(values[ni]) }
            }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func singleDrum(perspective: Bool) -> some View {
        let vals = displayValues
        let sel = nearestIndex(to: currentDisplay, in: vals)
        let rowH: CGFloat = 40
        let half = 2   // 5 visible rows
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(bandFill)
                .frame(height: rowH)
            VStack(spacing: 0) {
                ForEach(-half...half, id: \.self) { off in
                    let idx = sel + off
                    let inRange = idx >= 0 && idx < vals.count
                    // `dial` = barrel/rotary feel via a per-row SCALE (layout-safe,
                    // centered in the 40pt slot); `wheel` = flat (scale 1). Never a
                    // per-row rotation3DEffect — it collapses the VStack layout.
                    let scale = perspective ? max(0.62, 1 - Double(abs(off)) * 0.16) : 1.0
                    // With the echoed value hidden (`show_value: false`) each row carries its unit: "120 lb".
                    Text(inRange ? (config.showValue ? formattedDisplay(vals[idx]) : "\(formattedDisplay(vals[idx])) \(currentUnit.label)") : " ")
                        .font(.system(size: off == 0 ? 24 : 18, weight: off == 0 ? .bold : .regular))
                        .foregroundColor(Color(hex: off == 0 ? palette.bandText : palette.rowText))
                        .opacity(off == 0 ? 1 : max(0.18, 1 - Double(abs(off)) * 0.30))
                        .scaleEffect(scale)
                        .frame(height: rowH)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { if inRange { pick(vals[idx]) } }
                }
            }
        }
        .frame(height: rowH * 5)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture().onEnded { g in
                let steps = Int((-g.translation.height / rowH).rounded())
                let ni = min(max(sel + steps, 0), vals.count - 1)
                if ni != sel { pick(vals[ni]) }
            }
        )
    }

    // MARK: Linear (vertical slider; bottom = min, top = max)

    @ViewBuilder
    private var linearVisual: some View {
        let sizes = measurementLinearSizes(block.field_config?.mapValues { $0.value } ?? [:])
        let h = CGFloat(sizes.height)
        let tw = CGFloat(sizes.trackWidth)
        let ts = CGFloat(sizes.thumbSize)
        let frac = CGFloat(measurementLinearFraction(currentDisplay, currentUnit))
        let cx = Swift.max(tw, ts) / 2
        let tickX = cx + tw / 2 + 6
        ZStack(alignment: .topLeading) {
            // Track, then the filled part from the bottom up to the value.
            Capsule().fill(trackColor)
                .frame(width: tw, height: h)
                .offset(x: cx - tw / 2, y: ts / 2)
            Capsule().fill(accentColor)
                .frame(width: tw, height: Swift.max(tw, h * frac))
                .offset(x: cx - tw / 2, y: ts / 2 + h - Swift.max(tw, h * frac))
            // Eleven ticks, a long one at each end and in the middle.
            ForEach(0...10, id: \.self) { i in
                Rectangle().fill(tickColor)
                    .frame(width: i % 5 == 0 ? 14 : 8, height: 2)
                    .offset(x: tickX, y: ts / 2 + h * (1 - CGFloat(i) / 10) - 1)
            }
            Circle().fill(Color(hex: palette.thumb))
                .frame(width: ts, height: ts)
                .shadow(color: Color.black.opacity(0.18), radius: 3, y: 1)
                .offset(x: cx - ts / 2, y: h * (1 - frac))
        }
        .frame(width: tickX + 16, height: h + ts, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    linearMove(measurementLinearValue(Double(1 - (g.location.y - ts / 2) / h), currentUnit))
                }
                .onEnded { _ in fireCommit(writeSnapshot()) }
        )
        .accessibilityElement()
        .accessibilityLabel(Text(block.field_label ?? block.rating_label ?? block.text ?? currentUnit.label))
        .accessibilityValue(Text("\(formattedDisplay(currentDisplay)) \(currentUnit.label)"))
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: pick(Swift.min(currentUnit.max, currentDisplay + currentUnit.step))
            case .decrement: pick(Swift.max(currentUnit.min, currentDisplay - currentUnit.step))
            @unknown default: break
            }
        }
        .accessibilityIdentifier("measurement.linear")
    }

    /// A drag on the slider: hold and persist the value as it moves; the commit fires once, when the finger lifts.
    private func linearMove(_ displayValue: Double) {
        hasUserInteracted = true
        holdBase = measurementToBase(displayValue, currentUnit)
        writeSnapshot()
    }

    // MARK: Gauge (minimal radial arc + needle; reads units[] range ONLY)

    @ViewBuilder
    private var gaugeVisual: some View {
        let range = currentUnit.max - currentUnit.min
        let frac = range > 0 ? Swift.min(1, Swift.max(0, (currentDisplay - currentUnit.min) / range)) : 0
        GeometryReader { geo in
            ZStack {
                MeasurementGaugeArc(startDeg: 135, sweepDeg: 270, progress: 1)
                    .stroke(trackColor, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                MeasurementGaugeArc(startDeg: 135, sweepDeg: 270, progress: frac)
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                MeasurementGaugeNeedle(startDeg: 135, sweepDeg: 270, progress: frac)
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Circle()
                    .fill(accentColor)
                    .frame(width: 12, height: 12)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in gaugeDrag(g.location, size: geo.size) }
            )
        }
        .frame(height: 170)
        .padding(.horizontal, 24)
    }

    private func gaugeDrag(_ location: CGPoint, size: CGSize) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        var deg = Foundation.atan2(Double(location.y - c.y), Double(location.x - c.x)) * 180 / .pi   // -180..180
        let start = 135.0, sweep = 270.0
        if deg < start { deg += 360 }                                     // map into 135..405
        let frac = Swift.min(1, Swift.max(0, (deg - start) / sweep))
        let v = currentUnit.min + frac * (currentUnit.max - currentUnit.min)
        pick(v)
    }

    // MARK: Helpers

    /// Discrete values in the CURRENT unit, from min to max by step.
    private var displayValues: [Double] {
        var vals: [Double] = []
        let u = currentUnit
        let step = u.step > 0 ? u.step : 1
        var c = u.min
        var guardCount = 0
        while c <= u.max + step * 1e-6 && guardCount < 100_000 {
            vals.append(Swift.min(c, u.max))
            c += step
            guardCount += 1
        }
        return vals.isEmpty ? [u.min] : vals
    }

    private func nearestIndex(to value: Double, in vals: [Double]) -> Int {
        guard !vals.isEmpty else { return 0 }
        var best = 0
        var bestDist = Double.greatestFiniteMagnitude
        for (i, v) in vals.enumerated() {
            let d = abs(v - value)
            if d < bestDist { bestDist = d; best = i }
        }
        return best
    }

    private func formattedDisplay(_ v: Double) -> String {
        let dec = currentUnit.decimals
        if dec <= 0 { return String(Int(measurementRoundHalfAway(v))) }
        return String(format: "%.\(dec)f", v)
    }

    // MARK: State transitions + persistence (wrapper OWNS persistence)

    private func initializeIfNeeded() {
        guard !didInit else { return }
        didInit = true
        unitIndex = config.initialUnitIndex
        // A wheel that follows another answer starts in the unit that answer already selects.
        defer { if let i = sourcedUnitIndex { followSource(i) } }

        // Restore a previously-persisted base scalar on re-entry.
        if let saved = doubleFromInput(inputValues[fieldId]) {
            holdBase = saved
            hasUserInteracted = true
            if let du = inputValues["\(fieldId)_display_unit"] as? String,
               let idx = config.units.firstIndex(where: { $0.id == du }) {
                unitIndex = idx
            }
            return
        }

        holdBase = config.defaultBase
        // Required-field gate: seed at render ONLY for non-required fields (parity
        // with the legacy wheel). Required fields persist after first interaction.
        if block.field_required != true {
            writeSnapshot()
        }
    }

    /// A pick from ANY style: converts the chosen display value → base, holds it, marks interaction,
    /// and performs the single wrapper-owned persist + the delegate fire (commit-level).
    private func pick(_ displayValue: Double) {
        hasUserInteracted = true
        holdBase = measurementToBase(displayValue, currentUnit)
        fireCommit(writeSnapshot())
    }

    private func selectUnit(_ idx: Int) {
        guard idx != unitIndex, idx >= 0, idx < config.units.count else { return }
        hasUserInteracted = true
        unitIndex = idx
        // Base held constant; display recomputes + re-clamps inside the snapshot.
        fireCommit(writeSnapshot())
    }

    /// The `unit_source` answer moved (the step's switch was flipped): show the unit it selects, with the base value
    /// held, so the stored base does not change. The switch's own answer is the user's commit, so this does not fire
    /// a second one; a required wheel the user has not touched still persists nothing (the required-field gate).
    private func followSource(_ idx: Int?) {
        guard let idx, idx != unitIndex, idx >= 0, idx < config.units.count else { return }
        unitIndex = idx
        if hasUserInteracted || block.field_required != true { writeSnapshot() }
    }

    /// Persist + return the snapshot so callers can fire the delegate. The `onAppear` seed calls this
    /// WITHOUT firing (a render-time seed is not a user interaction) — matches Android.
    @discardableResult
    private func writeSnapshot() -> MeasurementSnapshot {
        let snap = measurementSnapshot(
            fieldId: fieldId,
            base: holdBase,
            baseUnit: baseUnit,
            displayUnit: currentUnit
        )
        for (k, v) in snap.inputValues { inputValues[k] = v }
        return snap
    }

    /// Hand the commit to the step scope, which awaits `onElementInteraction` and folds the result.
    /// The delegate sees `{value: base}` here plus `{display_value, unit}` via the freshly-written
    /// `inputValues` — the same three facts Android sends.
    private func fireCommit(_ snap: MeasurementSnapshot) {
        onInteract(block.id, measurementInteractionAction, measurementInteractionValue(snap))
    }

    private func doubleFromInput(_ v: Any?) -> Double? {
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        if let s = v as? String { return Double(s) }
        return nil
    }
}

// MARK: - Gauge shapes

/// Radial track/value arc for the `gauge` style (270° sweep, gap at the bottom).
struct MeasurementGaugeArc: Shape {
    let startDeg: Double
    let sweepDeg: Double
    let progress: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = Swift.min(rect.width, rect.height) / 2 - 8
        let clamped = Swift.min(1, Swift.max(0, progress))
        p.addArc(
            center: center,
            radius: max(radius, 1),
            startAngle: .degrees(startDeg),
            endAngle: .degrees(startDeg + sweepDeg * clamped),
            clockwise: false
        )
        return p
    }
}

/// Needle line from the gauge center to the current value angle.
struct MeasurementGaugeNeedle: Shape {
    let startDeg: Double
    let sweepDeg: Double
    let progress: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = Double(Swift.min(rect.width, rect.height)) / 2 - 16
        let clamped = Swift.min(1, Swift.max(0, progress))
        let ang = (startDeg + sweepDeg * clamped) * .pi / 180
        p.move(to: center)
        p.addLine(to: CGPoint(
            x: Double(center.x) + Foundation.cos(ang) * radius,
            y: Double(center.y) + Foundation.sin(ang) * radius
        ))
        return p
    }
}
