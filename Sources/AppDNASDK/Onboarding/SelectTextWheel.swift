import SwiftUI

/**
 #2789 — THE TEXT-OPTION WHEEL: an `input_select` with `field_config.display_style: "wheel"` asks its single-choice
 question on a spinning wheel of its option labels.

 Rows: `field_placeholder`, when not blank, is the first row and means "nothing chosen" (picking it clears the answer);
 then one row per option, its label. The wheel opens on the stored answer's row, else on `default_value`'s, else on the
 first row. `field_config.wheel_visible_rows` (3–9, an even count rounded up to odd, unset 5), `wheel_row_height` (24–72,
 unset 32), `wheel_font_size` (12–32, unset 17), `wheel_band_color` (unset #EFEFF0), `text_color` (the labels' ink).
 A row away from the centre fades and shrinks with its distance (`rowStyle`).

 Twin of Android `SelectWheelLook` and the console's `selectWheelLook` (src/lib/onboarding/select-wheel.ts); shared
 fixture `dto_parsing/select_wheel_look`.
 */
struct SelectWheelLook: Equatable {
    struct Row: Equatable {
        /// The option's stored value; nil for the placeholder row ("nothing chosen").
        let value: String?
        let label: String
    }

    static let defaultBand = "#EFEFF0"

    let rows: [Row]
    let visibleRows: Int
    let rowHeight: Double
    let fontSize: Double
    let band: String
    let ink: String?

    private static func num(_ raw: Any?, _ fallback: Double, _ lo: Double, _ hi: Double) -> Double {
        guard let n = BlockLooks.number(raw) else { return fallback }
        return BlockLooks.clamp(n, lo, hi)
    }

    private static func str(_ raw: Any?) -> String? {
        guard let s = raw as? String, !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return s
    }

    init(block: ContentBlock, options: [InputOption]) {
        let cfg = block.field_config?.mapValues { $0.value }
        var list: [Row] = []
        if let placeholder = Self.str(block.field_placeholder) { list.append(Row(value: nil, label: placeholder)) }
        for o in options { list.append(Row(value: o.resolvedValue, label: o.label ?? o.resolvedValue)) }
        rows = list
        var visible = Int(Self.num(cfg?["wheel_visible_rows"], 5, 3, 9).rounded())
        if visible % 2 == 0 { visible += 1 }
        visibleRows = visible
        rowHeight = Self.num(cfg?["wheel_row_height"], 32, 24, 72)
        fontSize = Self.num(cfg?["wheel_font_size"], 17, 12, 32)
        band = Self.str(cfg?["wheel_band_color"]) ?? Self.defaultBand
        ink = Self.str(cfg?["text_color"])
    }

    var hasPlaceholderRow: Bool { rows.first?.value == nil && !rows.isEmpty }

    /// The row the wheel opens on: the stored answer's, else `default_value`'s, else the first.
    func startRow(stored: Any?, defaultValue: Any?) -> Int {
        func find(_ v: Any?) -> Int? {
            let raw = (v as? AnyCodable)?.value ?? v
            let s: String?
            if let n = raw as? Int { s = String(n) }
            else if let d = raw as? Double, !(raw is Bool) { s = d == d.rounded() ? String(Int(d)) : String(d) }
            else { s = Self.str(raw) }
            guard let s else { return nil }
            return rows.firstIndex { $0.value == s }
        }
        return find(stored) ?? find(defaultValue) ?? 0
    }

    private static let fade: [(Double, Double)] = [(1, 1), (0.55, 0.9), (0.3, 0.8), (0.12, 0.7)]

    /// Opacity and scale of a row `distance` rows from the centre (fractional while it spins); linear between whole rows.
    static func rowStyle(_ distance: Double) -> (opacity: Double, scale: Double) {
        let d = min(abs(distance), Double(fade.count - 1))
        let i = min(Int(d.rounded(.down)), fade.count - 2)
        let t = d - Double(i)
        func r3(_ x: Double) -> Double { (x * 1000).rounded() / 1000 }
        return (r3(fade[i].0 + (fade[i + 1].0 - fade[i].0) * t), r3(fade[i].1 + (fade[i + 1].1 - fade[i].1) * t))
    }

    private static func fmt(_ n: Double) -> String { n == n.rounded() ? String(Int(n)) : String(n) }

    /// The one-line summary the shared fixture compares across the three renderers.
    func summary(start: Int) -> String {
        let fade = [0, 0.5, 1, 2, 3, 4].map { d -> String in let s = Self.rowStyle(d); return "\(Self.fmt(s.opacity))/\(Self.fmt(s.scale))" }
            .joined(separator: ",")
        let rowText = rows.map { $0.value == nil ? "(\($0.label))" : $0.label }.joined(separator: "|")
        return "rows:\(rowText);start:\(start);vis:\(visibleRows);h:\(Self.fmt(rowHeight));font:\(Self.fmt(fontSize));band:\(band);ink:\(ink ?? "-");fade:\(fade)"
    }
}

/// The drum: the band behind the centre row, every row placed by its distance from the centre and faded / shrunk by it.
/// A drag spins it row by row and lets go on the nearest row; a tap on a row picks it; VoiceOver adjusts it up and down.
struct SelectTextWheel: View {
    let look: SelectWheelLook
    let selectedRow: Int
    let ink: Color
    let name: String
    let onPick: (Int) -> Void

    @State private var drag: CGFloat = 0

    var body: some View {
        let h = CGFloat(look.rowHeight)
        let half = look.visibleRows / 2
        let position = Double(selectedRow) - Double(drag / h)
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(hex: look.band))
                .frame(height: h)
                .offset(y: CGFloat(half) * h)
            ForEach(Array(look.rows.enumerated()), id: \.offset) { i, row in
                let d = Double(i) - position
                if abs(d) <= Double(half) + 1 {
                    let st = SelectWheelLook.rowStyle(d)
                    Text(row.label)
                        .font(.system(size: CGFloat(look.fontSize)))
                        .foregroundColor(ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .scaleEffect(CGFloat(st.scale))
                        .opacity(st.opacity)
                        .frame(maxWidth: .infinity)
                        .frame(height: h)
                        .contentShape(Rectangle())
                        .offset(y: CGFloat(Double(half) + d) * h)
                        .onTapGesture { pick(i) }
                }
            }
        }
        .frame(height: h * CGFloat(look.visibleRows), alignment: .top)
        .frame(maxWidth: .infinity)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { drag = $0.translation.height }
                .onEnded { v in
                    let target = Int((Double(selectedRow) - Double(v.predictedEndTranslation.height / h)).rounded())
                    pick(min(max(target, 0), max(look.rows.count - 1, 0)))
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(look.rows.indices.contains(selectedRow) ? look.rows[selectedRow].label : "")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if selectedRow + 1 < look.rows.count { pick(selectedRow + 1) }
            case .decrement: if selectedRow > 0 { pick(selectedRow - 1) }
            @unknown default: break
            }
        }
        .accessibilityIdentifier("select_wheel")
    }

    private func pick(_ row: Int) {
        withAnimation(.easeOut(duration: 0.2)) {
            drag = 0
            onPick(row)
        }
    }
}

extension SelectWheelLook {
    /// Whether the wheel writes its first option as the answer when the question shows: a wheel with no placeholder row
    /// always has an option in its band, so that is the answer, required or not. Android `SelectWheelLook.writesFirstRow`.
    static func writesFirstRow(_ block: ContentBlock) -> Bool {
        let style = ((block.field_config?["display_style"]?.value as? String) ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        return style == "wheel" && str(block.field_placeholder) == nil
    }

    /// A wheel pick, always a single answer: "" (the placeholder row) clears it, an option's value records that option.
    /// Returns the option whose sheet the pick opens. Android `SelectWheelLook.recordPick`.
    @discardableResult
    static func recordPick(value: String, options: [InputOption], block: ContentBlock, inputValues: inout [String: Any],
                           store: SelectedOptionStore = .shared) -> InputOption? {
        let fieldId = block.field_id ?? block.id
        guard !value.isEmpty, let option = options.first(where: { $0.resolvedValue == value }) else {
            inputValues[fieldId] = ""
            store.clear(fieldId: fieldId)
            return nil
        }
        inputValues[fieldId] = option.resolvedValue
        store.record(fieldId: fieldId, option: option)
        return SelectOptionSheet.opened(by: option)
    }
}
