import Foundation

// MARK: - Compound units and a shared unit switch for the measurement wheel
//
// Two opt-in additions to the `wheel_picker` measurement mode, both under `field_config` (no new ContentBlock field):
//
// - `units[].parts: [{ "label": "ft", "factor": 12 }, { "label": "in" }]` makes one unit COMPOUND: its value (here, in
//   inches) is drawn as two columns, feet and inches. `factor` is how many minor units one major unit holds. It applies
//   only to a whole-number unit (`step` 1, `decimals` 0); anything else draws one column as before.
// - `field_config.unit_source: { "field_id": "metric", "on": "cm", "off": "in" }` makes the wheel follow ANOTHER
//   block's answer on the same step instead of drawing its own unit toggle. A Bool answer picks `on` / `off`; a string
//   answer names a unit id. One `input_toggle` can therefore switch every wheel on the step at once, and each wheel
//   converts with its base value held, so the stored answer (the base unit, e.g. cm / kg) never drifts.
//
// Twins: Android `MeasurementCompound.kt`, console `src/lib/onboarding/measurement-compound.ts`; shared fixture
// `dto_parsing/measurement_compound`.

/// A compound unit: one whole-number value drawn as a major and a minor column (feet + inches).
struct MeasurementCompound: Equatable {
    let majorLabel: String
    let minorLabel: String
    /// Minor units per major unit (12 for ft + in).
    let factor: Int
}

/// `units[].parts`: exactly two parts, each with a string label, the first with a whole `factor` of 2-1000, on a unit
/// whose step is 1 and decimals 0. Anything else is nil (the unit draws one column, today's look).
func measurementCompound(_ raw: Any?, step: Double, decimals: Int) -> MeasurementCompound? {
    guard let parts = raw as? [Any], parts.count == 2,
          let p0 = parts[0] as? [String: Any], let p1 = parts[1] as? [String: Any],
          let l0 = p0["label"] as? String, let l1 = p1["label"] as? String,
          !measurementIsBool(p0["factor"]),
          let f = UnitBinding.number(p0["factor"]), f >= 2, f <= 1000, f == f.rounded(),
          step == 1, decimals == 0 else { return nil }
    return MeasurementCompound(majorLabel: l0, minorLabel: l1, factor: Int(f))
}

/// The major and minor parts of a display value: the value is rounded to a whole number FIRST, so a value that rounds
/// up across a boundary (71.5 in) becomes the next major (6 ft 0 in), never 5 ft 12 in.
func measurementCompoundSplit(_ display: Double, _ c: MeasurementCompound) -> (major: Int, minor: Int) {
    let total = Int(measurementRoundHalfAway(display))
    let major = Int(floor(Double(total) / Double(c.factor)))
    return (major, total - major * c.factor)
}

/// The display value a pick of (major, minor) lands on: `major * factor + minor`, snapped and clamped to the unit's
/// range (a pick below the minimum lands on the minimum).
func measurementCompoundCompose(major: Int, minor: Int, _ c: MeasurementCompound, _ unit: MeasurementUnit) -> Double {
    measurementSnap(Double(major * c.factor + minor), unit)
}

/// The major column's values: every major the unit's range touches.
func measurementCompoundMajors(_ unit: MeasurementUnit, _ c: MeasurementCompound) -> [Int] {
    let lo = Int(floor(unit.min / Double(c.factor)))
    let hi = Int(floor(unit.max / Double(c.factor)))
    return hi >= lo ? Array(lo...hi) : [lo]
}

/// The minor column's values: 0 to factor - 1.
func measurementCompoundMinors(_ c: MeasurementCompound) -> [Int] { Array(0..<c.factor) }

/// The value written out: "5 ft 11 in".
func measurementCompoundText(_ display: Double, _ c: MeasurementCompound) -> String {
    let p = measurementCompoundSplit(display, c)
    return "\(p.major) \(c.majorLabel) \(p.minor) \(c.minorLabel)"
}

/// `field_config.unit_source`: the answer the wheel's unit follows.
struct MeasurementUnitSource: Equatable {
    let fieldId: String
    /// The unit id a `true` answer selects.
    let on: String?
    /// The unit id a `false` answer selects.
    let off: String?
}

/// `{ field_id, on, off }` with a non-blank `field_id` (trimmed); `on` / `off` are optional non-blank strings.
func measurementUnitSource(_ cfg: [String: Any]?) -> MeasurementUnitSource? {
    guard let d = cfg?["unit_source"] as? [String: Any],
          let f = (d["field_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty else { return nil }
    func s(_ k: String) -> String? {
        guard let v = (d[k] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return nil }
        return v
    }
    return MeasurementUnitSource(fieldId: f, on: s("on"), off: s("off"))
}

/// The unit the source's answer selects, as an index into `units`: a Bool picks `on` / `off`, a string (or a one-item
/// list of one) names a unit id. nil when the answer is absent or names no unit — the wheel then keeps its unit.
func measurementSourcedUnitIndex(_ s: MeasurementUnitSource, answer: Any?, units: [MeasurementUnit]) -> Int? {
    let id: String?
    if measurementIsBool(answer), let b = answer as? Bool { id = b ? s.on : s.off }
    else if let str = answer as? String { id = str }
    else if let list = answer as? [Any], list.count == 1, let str = list[0] as? String { id = str }
    else { id = nil }
    guard let unitId = id else { return nil }
    return units.firstIndex { $0.id == unitId }
}

/// A real Bool (Swift `Bool`, or a JSON `true` / `false`), never a number that happens to bridge to one.
func measurementIsBool(_ v: Any?) -> Bool {
    if let n = v as? NSNumber { return CFGetTypeID(n) == CFBooleanGetTypeID() }
    return v is Bool
}

/// `field_config.show_value`: only a real `false` hides the value echoed above the picker (absent = today's look).
func measurementShowValue(_ cfg: [String: Any]?) -> Bool {
    let v = cfg?["show_value"]
    return !(measurementIsBool(v) && (v as? Bool) == false)
}
