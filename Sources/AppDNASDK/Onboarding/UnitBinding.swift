import Foundation

/// A unit choice that drives a number input: `field_config.unit_binding` on `input_slider`, `input_stepper` and
/// `input_number`. Twins: Android `UnitBinding.kt`, console `src/lib/onboarding/unit-binding.ts`; shared fixture
/// `dto_parsing/unit_choice_link`. The arithmetic is the measurement picker's. Decimals follow the step, so the number shown
/// is the number stored.
struct UnitBinding {
    let fieldId: String
    let units: [MeasurementUnit]

    /// The block's binding, or nil when absent or unusable (the input then draws unbound).
    static func of(_ block: ContentBlock) -> UnitBinding? {
        guard [.input_slider, .input_stepper, .input_number].contains(block.type),
              let raw = block.field_config?["unit_binding"]?.value as? [String: Any],
              let fieldId = raw["field_id"] as? String, !fieldId.isEmpty,
              let list = raw["units"] as? [Any] else { return nil }
        var units: [MeasurementUnit] = []
        for el in list {
            guard let d = el as? [String: Any], let id = d["id"] as? String, !id.isEmpty,
                  !units.contains(where: { $0.id == id }),
                  let mn = number(d["min"]), let mx = number(d["max"]),
                  let st = number(d["step"]), let fc = number(d["factor"]),
                  fc != 0, st > 0, mn < mx else { return nil }
            let step = block.type == .input_stepper ? max(1, measurementRoundHalfAway(st)) : st
            units.append(MeasurementUnit(id: id, label: (d["label"] as? String) ?? id, min: mn, max: mx, step: step,
                                         decimals: step.truncatingRemainder(dividingBy: 1) != 0 ? 1 : 0,
                                         factor: fc, offset: number(d["offset"]) ?? 0))
        }
        return units.count >= 2 ? UnitBinding(fieldId: fieldId, units: units) : nil
    }

    static func number(_ v: Any?) -> Double? {
        if v is Bool { return nil }
        let d: Double?
        switch v {
        case let x as Double: d = x
        case let x as Int: d = Double(x)
        case let x as NSNumber: d = x.doubleValue
        case let x as String: d = Double(x.trimmingCharacters(in: .whitespaces))
        default: d = nil
        }
        return d.flatMap { $0.isFinite ? $0 : nil }
    }

    /// The unit the choice's answer names (a one-item list counts as its item); none or unknown = the base unit.
    func selected(_ answer: Any?) -> MeasurementUnit {
        let a: String?
        if let list = answer as? [Any] { a = list.count == 1 ? list[0] as? String : nil } else { a = answer as? String }
        return units.first { $0.id == a } ?? units[0]
    }

    func shown(_ base: Double, _ unit: MeasurementUnit) -> Double { measurementSnap(measurementFromBase(base, unit), unit) }

    /// Where the input starts, in the base unit: the saved answer with its saved unit, else the default, else the minimum.
    func initialBase(saved: Any?, savedUnit: Any?, defaultValue: Double?) -> Double {
        if let s = Self.number(saved) { return measurementToBase(s, selected(savedUnit)) }
        return defaultValue ?? units[0].min
    }

    /// The answer: the number shown, with the unit it is shown in.
    static func store(_ shown: Double, unit: MeasurementUnit, fieldId: String, into values: inout [String: Any]) {
        values[fieldId] = measurementScalar(shown)
        values["\(fieldId)_unit"] = unit.id
    }
}
