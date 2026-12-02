import SwiftUI

// MARK: - interactive elements
//
// These were static renders in ContentBlockRendererView; STEP-2 makes them gesture-driven with local
// optimistic @State that works regardless of the delegate. Each writes `inputValues[field_id ?? id]` and
// fires `onInteract(blockId, action, value)` at its pinned trigger so the host delegate can push backend
// state (field_config overrides / advance) back into the live step. REUSES existing field_config keys.

/// Fold host-pushed per-block `field_config` overrides onto a block at READ TIME.
/// ContentBlock is immutable, so we JSON round-trip a mutable copy (mirrors `resolveBlockBindings`), overlay
/// `overrides[block.id]` key-by-key (override wins), and decode back. Empty/absent overrides → the block is
/// returned unchanged. Applied UNCONDITIONALLY at the render call site (not inside resolveBlockBindings,
/// which early-returns raw blocks that have no bindings — i.e. every element).
func resolvedFieldConfig(_ block: ContentBlock, _ overrides: [String: [String: Any]]) -> ContentBlock {
    guard let patch = overrides[block.id], !patch.isEmpty else { return block }
    guard let data = try? JSONEncoder().encode(block),
          var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return block
    }
    var fc = (json["field_config"] as? [String: Any]) ?? [:]
    for (k, v) in patch { fc[k] = v }
    json["field_config"] = fc
    guard let updated = try? JSONSerialization.data(withJSONObject: json),
          let resolved = try? JSONDecoder().decode(ContentBlock.self, from: updated) else {
        return block
    }
    return resolved
}

/// Replace a block's `field_options` with host-supplied ones from a refresh interaction.
///
/// Separate from `resolvedFieldConfig` because options are a SIBLING of `field_config`, not a key
/// inside it: merging them into `field_config` would compile, do nothing visible, and look fixed.
func resolvedFieldOptions(_ block: ContentBlock, _ overrides: [String: [InputOption]]) -> ContentBlock {
    guard let replacement = overrides[block.id] else { return block }
    guard let data = try? JSONEncoder().encode(block),
          var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let optData = try? JSONEncoder().encode(replacement),
          let optJson = try? JSONSerialization.jsonObject(with: optData) as? [[String: Any]] else {
        return block
    }
    json["field_options"] = optJson
    guard let updated = try? JSONSerialization.data(withJSONObject: json),
          let resolved = try? JSONDecoder().decode(ContentBlock.self, from: updated) else {
        return block
    }
    return resolved
}

// MARK: - OTP / code input

/// OTP boxes backed by a hidden numeric TextField. Tapping focuses the field; on reaching
/// `otp_length` digits it writes `inputValues[fid]` and fires `("otp_entered", code)`.
struct OTPInputBlockView: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]
    var onInteract: (String, String, String?) -> Void = { _, _, _ in }

    @State private var entered: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        let rawLen = (block.field_config?["otp_length"]?.value as? Int)
            ?? cfgDouble(block.field_config?["otp_length"]).map { Int($0) } ?? 6
        let length = min(max(rawLen, 2), 10)
        let fieldId = block.field_id ?? block.id
        let accent = Color(hex: block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let boxBg = Color(hex: block.bg_color ?? "#1F2937")
        // Device QA (2026-08-04): box border/text were hardcoded (accent/gray + white). When set,
        // border_color overrides the resting border (active box keeps the accent focus ring);
        // text_color overrides the digit. Parity w/ Android.
        let borderOverride = block.border_color.map { Color(hex: $0) }
        let digitColor = Color(hex: block.text_color ?? "#FFFFFF")
        let chars = Array(entered)

        return ZStack {
            // Hidden field captures keyboard input; nearly invisible so it never affects layout/snapshots.
            TextField("", text: Binding(
                get: { entered },
                set: { newVal in
                    let filtered = String(newVal.filter { $0.isNumber }.prefix(length))
                    entered = filtered
                    if filtered.count == length {
                        inputValues[fieldId] = filtered
                        onInteract(block.id, "otp_entered", filtered)
                    }
                }
            ))
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .focused($focused)
            .frame(width: 1, height: 1)
            .opacity(0.01)
            .accessibilityLabel(block.field_label ?? "Verification code")

            HStack(spacing: 8) {
                ForEach(0..<length, id: \.self) { i in
                    let ch: Character? = i < chars.count ? chars[i] : nil
                    let isActive = i == chars.count
                    ZStack {
                        RoundedRectangle(cornerRadius: 10).fill(boxBg)
                        if let ch = ch {
                            Text(String(ch)).font(.system(size: 22, weight: .semibold)).foregroundColor(digitColor)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isActive ? accent : (ch != nil ? (borderOverride ?? accent.opacity(0.5)) : (borderOverride?.opacity(0.35) ?? Color.gray.opacity(0.35))),
                                    lineWidth: (isActive || ch != nil) ? 2 : 1)
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
        }
        .onAppear {
            // Seed from prior input / preview value so re-entry + snapshots keep the entered code.
            if entered.isEmpty {
                entered = (inputValues[fieldId] as? String)
                    ?? (block.field_config?["otp_value"]?.value as? String) ?? ""
            }
        }
    }
}

// MARK: - Press-and-hold to confirm

/// A pill that fills left→right while held. A `DragGesture(minimumDistance: 0)` starts a hold
/// timer; on full hold it writes `inputValues[fid] = true` and fires `("confirmed", nil)`. Releasing early
/// rewinds. `hold_progress` seeds the initial (static preview) fill.
struct PressHoldConfirmBlockView: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]
    var onInteract: (String, String, String?) -> Void = { _, _, _ in }

    @State private var progress: Double = 0
    @State private var holding = false
    @State private var confirmed = false
    @State private var timer: Timer?

    private let holdDuration: Double = 1.2  // seconds to fill

    var body: some View {
        let accent = Color(hex: block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        // Device QA — track background (bg_color; default #1F2937), the filled-state label (confirm_text;
        // default "✓"), and optional above/below labels (label_above/label_below) in text_color (default
        // #111827). Parity w/ Android PressHoldConfirmBlock + console preview.
        let track = Color(hex: block.bg_color ?? "#1F2937")
        let text = block.text ?? "Hold to confirm"
        let confirmText = (block.field_config?["confirm_text"]?.value as? String) ?? "✓"
        let labelAbove = block.field_config?["label_above"]?.value as? String
        let labelBelow = block.field_config?["label_below"]?.value as? String
        let labelColor = Color(hex: block.text_color ?? "#111827")
        let fieldId = block.field_id ?? block.id

        return VStack(spacing: 8) {
            if let above = labelAbove, !above.isEmpty {
                Text(above).font(.system(size: 14)).foregroundColor(labelColor)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(track)
                    Rectangle().fill(accent).frame(width: geo.size.width * CGFloat(progress))
                    Text(confirmed ? confirmText : text)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .contentShape(RoundedRectangle(cornerRadius: 28))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            guard !confirmed, !holding else { return }
                            startHold(fieldId: fieldId)
                        }
                        .onEnded { _ in
                            guard !confirmed else { return }
                            cancelHold()
                        }
                )
            }
            .frame(height: 56)
            .frame(maxWidth: .infinity)
            if let below = labelBelow, !below.isEmpty {
                Text(below).font(.system(size: 14)).foregroundColor(labelColor)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .onAppear {
            // Seed static preview progress (snapshots); a real hold overwrites it.
            if progress == 0 {
                progress = min(max(cfgDouble(block.field_config?["hold_progress"]) ?? 0, 0), 1)
            }
        }
        .onDisappear { timer?.invalidate() }
    }

    private func startHold(fieldId: String) {
        holding = true
        timer?.invalidate()
        let tick = 0.02
        timer = Timer.scheduledTimer(withTimeInterval: tick, repeats: true) { t in
            DispatchQueue.main.async {
                progress = min(progress + tick / holdDuration, 1)
                if progress >= 1 {
                    t.invalidate()
                    holding = false
                    confirmed = true
                    inputValues[fieldId] = true
                    onInteract(block.id, "confirmed", nil)
                }
            }
        }
    }

    private func cancelHold() {
        holding = false
        timer?.invalidate()
        withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
    }
}

// MARK: - Memory / pair-match grid

/// Tap flips a face-down card; two face-up cards resolve to match (stay up, fire `("pair_matched",
/// symbol)`) or mismatch (flip back). When all cards are matched it fires `("completed", nil)`. Initial card
/// `state`s seed the grid (preview parity).
struct MemoryMatchBlockView: View {
    let block: ContentBlock
    var onInteract: (String, String, String?) -> Void = { _, _, _ in }

    @State private var states: [String] = []
    @State private var flippedUp: [Int] = []
    @State private var busy = false

    var body: some View {
        let rawCols = (block.field_config?["match_columns"]?.value as? Int)
            ?? cfgDouble(block.field_config?["match_columns"]).map { Int($0) } ?? 3
        let cols = min(max(rawCols, 2), 5)
        let cardsRaw = (block.field_config?["match_cards"]?.value as? [Any]) ?? []
        let cards: [[String: Any]] = cardsRaw.compactMap { $0 as? [String: Any] }
        let symbols: [String] = cards.map { ($0["symbol"] as? String) ?? "" }
        let accent = Color(hex: block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let matchedCol = Color(hex: "#10B981")
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: cols)

        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Array(cards.enumerated()), id: \.offset) { idx, _ in
                let state = idx < states.count ? states[idx] : "down"
                let bg: Color = state == "up" ? .white : (state == "matched" ? matchedCol.opacity(0.18) : accent.opacity(0.16))
                let border: Color = state == "up" ? accent : (state == "matched" ? matchedCol : accent.opacity(0.4))
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(bg)
                    if state == "down" {
                        Text("?").font(.system(size: 26, weight: .bold)).foregroundColor(accent)
                    } else {
                        Text(symbols[idx]).font(.system(size: 28))
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(border, lineWidth: 2))
                .contentShape(RoundedRectangle(cornerRadius: 12))
                .onTapGesture { flip(idx, symbols: symbols) }
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            if states.isEmpty {
                states = cards.map { ($0["state"] as? String) ?? "down" }
            }
        }
    }

    private func flip(_ idx: Int, symbols: [String]) {
        guard !busy, idx < states.count, states[idx] == "down" else { return }
        states[idx] = "up"
        flippedUp.append(idx)
        guard flippedUp.count == 2 else { return }
        let a = flippedUp[0], b = flippedUp[1]
        if a < symbols.count, b < symbols.count, symbols[a] == symbols[b] {
            states[a] = "matched"; states[b] = "matched"
            flippedUp = []
            onInteract(block.id, "pair_matched", symbols[a])
            if states.allSatisfy({ $0 == "matched" }) {
                onInteract(block.id, "completed", nil)
            }
        } else {
            busy = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                if a < states.count { states[a] = "down" }
                if b < states.count { states[b] = "down" }
                flippedUp = []
                busy = false
            }
        }
    }
}

// MARK: - Month calendar

/**
 flows10 — what a month calendar draws: its months (with the arrows moved `nav` months from the authored one), the
 greyed-out future days, whether the ‹ › arrows show and which way they go, and its ink. Twin of Android
 `CalendarMonthModel` and the console's `calendarMonthModel` (src/lib/onboarding/calendar-month.ts); shared fixture
 `dto_parsing/calendar_month_model`. Every new key unset = the calendar as it shipped.
 */
struct CalendarMonthModel {
    struct Month: Equatable {
        let index: Int          // months from the authored one
        let label: String
        let year: Int
        let month: Int
        let days: Int
        let offset: Int         // weekday of the 1st, 0 = Sunday
        let today: Int          // -1 when today is not in this month
        let disabledFrom: Int?  // days from this one on are greyed and cannot be picked
    }

    static let navLimit = 120
    static let monthNames = ["January", "February", "March", "April", "May", "June",
                             "July", "August", "September", "October", "November", "December"]

    let months: [Month]
    let showNav: Bool
    let canPrev: Bool
    let canNext: Bool
    let useIso: Bool
    let dayColor: String?
    let weekdayColor: String?
    let monthLabelColor: String?

    static func daysIn(_ year: Int, _ month: Int) -> Int {
        let table = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        let m = min(max(month, 1), 12)
        if m == 2 && ((year % 4 == 0 && year % 100 != 0) || year % 400 == 0) { return 29 }
        return table[m - 1]
    }

    static func addMonths(_ year: Int, _ month: Int, _ delta: Int) -> (Int, Int) {
        let total = (month - 1) + delta
        let y = year + Int((Double(total) / 12).rounded(.down))
        return (y, ((total % 12) + 12) % 12 + 1)
    }

    /// "June 2026" → (2026, 6); falls back to (2026, 6) so all surfaces agree.
    static func parseBaseMonth(_ label: String) -> (Int, Int) {
        var month = 6
        var year = 2026
        for p in label.lowercased().split(separator: " ").map(String.init) {
            if let idx = monthNames.firstIndex(where: { $0.lowercased().hasPrefix(p) || p.hasPrefix($0.lowercased()) }) {
                month = idx + 1
            } else if let y = Int(p), y > 1900 && y < 3000 {
                year = y
            }
        }
        return (year, month)
    }

    private static func int(_ v: AnyCodable?, _ fallback: Int) -> Int {
        if let i = v?.value as? Int { return i }
        if let d = cfgDouble(v), d.isFinite { return Int(d) }
        return fallback
    }
    private static func color(_ v: AnyCodable?) -> String? {
        guard let s = v?.value as? String, !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return s
    }

    init(fieldConfig cfg: [String: AnyCodable]?, nav navOffset: Int = 0) {
        let monthLabel = (cfg?["month_label"]?.value as? String) ?? "June 2026"
        let daysInMonth = min(max(Self.int(cfg?["days_in_month"], 30), 0), 31)
        let startOffset = min(max(Self.int(cfg?["start_offset"], 0), 0), 6)
        let today = Self.int(cfg?["today"], -1)
        let monthsShown = min(max(Self.int(cfg?["months_shown"], 1), 1), 12)
        let showNav = (cfg?["show_nav_arrows"]?.value as? Bool) == true && monthsShown == 1
        let disableFuture = (cfg?["disable_future"]?.value as? Bool) == true && today >= 1
        let upper = disableFuture ? 0 : Self.navLimit
        let nav = showNav ? min(max(navOffset, -Self.navLimit), upper) : 0
        let (baseYear, baseMonth) = Self.parseBaseMonth(monthLabel)

        func offsetAt(_ index: Int) -> Int {
            var off = startOffset
            if index > 0 {
                var prevDays = daysInMonth
                for i in 1...index {
                    off = (off + prevDays) % 7
                    let (y, m) = Self.addMonths(baseYear, baseMonth, i)
                    prevDays = Self.daysIn(y, m)
                }
            } else if index < 0 {
                for i in stride(from: -1, through: index, by: -1) {
                    let (y, m) = Self.addMonths(baseYear, baseMonth, i)
                    off = (((off - Self.daysIn(y, m)) % 7) + 7) % 7
                }
            }
            return off
        }

        var list: [Month] = []
        for i in 0..<monthsShown {
            let index = nav + i
            let disabledFrom: Int? = !disableFuture ? nil : index < 0 ? nil : index > 0 ? 1 : (today + 1 <= daysInMonth ? today + 1 : nil)
            if index == 0 {
                list.append(Month(index: 0, label: monthLabel, year: baseYear, month: baseMonth, days: daysInMonth, offset: startOffset, today: today, disabledFrom: disabledFrom))
            } else {
                let (y, m) = Self.addMonths(baseYear, baseMonth, index)
                list.append(Month(index: index, label: "\(Self.monthNames[m - 1]) \(y)", year: y, month: m, days: Self.daysIn(y, m), offset: offsetAt(index), today: -1, disabledFrom: disabledFrom))
            }
        }
        months = list
        self.showNav = showNav
        canPrev = showNav && nav > -Self.navLimit
        canNext = showNav && nav < upper
        useIso = monthsShown > 1 || showNav
        dayColor = Self.color(cfg?["day_color"])
        weekdayColor = Self.color(cfg?["weekday_color"])
        monthLabelColor = Self.color(cfg?["month_label_color"])
    }

    /// The one-line summary the shared fixture compares across the three renderers.
    var summary: String {
        let ms = months.map { "\($0.label)|\($0.days)|\($0.offset)|\($0.today)|\($0.disabledFrom.map(String.init) ?? "-")" }.joined(separator: ";")
        return "\(ms)|nav:\(showNav ? 1 : 0)\(canPrev ? "<" : "")\(canNext ? ">" : "")|iso:\(useIso ? 1 : 0)|ink:\(dayColor ?? "-"),\(weekdayColor ?? "-"),\(monthLabelColor ?? "-")"
    }
}

/**
 #2788 — a month calendar's type: the weekday header's letters (`weekday_format`: `letter` S M T, the default; `short`
 Sun Mon; `short_upper` SUN MON) and size (`weekday_font_size`, 8–24, unset 12), the day numerals' size (`day_font_size`,
 10–32, unset 15), the month heading's size (`month_label_font_size`, 12–36, unset 20) and weight
 (`month_label_font_weight`, 100–900, unset 700), and a › after the heading (`month_label_chevron`). Unset = the calendar
 as it shipped. Twin of Android `CalendarMonthLook` and the console's `calendarMonthLook`; shared fixture
 `dto_parsing/calendar_month_look`.
 */
struct CalendarMonthLook: Equatable {
    static let weekdaySets: [String: [String]] = [
        "letter": ["S", "M", "T", "W", "T", "F", "S"],
        "short": ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
        "short_upper": ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"],
    ]

    let weekdays: [String]
    let weekdayFontSize: Double
    let dayFontSize: Double
    let monthLabelFontSize: Double
    let monthLabelFontWeight: Int
    let monthLabelChevron: Bool

    private static func num(_ raw: Any?, _ fallback: Double, _ lo: Double, _ hi: Double) -> Double {
        guard let n = BlockLooks.number(raw) else { return fallback }
        return BlockLooks.clamp(n, lo, hi)
    }

    init(fieldConfig cfg: [String: Any]?) {
        let fmt = ((cfg?["weekday_format"] as? String) ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        weekdays = Self.weekdaySets[fmt] ?? Self.weekdaySets["letter"]!
        weekdayFontSize = Self.num(cfg?["weekday_font_size"], 12, 8, 24)
        dayFontSize = Self.num(cfg?["day_font_size"], 15, 10, 32)
        monthLabelFontSize = Self.num(cfg?["month_label_font_size"], 20, 12, 36)
        monthLabelFontWeight = Int((Self.num(cfg?["month_label_font_weight"], 700, 100, 900) / 100).rounded()) * 100
        let chev = cfg?["month_label_chevron"]
        monthLabelChevron = (chev as? Bool) == true || (chev as? String) == "true"
    }

    var headingWeight: Font.Weight {
        switch monthLabelFontWeight {
        case ..<200: return .thin
        case ..<300: return .ultraLight
        case ..<400: return .light
        case ..<500: return .regular
        case ..<600: return .medium
        case ..<700: return .semibold
        case ..<800: return .bold
        case ..<900: return .heavy
        default: return .black
        }
    }

    private static func fmt(_ n: Double) -> String { n == n.rounded() ? String(Int(n)) : String(n) }

    /// The one-line summary the shared fixture compares across the three renderers.
    var summary: String {
        "wd:\(weekdays.joined(separator: ","))@\(Self.fmt(weekdayFontSize))|day:\(Self.fmt(dayFontSize))|label:\(Self.fmt(monthLabelFontSize))/\(monthLabelFontWeight)|chev:\(monthLabelChevron ? 1 : 0)"
    }
}

/// Month calendar. Renders `months_shown` (default 1) consecutive month grids stacked vertically.
/// SINGLE mode (`range_selectable` false): tapping an in-month day highlights it. For a single displayed
/// month this preserves the legacy contract — `inputValues[fid] = day` (Int) and `("day_selected", String(day))`
/// — and `selected_days`/`today` seed the first month. For multi-month single-select it writes the ISO date.
/// RANGE mode (`range_selectable` true): tapping two dates selects an inclusive range and persists
/// `inputValues[fid] = ["start": "yyyy-MM-dd", "end": "yyyy-MM-dd"]`, firing `("range_selected", "start..end")`.
/// NOTE (deferred, needs device verification): continuous vertical scroll paging + drag-to-select the range are
/// not implemented — this renders all N months stacked and uses tap-two-dates selection.
struct CalendarMonthBlockView: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]
    var onInteract: (String, String, String?) -> Void = { _, _, _ in }

    @State private var selectedDay: Int? = nil      // legacy single-month day-number selection
    @State private var selectedIso: String? = nil   // multi-month single-select ISO
    @State private var rangeStart: String? = nil
    @State private var rangeEnd: String? = nil
    /// flows10 — months the ‹ › arrows have moved from the authored month (`show_nav_arrows`).
    @State private var navOffset: Int = 0

    private func iso(_ y: Int, _ m: Int, _ d: Int) -> String {
        String(format: "%04d-%02d-%02d", y, m, d)
    }

    var body: some View {
        let fieldId = block.field_id ?? block.id
        // flows10 — months, arrows, greyed future days and ink from `CalendarMonthModel` (fixture
        // `calendar_month_model`); every new key unset draws the calendar as it shipped.
        let model = CalendarMonthModel(fieldConfig: block.field_config, nav: navOffset)
        let rangeSelectable = (block.field_config?["range_selectable"]?.value as? Bool) ?? false

        return VStack(spacing: 20) {
            ForEach(model.months, id: \.index) { m in
                monthGrid(m, model: model, fieldId: fieldId, rangeSelectable: rangeSelectable)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func monthGrid(_ m: CalendarMonthModel.Month, model: CalendarMonthModel, fieldId: String, rangeSelectable: Bool) -> some View {
        let cfg = block.field_config
        let monthsShown = model.months.count
        let seededDays = ((cfg?["selected_days"]?.value as? [Any]) ?? []).compactMap { ($0 as? Int) ?? ($0 as? Double).map { Int($0) } }
        let accent = Color(hex: block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let dayInk = model.dayColor.map { Color(hex: $0) } ?? Color.white.opacity(0.9)
        let weekdayInk = model.weekdayColor.map { Color(hex: $0) } ?? Color.white.opacity(0.5)
        let labelInk = model.monthLabelColor.map { Color(hex: $0) } ?? Color.white
        // #2788 — weekday letters / size, day numeral size, month heading size / weight and its › (`CalendarMonthLook`).
        let look = CalendarMonthLook(fieldConfig: cfg?.mapValues { $0.value })
        let weekdays = look.weekdays
        let cells = (0..<(m.offset + m.days)).map { $0 - m.offset + 1 }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

        VStack(spacing: 8) {
            if model.showNav {
                HStack(spacing: 12) {
                    monthHeading(m.label, look: look, ink: labelInk, accent: accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { navOffset -= 1 } label: {
                        Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold))
                            .foregroundColor(model.canPrev ? accent : labelInk.opacity(0.3))
                            .frame(width: 32, height: 32)
                    }
                    .disabled(!model.canPrev)
                    .accessibilityLabel("Previous month")
                    Button { navOffset += 1 } label: {
                        Image(systemName: "chevron.right").font(.system(size: 18, weight: .semibold))
                            .foregroundColor(model.canNext ? accent : labelInk.opacity(0.3))
                            .frame(width: 32, height: 32)
                    }
                    .disabled(!model.canNext)
                    .accessibilityLabel("Next month")
                }
            } else {
                monthHeading(m.label, look: look, ink: labelInk, accent: accent).frame(maxWidth: .infinity)
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(weekdays[i]).font(.system(size: CGFloat(look.weekdayFontSize), weight: .medium)).foregroundColor(weekdayInk).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    let inMonth = day >= 1 && day <= m.days
                    let disabled = inMonth && m.disabledFrom.map { day >= $0 } == true
                    let isoStr = inMonth ? iso(m.year, m.month, day) : ""
                    // Selection state
                    let isRangeStart = rangeSelectable && rangeStart != nil && isoStr == rangeStart
                    let isRangeEnd = rangeSelectable && rangeEnd != nil && isoStr == rangeEnd
                    let inRange = rangeSelectable && rangeStart != nil && rangeEnd != nil && isoStr > rangeStart! && isoStr < rangeEnd!
                    let singleSel: Bool = {
                        guard !rangeSelectable, inMonth, !disabled else { return false }
                        if !model.useIso { return (m.index == 0 && seededDays.contains(day)) || selectedDay == day }
                        return selectedIso == isoStr || (selectedIso == nil && monthsShown <= 1 && m.index == 0 && seededDays.contains(day))
                    }()
                    let isSelected = isRangeStart || isRangeEnd || singleSel
                    let isToday = inMonth && day == m.today
                    ZStack {
                        if inMonth {
                            if inRange {
                                Rectangle().fill(accent.opacity(0.22)).frame(height: 34).frame(maxWidth: .infinity)
                            }
                            Circle().fill(isSelected ? accent : Color.clear).frame(width: 34, height: 34)
                            if isToday && !isSelected {
                                Circle().stroke(accent, lineWidth: 1.5).frame(width: 34, height: 34)
                            }
                            Text("\(day)")
                                .font(.system(size: CGFloat(look.dayFontSize), weight: (isToday || isSelected) ? .bold : .regular))
                                .foregroundColor(isSelected ? .white : dayInk)
                                .opacity(disabled ? 0.3 : 1)
                        }
                    }
                    .frame(height: 42)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard inMonth, !disabled else { return }
                        if rangeSelectable {
                            handleRangeTap(isoStr, fieldId: fieldId)
                        } else if !model.useIso {
                            selectedDay = day
                            inputValues[fieldId] = day
                            onInteract(block.id, "day_selected", String(day))
                        } else {
                            selectedIso = isoStr
                            inputValues[fieldId] = isoStr
                            onInteract(block.id, "day_selected", isoStr)
                        }
                    }
                }
            }
        }
    }

    /// The month heading, and the › after it when `month_label_chevron` is on (`CalendarMonthLook`).
    private func monthHeading(_ label: String, look: CalendarMonthLook, ink: Color, accent: Color) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.system(size: CGFloat(look.monthLabelFontSize), weight: look.headingWeight)).foregroundColor(ink)
            if look.monthLabelChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: CGFloat(look.monthLabelFontSize) * 0.7, weight: .semibold))
                    .foregroundColor(accent)
                    .accessibilityLabel("Month chevron")
                    .accessibilityIdentifier("calendar.month_chevron")
            }
        }
    }

    private func handleRangeTap(_ isoStr: String, fieldId: String) {
        if rangeStart == nil || rangeEnd != nil {
            // start a fresh range
            rangeStart = isoStr
            rangeEnd = nil
            onInteract(block.id, "day_selected", isoStr)
        } else {
            // close the range (order the two endpoints)
            var s = rangeStart!
            var e = isoStr
            if e < s { swap(&s, &e) }
            rangeStart = s
            rangeEnd = e
            inputValues[fieldId] = ["start": s, "end": e]
            onInteract(block.id, "range_selected", "\(s)..\(e)")
        }
    }
}
