import SwiftUI
import UIKit

/// The date logic of the themed wheel: which days and months exist and may be picked. No view code, so the shared fixture
/// reads the same rules Android answers.
struct DateWheelModel {
    enum Column: String { case year, month, day, hour, minute, meridiem }

    var calendar: Calendar
    var minimum: Date
    var maximum: Date

    /// Gregorian-style calendars number months and years the way these columns assume. The others (Japanese eras, lunar leap
    /// months) keep the native wheel, which handles them correctly.
    static func supports(_ calendar: Calendar) -> Bool {
        switch calendar.identifier {
        case .gregorian, .iso8601, .buddhist: return true
        default: return false
        }
    }

    /// The day, month and year columns in the order this locale writes a date.
    static func dateColumns(locale: Locale) -> [Column] {
        let pattern = DateFormatter.dateFormat(fromTemplate: "yMMMd", options: 0, locale: locale) ?? "MMMdy"
        var seen: [Column] = []
        for ch in pattern {
            let column: Column?
            switch ch {
            case "y", "Y", "u": column = .year
            case "M", "L": column = .month
            case "d": column = .day
            default: column = nil
            }
            if let column, !seen.contains(column) { seen.append(column) }
        }
        return seen.count == 3 ? seen : [.month, .day, .year]
    }

    private func make(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
    }

    func parts(of date: Date) -> (year: Int, month: Int, day: Int, hour: Int, minute: Int) {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return (c.year ?? 2000, c.month ?? 1, c.day ?? 1, c.hour ?? 12, c.minute ?? 0)
    }

    var years: ClosedRange<Int> {
        let low = parts(of: minimum).year
        return low...max(low, parts(of: maximum).year)
    }

    func months(inYear year: Int) -> ClosedRange<Int> {
        let low = parts(of: minimum), high = parts(of: maximum)
        let first = year == low.year ? low.month : 1
        let last = year == high.year ? high.month : (calendar.range(of: .month, in: .year, for: make(year, 1, 1) ?? minimum)?.count ?? 12)
        return first...max(first, last)
    }

    func days(inYear year: Int, month: Int) -> ClosedRange<Int> {
        let low = parts(of: minimum), high = parts(of: maximum)
        let length = calendar.range(of: .day, in: .month, for: make(year, month, 1) ?? minimum)?.count ?? 31
        let first = (year == low.year && month == low.month) ? low.day : 1
        let last = (year == high.year && month == high.month) ? min(high.day, length) : length
        return first...max(first, last)
    }

    /// The nearest real, allowed date: the day comes down when the month is shorter, and the whole date stays inside the bounds.
    func clamped(year: Int, month: Int, day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        let length = calendar.range(of: .day, in: .month, for: make(year, month, 1) ?? minimum)?.count ?? 31
        let result = make(year, month, min(day, length), hour, minute) ?? minimum
        return min(max(result, minimum), maximum)
    }
}

/// What the date wheel stores for a pick, and the date a stored answer is read back as. `calendar` is Gregorian, in the
/// time zone the wheel draws in: the app's (`AnswerTime.zone`), for every mode.
///
/// A date-only answer is the calendar date the user saw, `yyyy-MM-dd`, as Android stores it. It is not a moment: written as
/// a UTC instant, local midnight east of UTC is the previous day, and every reader of the text got the wrong date.
enum DateWheelAnswer {
    /// The Bool a date wheel stores beside its answer while that answer is still the value it opened on (its
    /// `default_date_value`): the user has not chosen a date yet, so a CTA gated on the wheel stays inactive
    /// (`CtaDependencies`). Moving the wheel removes it. The answer itself is stored either way.
    static func untouchedKey(fieldId: String) -> String { "\(fieldId)_untouched" }

    static func string(for date: Date, mode: String, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        switch mode {
        case "year":
            return String(format: "%04d", c.year ?? 0)
        case "date":
            return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 1, c.day ?? 1)
        case "time":
            return AnswerTime.timeString(date, in: calendar.timeZone)
        default:
            return AnswerTime.dateTimeString(date, in: calendar.timeZone)
        }
    }

    /// The date a stored answer is shown as: four digits, `yyyy-MM-dd`, or an ISO instant (a time, or a date stored by an
    /// earlier release, which is shown as the local date it was picked on). Nil for anything else.
    static func date(from saved: String, calendar: Calendar) -> Date? {
        let text = saved.trimmingCharacters(in: .whitespaces)
        let digits = text.split(separator: "-", omittingEmptySubsequences: false)
        if digits.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }) {
            let parts = digits.compactMap { Int($0) }
            if parts.count == 1, digits[0].count == 4 {
                return calendar.date(from: DateComponents(year: parts[0], month: 6, day: 15, hour: 12))
            }
            if parts.count == 3, digits[0].count == 4, digits[1].count == 2, digits[2].count == 2 {
                let wanted = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)
                // A month or day out of range is refused, not rolled over into a real but different date.
                guard let date = calendar.date(from: wanted) else { return nil }
                let got = calendar.dateComponents([.year, .month, .day], from: date)
                guard got.year == parts[0], got.month == parts[1], got.day == parts[2] else { return nil }
                return date
            }
            return nil
        }
        return AnswerTime.date(from: text, in: calendar.timeZone) ?? ISO8601.date(from: text)
    }

    /// A date-only (or year) answer read back as the calendar day it names, placed on `calendar` (the app's). A
    /// `yyyy-MM-dd` or a year is that day. An older instant, which an earlier iOS release stored as the picked day's
    /// midnight on the phone, names the day it falls on in `phone`, the calendar it was written on: read in the app's
    /// zone it could be the day before or after.
    static func day(from saved: String, calendar: Calendar, phone: Calendar) -> Date? {
        guard let read = date(from: saved, calendar: calendar) else { return nil }
        let text = saved.trimmingCharacters(in: .whitespaces)
        guard text.contains("T") else { return read }
        let c = phone.dateComponents([.year, .month, .day], from: read)
        return calendar.date(from: DateComponents(year: c.year, month: c.month, day: c.day, hour: 12))
    }
}

/// The day, month, hour and minute columns loop, as the system wheels' do: their rows repeat, the wheel opens on the middle
/// copy, and after each settle it moves silently back to the middle copy of the same value, so there are always rows above
/// and below the band and scrolling past 31, December, 59 or 12 wraps round (at 1 January the day column shows 29-31 above
/// the band and the month column Oct-Dec, as the console and the source draw it). Year and AM/PM stay finite.
enum CyclicWheel {
    /// Rows a looping column holds at least, so no single fling can reach either end before the column recentres.
    static let minimumRows = 240

    static func isCyclic(_ column: DateWheelModel.Column) -> Bool { column == .day || column == .month || column == .hour || column == .minute }

    /// Copies of a `count`-row cycle: odd, so one sits in the middle, and at least three.
    static func cycles(count: Int) -> Int {
        guard count > 0 else { return 1 }
        let n = max(3, (minimumRows + count - 1) / count)
        return n % 2 == 0 ? n + 1 : n
    }

    /// The rows a column draws: one cycle of `items`, repeated.
    static func rows<T>(_ items: [T]) -> [T] {
        Array([[T]](repeating: items, count: cycles(count: items.count)).joined())
    }

    /// The index in one cycle that `row` shows.
    static func valueIndex(ofRow row: Int, count: Int) -> Int {
        count > 0 ? ((row % count) + count) % count : 0
    }

    /// The row of the middle copy that shows `valueIndex`: where a column opens.
    static func middleRow(forValueIndex valueIndex: Int, count: Int) -> Int {
        count * (cycles(count: count) / 2) + valueIndex
    }

    /// The middle copy of whatever `row` shows: the same value, drawn identically, with a full set of rows either side.
    static func recentred(row: Int, count: Int) -> Int {
        middleRow(forValueIndex: valueIndex(ofRow: row, count: count), count: count)
    }
}

/// The selection band takes the flow's highlight colour, on every surface.
enum DateWheelBand {
    static let opacity = 0.1
}

/// A wheel for dates and times drawn by the SDK, because UIKit's own wheel gives no control over its selection band.
struct ThemedDateWheel: View {
    @Binding var date: Date
    let range: ClosedRange<Date>
    let columns: [DateWheelModel.Column]
    let highlight: Color
    let text: Color
    let fontSize: CGFloat
    let authoredHeight: CGFloat?
    let lineColor: Color?
    let lineWidth: CGFloat
    /// Nil follows the locale.
    let use24Hour: Bool?
    let hapticOnScroll: Bool
    /// `wheel_month_format: "full"`: the month column names the months in full ("January"), not "Jan".
    var fullMonthNames: Bool = false
    /// `wheel_selected_font_weight`: the CSS weight of the row in the band (`DateWheelWeightLook`). Nil keeps it bold.
    var selectedWeight: Int? = nil
    /// `wheel_row_height`: the row pitch (`WheelCurveLook`); nil keeps the scaled 38.
    var authoredRowHeight: CGFloat? = nil
    /// `wheel_row_angle`: degrees a row turns per row on the drum; 0 keeps the flat wheel.
    var rowAngle: Double = 0
    /// `wheel_band_shape` / `wheel_column_layout` / `wheel_column_gap` (`WheelLayoutLook`); the default keeps the
    /// radius-8 band and even columns.
    var layout: WheelLayoutLook.Look = WheelLayoutLook.Look(capsule: false, packed: false, gap: WheelLayoutLook.defaultGap)
    /// `wheel_selected_font_size` / `wheel_row_scale` (`WheelRowLook`); the default keeps every row at `fontSize`,
    /// shrunk uniformly on a curved drum.
    var rows: WheelRowLook.Look = WheelRowLook.Look(selectedFontSize: nil, verticalOnly: false)
    /// `wheel_band_color` (`WheelBandColorLook`): the band drawn in that colour as authored; nil keeps the
    /// highlight at `DateWheelBand.opacity`.
    var bandColor: String? = nil

    @SwiftUI.Environment(\.calendar) private var calendar
    @SwiftUI.Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 38

    private var model: DateWheelModel { DateWheelModel(calendar: calendar, minimum: range.lowerBound, maximum: range.upperBound) }
    private var is24Hour: Bool {
        if let use24Hour { return use24Hour }
        return !(DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "").contains("a")
    }

    private func number(_ value: Int, pad: Int = 0) -> String { Self.number(value, pad: pad, locale: locale) }

    static func number(_ value: Int, pad: Int = 0, locale: Locale) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.usesGroupingSeparator = false
        f.minimumIntegerDigits = pad
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    private var monthNames: [String] {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = locale
        return (fullMonthNames ? f.standaloneMonthSymbols : f.shortStandaloneMonthSymbols) ?? []
    }

    /// The date in the band: the bound nearest an out-of-range date, so the band never shows a day the wheel cannot store.
    /// A wheel with no default and no answer holds today, which can sit outside the authored bounds.
    private var shown: Date { min(max(date, range.lowerBound), range.upperBound) }

    private func set(_ edit: (inout (year: Int, month: Int, day: Int, hour: Int, minute: Int)) -> Void) {
        var p = model.parts(of: shown)
        edit(&p)
        date = model.clamped(year: p.year, month: p.month, day: p.day, hour: p.hour, minute: p.minute)
    }

    private func items(for column: DateWheelModel.Column) -> (items: [WheelItem], selected: Int, name: String, pick: (Int) -> Void) {
        let p = model.parts(of: shown)
        switch column {
        case .year:
            return (model.years.map { WheelItem(value: $0, label: number($0)) }, p.year, "Year", { v in set { $0.year = v } })
        case .month:
            let names = monthNames
            return (model.months(inYear: p.year).map { WheelItem(value: $0, label: names.indices.contains($0 - 1) ? names[$0 - 1] : number($0)) }, p.month, "Month", { v in set { $0.month = v } })
        case .day:
            return (model.days(inYear: p.year, month: p.month).map { WheelItem(value: $0, label: number($0)) }, p.day, "Day", { v in set { $0.day = v } })
        case .hour:
            return (Self.timeItems(.hour, hour: p.hour, is24Hour: is24Hour, locale: locale), p.hour, "Hour", { v in set { $0.hour = v } })
        case .minute:
            return (Self.timeItems(.minute, hour: p.hour, is24Hour: is24Hour, locale: locale), p.minute, "Minute", { v in set { $0.minute = v } })
        case .meridiem:
            let f = DateFormatter()
            f.locale = locale
            return ([WheelItem(value: 0, label: f.amSymbol), WheelItem(value: 1, label: f.pmSymbol)], p.hour >= 12 ? 1 : 0, "AM or PM", { v in
                set { $0.hour = ($0.hour % 12) + (v == 1 ? 12 : 0) }
            })
        }
    }

    /// One cycle of the hour or minute column. A 12-hour column holds the half of the day `hour` is in (12, 1 … 11), so the
    /// AM/PM column stays the only way between the halves.
    static func timeItems(_ column: DateWheelModel.Column, hour: Int, is24Hour: Bool, locale: Locale) -> [WheelItem] {
        if column == .minute { return (0...59).map { WheelItem(value: $0, label: number($0, pad: 2, locale: locale)) } }
        let shown: (Int) -> Int = { h in is24Hour ? h : (h % 12 == 0 ? 12 : h % 12) }
        let values = is24Hour ? Array(0...23) : (hour >= 12 ? Array(12...23) : Array(0...11))
        return values.map { WheelItem(value: $0, label: number(shown($0), pad: is24Hour ? 2 : 0, locale: locale)) }
    }

    private var shownColumns: [DateWheelModel.Column] {
        columns.filter { $0 != .meridiem || !is24Hour }
    }

    /// a packed column's width: its widest value (`WheelLayoutLook.sizer`, else its own labels) at the band row's
    /// font, plus the 2pt each side a row label is inset by.
    static func packedColumnWidth(labels: [String], sizer: String?, fontSize: CGFloat, weight: UIFont.Weight) -> CGFloat {
        let font = WheelScrollView.font(size: fontSize, weight: weight)
        let texts = sizer.map { [$0] } ?? labels
        let widest = texts.map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) }.max() ?? 0
        return widest + 4
    }

    var body: some View {
        let rowHeight = authoredRowHeight ?? self.rowHeight
        let height = authoredHeight ?? rowHeight * 5
        // The heavier of the band row's weight and the other rows' regular: no row of the column is wider than this.
        let bandWeight: UIFont.Weight = selectedWeight.map { w -> UIFont.Weight in
            let ui = DateWheelWeightLook.uiWeight(w)
            return ui.rawValue < UIFont.Weight.regular.rawValue ? .regular : ui
        } ?? .bold
        ZStack {
            RoundedRectangle(cornerRadius: CGFloat(WheelLayoutLook.bandRadius(layout, rowHeight: Double(rowHeight))))
                .fill(bandColor.map { Color(hex: $0) } ?? highlight.opacity(DateWheelBand.opacity))
                .frame(height: rowHeight)
                .overlay(alignment: .top) { if let lineColor, lineWidth > 0 { Rectangle().fill(lineColor).frame(height: lineWidth) } }
                .overlay(alignment: .bottom) { if let lineColor, lineWidth > 0 { Rectangle().fill(lineColor).frame(height: lineWidth) } }
                .accessibilityHidden(true)
            HStack(spacing: layout.packed ? CGFloat(layout.gap) : 4) {
                ForEach(shownColumns, id: \.rawValue) { column in
                    let c = items(for: column)
                    WheelColumn(items: c.items, cyclic: CyclicWheel.isCyclic(column), selected: c.selected, name: c.name,
                                rowHeight: rowHeight, fontSize: fontSize,
                                highlight: UIColor(highlight), text: UIColor(text), haptic: hapticOnScroll, onSelect: c.pick,
                                centreWeight: selectedWeight, rowAngle: rowAngle,
                                centreFontSize: rows.selectedFontSize.map { CGFloat($0) }, verticalOnly: rows.verticalOnly)
                        // packed: as wide as the column's widest value; the HStack then sits centred in the wheel.
                        .frame(width: layout.packed
                               ? Self.packedColumnWidth(labels: c.items.map(\.label), sizer: WheelLayoutLook.sizer(column.rawValue),
                                                        fontSize: max(fontSize, rows.selectedFontSize.map { CGFloat($0) } ?? fontSize),
                                                        weight: bandWeight)
                               : nil)
                        .accessibilityIdentifier("date_wheel.\(column.rawValue)")
                }
            }
            // The columns are exactly the wheel, and nothing they draw leaves it.
            .frame(height: height)
            .clipped()
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("date_wheel")
    }
}

/// The vertical number wheel (`wheel_picker`) when it authors `highlight_color`: the date wheel's own column and band, because
/// `Picker(.wheel)` draws the system's grey band whatever colour is authored. The band is the highlight at
/// `DateWheelBand.opacity`, as on the date wheel and on Android; the rows take the authored text colour, the selected one bold.
struct ThemedNumberWheel: View {
    let labels: [String]
    let selected: Int
    let band: Color
    let ink: Color
    let fontSize: CGFloat
    /// The authored drum height; nil is five rows.
    let height: CGFloat?
    /// The authored row pitch (`visible_items` divides the drum into rows); nil is the date wheel's scaled 38.
    let authoredRowHeight: CGFloat?
    let name: String
    let haptic: Bool
    let onPick: (Int) -> Void

    @ScaledMetric(relativeTo: .body) private var scaledRowHeight: CGFloat = 38

    var body: some View {
        let row: CGFloat = authoredRowHeight ?? scaledRowHeight
        let drum: CGFloat = height ?? row * 5
        let items: [WheelItem] = labels.indices.map { WheelItem(value: $0, label: labels[$0]) }
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(band.opacity(DateWheelBand.opacity))
                .frame(height: row)
                .accessibilityHidden(true)
            WheelColumn(items: items, cyclic: false, selected: selected, name: name, rowHeight: row, fontSize: fontSize,
                        highlight: UIColor(ink), text: UIColor(ink), haptic: haptic, onSelect: onPick)
                .frame(height: drum)
                .clipped()
                .accessibilityIdentifier("number_wheel")
        }
        .frame(height: drum)
        .frame(maxWidth: .infinity)
    }
}

struct WheelItem: Equatable {
    let value: Int
    let label: String
}

/// One snapping column. A scroll view rather than `Picker(.wheel)`, whose selection band cannot be recoloured.
private struct WheelColumn: UIViewRepresentable {
    let items: [WheelItem]
    let cyclic: Bool
    let selected: Int
    let name: String
    let rowHeight: CGFloat
    let fontSize: CGFloat
    let highlight: UIColor
    let text: UIColor
    let haptic: Bool
    let onSelect: (Int) -> Void
    /// the CSS weight of the row in the band; nil keeps it bold.
    var centreWeight: Int? = nil
    /// the drum's curve in degrees per row; 0 is flat.
    var rowAngle: Double = 0
    /// the band row's font size; nil keeps `fontSize`.
    var centreFontSize: CGFloat? = nil
    /// the drum squashes rows only vertically.
    var verticalOnly: Bool = false

    func makeUIView(context: Context) -> WheelWindowView {
        WheelWindowView()
    }

    func updateUIView(_ view: WheelWindowView, context: Context) {
        view.rowHeight = rowHeight
        view.wheel.configure(items: items, cyclic: cyclic, selected: selected, name: name, rowHeight: rowHeight, fontSize: fontSize,
                             highlight: highlight, text: text, haptic: haptic, onSelect: onSelect, centreWeight: centreWeight,
                             rowAngle: rowAngle, centreFontSize: centreFontSize, verticalOnly: verticalOnly)
    }
}

/// The fixed window a column scrolls behind. Rows are clipped to it while they move, and fade out over the last row at
/// the top and bottom, as the system wheel's rows do, so a row never slides past the wheel's edge as a hard-cut line.
///
/// The fade lives on this view and not on the scroll view: a scroll view's layer moves with its content, so a mask on it
/// would scroll away with the rows (and lag behind a tap's animated glide).
final class WheelWindowView: UIView {
    let wheel = WheelScrollView()
    private let fade = CAGradientLayer()
    var rowHeight: CGFloat = 38 { didSet { if rowHeight != oldValue { setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        addSubview(wheel)
        let solid = UIColor.black
        fade.colors = [solid.withAlphaComponent(0), solid.withAlphaComponent(0.55), solid, solid, solid.withAlphaComponent(0.55),
                       solid.withAlphaComponent(0)].map(\.cgColor)
        layer.mask = fade
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if wheel.frame != bounds { wheel.frame = bounds }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        // Over one row from each edge: clear at the edge, 0.55 at the middle of the outermost row, solid by its inner edge.
        let edge = bounds.height > 0 ? min(0.5, rowHeight / bounds.height) : 0
        fade.locations = [0, edge / 2, edge, 1 - edge, 1 - edge / 2, 1].map { NSNumber(value: Double($0)) }
        CATransaction.commit()
    }
}

final class WheelScrollView: UIScrollView, UIScrollViewDelegate {
    /// One cycle of the column's values.
    private var items: [WheelItem] = []
    /// Whether the column loops ([CyclicWheel]).
    private var cyclic = false
    /// What the column draws: `items`, repeated when it loops.
    private var rows: [WheelItem] = []
    private var labels: [UILabel] = []
    private var rowHeight: CGFloat = 38
    private var fontSize: CGFloat = 18
    private var highlight: UIColor = .systemBlue
    private var rowText: UIColor = .label
    private var haptic = false
    private var onSelect: (Int) -> Void = { _ in }
    /// the CSS weight of the row in the band; nil keeps the bold trait.
    private var centreWeight: Int?
    /// the drum's curve in degrees per row (`WheelCurveLook`); 0 draws the rows flat.
    private var rowAngle: Double = 0
    /// the band row's font size (`WheelRowLook`); nil draws it at `fontSize`.
    private var centreFontSize: CGFloat?
    /// a curved row keeps its width and is squashed only vertically (`WheelRowLook`).
    private var verticalOnly = false
    private var name = ""
    private var selected = 0
    private var lastCentred = -1
    private let feedback = UISelectionFeedbackGenerator()
    private let tapDelegate = SimultaneousTap()

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        decelerationRate = .fast
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        // The onboarding root dismisses the keyboard on a tap; that tap must not cost the row its own.
        tap.delegate = tapDelegate
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(items: [WheelItem], cyclic: Bool = false, selected: Int, name: String, rowHeight: CGFloat, fontSize: CGFloat,
                   highlight: UIColor, text: UIColor, haptic: Bool, onSelect: @escaping (Int) -> Void, centreWeight: Int? = nil,
                   rowAngle: Double = 0, centreFontSize: CGFloat? = nil, verticalOnly: Bool = false) {
        let rebuilt = items != self.items || cyclic != self.cyclic || rowHeight != self.rowHeight || fontSize != self.fontSize
        self.items = items
        self.cyclic = cyclic
        if rebuilt { rows = cyclic ? CyclicWheel.rows(items) : items }
        self.selected = selected
        self.name = name
        self.rowHeight = rowHeight
        self.fontSize = fontSize
        self.highlight = highlight
        self.rowText = text
        self.haptic = haptic
        self.onSelect = onSelect
        self.centreWeight = centreWeight
        self.rowAngle = rowAngle
        self.centreFontSize = centreFontSize
        self.verticalOnly = verticalOnly
        accessibilityLabel = name
        if rebuilt { rebuild() }
        setNeedsLayout()
        if !isDragging && !isDecelerating { scroll(toValue: selected, animated: false) }
        styleRows()
    }

    /// The rows' font at `size` and `weight`, scaled with Dynamic Type as `rebuild` scales it.
    static func font(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: size, weight: weight))
    }

    private func rebuild() {
        labels.forEach { $0.removeFromSuperview() }
        let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: fontSize))
        labels = rows.map { item in
            let label = UILabel()
            label.text = item.label
            label.font = font
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            label.isAccessibilityElement = false
            addSubview(label)
            return label
        }
        lastCentred = -1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = NumberWheelRows.endPadding(drum: bounds.height, row: rowHeight)
        if contentInset.top != inset { contentInset = UIEdgeInsets(top: inset, left: 0, bottom: inset, right: 0) }
        contentSize = CGSize(width: bounds.width, height: rowHeight * CGFloat(rows.count))
        for (i, label) in labels.enumerated() {
            place(label, at: i)
        }
        if !isDragging && !isDecelerating { scroll(toValue: selected, animated: false) }
        styleRows()
    }

    /// Row `i`'s label: centred on its row, and at least as tall as its font's line. A row shorter than the line (a large
    /// `wheel_selected_font_size` in the band, or a tight `wheel_row_height`) used to make the label shrink its text to fit
    /// the row's height (`adjustsFontSizeToFitWidth`), so an authored 30 drew at about 27; the console draws the band row at
    /// its size and lets it overflow the row, as Android does. Width still shrinks a too-long label as before.
    private func place(_ label: UILabel, at i: Int) {
        // A frame is only defined for an identity transform; the curve is put back on by `applyCurve`.
        label.transform = .identity
        let h = max(rowHeight, ceil(label.font.lineHeight))
        label.frame = CGRect(x: 2, y: CGFloat(i) * rowHeight - (h - rowHeight) / 2, width: bounds.width - 4, height: h)
    }

    private var centredIndex: Int {
        let y = contentOffset.y + contentInset.top + rowHeight / 2
        return min(max(0, Int(y / rowHeight)), max(0, rows.count - 1))
    }

    private func offset(forIndex index: Int) -> CGFloat {
        CGFloat(index) * rowHeight - contentInset.top
    }

    /// The row that shows `value`. A looping column keeps the row already in the band when it shows that value and has
    /// a full copy of the cycle on either side (a tap's glide is not cut short), and otherwise takes the middle copy.
    ///
    /// The first and last copies never count as kept: before the first layout UIKit puts the column back at its top
    /// (row 0, which shows the first value of the cycle), and keeping that row left nothing above the band at 12 or 00.
    private func row(forValue value: Int) -> Int? {
        guard let index = items.firstIndex(where: { $0.value == value }) else { return nil }
        guard cyclic else { return index }
        let centre = centredIndex, count = items.count
        if centre >= count, centre < rows.count - count, rows[centre].value == value { return centre }
        return CyclicWheel.middleRow(forValueIndex: index, count: count)
    }

    /// A looping column at rest moves to the middle copy of the row in its band. The rows are identical, so nothing on
    /// screen changes, and there is a full set of rows either side again.
    private func recentre() {
        guard cyclic, !isTracking, !items.isEmpty else { return }
        let centre = centredIndex
        let middle = CyclicWheel.recentred(row: centre, count: items.count)
        guard middle != centre else { return }
        contentOffset = CGPoint(x: contentOffset.x, y: offset(forIndex: middle))
    }

    private func scroll(toValue value: Int, animated: Bool) {
        guard let index = row(forValue: value) else { return }
        let target = offset(forIndex: index)
        if abs(contentOffset.y - target) > 0.5 {
            setContentOffset(CGPoint(x: 0, y: target), animated: animated && !UIAccessibility.isReduceMotionEnabled)
        }
    }

    private func styleRows() {
        let centre = centredIndex
        for (i, label) in labels.enumerated() {
            label.textColor = i == centre ? highlight : rowText.withAlphaComponent(0.55)
            // an authored size for the band's row; every other row keeps `fontSize`.
            let size = i == centre ? (centreFontSize ?? fontSize) : fontSize
            if let centreWeight {
                // an authored weight for the band's row; every other row is regular.
                label.font = Self.font(size: size, weight: i == centre ? DateWheelWeightLook.uiWeight(centreWeight) : .regular)
            } else {
                // unset: the band's row bold (700), as the console and Android draw it. It used to add the bold TRAIT to
                // the label's font, which the system resolves per device: CI's iPhone 16 drew it ~13% lighter than an
                // authored 700, so the same unset wheel had two different band weights.
                label.font = Self.font(size: size, weight: i == centre ? .bold : .regular)
            }
            place(label, at: i)
        }
        accessibilityValue = rows.indices.contains(centre) ? rows[centre].label : nil
        applyCurve()
    }

    /// each row where `WheelCurveLook` puts it for its live distance from the band (shifted towards the band
    /// and scaled, hidden past 90°). A flat wheel leaves every row as laid out.
    private func applyCurve() {
        guard rowAngle > 0, rowHeight > 0 else { return }
        let band = contentOffset.y + bounds.height / 2
        for (i, label) in labels.enumerated() {
            let d = Double((CGFloat(i) * rowHeight + rowHeight / 2 - band) / rowHeight)
            let t = WheelCurveLook.transform(d: d, rowHeight: Double(rowHeight), angle: rowAngle)
            // `wheel_row_scale: "vertical"` keeps the row's width (`WheelRowLook.scaleX`).
            let sx = WheelRowLook.scaleX(WheelRowLook.Look(selectedFontSize: nil, verticalOnly: verticalOnly), scale: t.scale)
            label.transform = CGAffineTransform(translationX: 0, y: CGFloat(t.offset)).scaledBy(x: CGFloat(max(sx, 0.001)), y: CGFloat(max(t.scale, 0.001)))
            label.isHidden = !t.visible
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        applyCurve()
        let centre = centredIndex
        if centre != lastCentred {
            if haptic && lastCentred >= 0 && isTracking { feedback.selectionChanged() }
            lastCentred = centre
            styleRows()
        }
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        let raw = (targetContentOffset.pointee.y + contentInset.top) / rowHeight
        let index = min(max(0, Int(raw.rounded())), max(0, rows.count - 1))
        targetContentOffset.pointee.y = offset(forIndex: index)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { commit() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { if !decelerate { commit() } }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { commit() }

    private func commit() {
        guard rows.indices.contains(centredIndex) else { return }
        let value = rows[centredIndex].value
        recentre()
        if value != selected { selected = value; onSelect(value) }
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        tapRow(atY: gesture.location(in: self).y)
    }

    /// A tap at `y`, in the column's content coordinates: the row there is recorded at once and glides into the band.
    ///
    /// The offset is set outright and only its drawing is animated. A scroll view's own animated scroll moved the offset a
    /// frame at a time, and the layout pass on the first frame put the column back on the old value, so a tap did nothing.
    func tapRow(atY y: CGFloat) {
        let index = Int(y / rowHeight)
        guard rows.indices.contains(index), !isDragging, !isDecelerating else { return }
        let value = rows[index].value
        if value != selected {
            if haptic { feedback.selectionChanged() }
            selected = value
            onSelect(value)
        }
        let target = CGPoint(x: 0, y: offset(forIndex: index))
        if UIAccessibility.isReduceMotionEnabled {
            contentOffset = target
        } else {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) {
                self.contentOffset = target
            } completion: { _ in
                if !self.isDecelerating { self.recentre() }
            }
        }
        if UIAccessibility.isReduceMotionEnabled { recentre() }
        styleRows()
    }

    override func accessibilityIncrement() { step(1) }
    override func accessibilityDecrement() { step(-1) }

    /// A looping column wraps (59 → 00), as a swipe on it does; a finite one stops at its ends.
    private func step(_ delta: Int) {
        guard let index = items.firstIndex(where: { $0.value == selected }) else { return }
        let next = cyclic ? CyclicWheel.valueIndex(ofRow: index + delta, count: items.count) : index + delta
        guard items.indices.contains(next) else { return }
        let value = items[next].value
        selected = value
        onSelect(value)
        UIAccessibility.post(notification: .announcement, argument: items[next].label)
    }
}

/// Lets the row's tap recognise alongside a tap on a view behind the wheel.
private final class SimultaneousTap: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        !(other.view is UIScrollView)
    }
}

