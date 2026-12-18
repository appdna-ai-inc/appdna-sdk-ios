import SwiftUI

/// `plan_display_style: grouped_list`: every plan a row inside ONE card, with hairline dividers between rows.
///
/// Label (or a pack's count + unit) and subtitle on the left, the price (and a pack's per-unit line) on the right, a
/// check on the selected row. The card takes the section's unselected card colours and corner radius; the selected row
/// is tinted with the selection colour. Android `GroupedPlanList` and the console preview draw the same.
struct GroupedPlanListView: View {
    let plans: [PaywallPlan]
    let selectedPlanId: String?
    let selectPlan: (String) -> Void
    let loc: (String, String) -> String
    let cardStyle: PlanCardStyle
    let pageBackgroundHex: String?

    private var radius: CGFloat { cardStyle.cardCornerRadius ?? 12 }
    /// The selected check and its row tint: see `checkHex` (a border authored as the card's own fill would hide it).
    private var accent: Color {
        Color(hex: Self.checkHex(border: cardStyle.selectedBorderColor, selectedText: cardStyle.selectedTextColor, fillHex: fillHex,
                                 inkHex: PaywallTextDefaults.readableHex(on: fillHex), accentHex: AppDNA.brandAccentHex ?? "#6366F1"))
    }

    /// `selected_border_color`, unless it is the card's own fill (an author hiding the border), when the check would
    /// vanish into the card: then `selected_text_color`, else the card's readable ink. Unset border = the brand accent.
    static func checkHex(border: String?, selectedText: String?, fillHex: String, inkHex: String, accentHex: String) -> String {
        func nonBlank(_ s: String?) -> String? { s.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 } }
        guard let b = nonBlank(border) else { return accentHex }
        if b.lowercased() != fillHex.trimmingCharacters(in: .whitespaces).lowercased() { return b }
        return nonBlank(selectedText) ?? inkHex
    }
    /// A white card on a light page; white at 10% on a dark one. An authored `unselected_bg_color` wins.
    private var fillHex: String {
        if let hex = cardStyle.unselectedBgColor { return hex }
        if PaywallTextDefaults.readableHex(on: pageBackgroundHex) == PaywallTextDefaults.dark { return PaywallTextDefaults.light }
        return PaywallTextDefaults.composite(PaywallTextDefaults.light, over: pageBackgroundHex, alpha: 0.1) ?? "#1F2937"
    }
    private var cardFill: Color { Color(hex: fillHex) }
    private var ink: Color { PaywallTextDefaults.readable(on: fillHex) }
    private var hairline: Color { Color(hex: cardStyle.unselectedBorderColor ?? "#000000").opacity(cardStyle.unselectedBorderColor == nil ? 0.1 : 1) }

    private var radioPositionValue: String { PaywallPurchaseElements.radioPosition(raw: cardStyle.radioPosition) }
    /// The row's circle: `radio_color` / `radio_unselected_color` when authored, else the accent / the faded ink.
    @ViewBuilder
    private func circle(_ selected: Bool) -> some View {
        let sel = cardStyle.radioColor.map { Color(hex: $0) } ?? accent
        let unsel = cardStyle.radioUnselectedColor.map { Color(hex: $0) } ?? ink.opacity(0.25)
        if let look = cardStyle.indicator {
            // the drawn indicator, its check inked readable on the selected colour (Android / console same).
            let selHex = cardStyle.radioColor ?? Self.checkHex(border: cardStyle.selectedBorderColor, selectedText: cardStyle.selectedTextColor,
                                                               fillHex: fillHex, inkHex: PaywallTextDefaults.readableHex(on: fillHex),
                                                               accentHex: AppDNA.brandAccentHex ?? "#6366F1")
            PaywallPlanIndicatorView(look: look, selected: selected, sel: sel, unsel: unsel, checkInk: PaywallTextDefaults.readable(on: selHex))
        } else {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundColor(selected ? sel : unsel)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                if index > 0 {
                    Rectangle().fill(hairline).frame(height: 1 / UIScreen.main.scale)
                        .padding(.leading, cardStyle.cardPadding ?? 16)
                }
                row(plan, index)
            }
        }
        .background(RoundedRectangle(cornerRadius: radius).fill(cardFill))
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(hairline, lineWidth: 1))
        .accessibilityIdentifier("paywall.plans.grouped_list")
    }

    private var look: (priceFirst: Bool, check: Bool) {
        PaywallVariantLooks.planRow(rowStyle: cardStyle.rowStyle, indicator: cardStyle.selectionIndicator)
    }

    /// `row_style: price_first`: the price (and its period) as the row's title, the label / description under it, and
    /// nothing at the right but the indicator.
    private func priceFirstColumn(_ plan: PaywallPlan, _ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(loc("plan.\(index).price", plan.displayPrice)).font(.body.weight(.semibold)).foregroundColor(ink)
                if let period = plan.displayPeriod {
                    Text(period).font(.caption).foregroundColor(ink.opacity(0.65))
                }
                if let badge = PaywallPlanBadge.text(plan.badge) {
                    Text(loc("plan.\(index).badge", badge))
                        .font(.caption2.bold())
                        .foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFFFFF"))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(PaywallBadgeFill.view(cardStyle))
                        .clipShape(Capsule())
                }
            }
            Text(loc("plan.\(index).name", plan.displayName)).font(.footnote).foregroundColor(ink.opacity(0.65))
            if let desc = plan.description, !desc.isEmpty {
                Text(loc("plan.\(index).description", desc)).font(.footnote).foregroundColor(ink.opacity(0.65))
            }
        }
    }

    /// The row's indicator: the section's circle (`circle`, honouring `radio_*`), or `selection_indicator: check`: a bare
    /// check on the selected row and nothing on the others.
    @ViewBuilder
    private func indicator(_ selected: Bool) -> some View {
        if look.check {
            Image(systemName: "checkmark")
                .font(.body.weight(.semibold))
                .foregroundColor(accent)
                .opacity(selected ? 1 : 0)
                .accessibilityHidden(true)
        } else {
            circle(selected)
        }
    }

    private func row(_ plan: PaywallPlan, _ index: Int) -> some View {
        let selected = selectedPlanId == plan.id
        if look.priceFirst {
            return AnyView(Button { selectPlan(plan.id) } label: {
                HStack(alignment: .center, spacing: 12) {
                    priceFirstColumn(plan, index)
                    Spacer(minLength: 8)
                    // `radio_position: none` hides the circle here too; a check-only row always shows its check.
                    if look.check || radioPositionValue != "none" { indicator(selected) }
                }
                .padding(.horizontal, cardStyle.cardPadding ?? 16)
                .padding(.vertical, 14)
                .background(selected ? accent.opacity(0.08) : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("paywall.plans.grouped_row.price_first")
            .accessibilityAddTraits(selected ? [.isSelected] : []))
        }
        return AnyView(Button { selectPlan(plan.id) } label: {
            HStack(alignment: .center, spacing: 12) {
                // `radio_position: leading`: the circle before the row's text (Android / console same).
                if !look.check && radioPositionValue == "leading" {
                    circle(selected).accessibilityIdentifier("paywall.plans.grouped_circle_leading")
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if let qty = plan.packQuantity {
                            Text("\(qty) \(plan.unit_label?.isEmpty == false ? plan.unit_label! : plan.displayName)")
                                .font(.body.weight(.semibold)).foregroundColor(ink)
                        } else {
                            Text(loc("plan.\(index).name", plan.displayName))
                                .font(.body.weight(.semibold)).foregroundColor(ink)
                        }
                        if let badge = PaywallPlanBadge.text(plan.badge) {
                            Text(loc("plan.\(index).badge", badge))
                                .font(.caption2.bold())
                                .foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFFFFF"))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(PaywallBadgeFill.view(cardStyle))
                                .clipShape(Capsule())
                        }
                    }
                    if let desc = plan.description, !desc.isEmpty {
                        Text(loc("plan.\(index).description", desc)).font(.footnote).foregroundColor(ink.opacity(0.65))
                    } else if let trial = plan.trialLabel {
                        Text(loc("plan.\(index).trial", trial)).font(.footnote).foregroundColor(ink.opacity(0.65))
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if PaywallPurchaseElements.isTrailingStackedPrice(cardStyle.priceLayout) {
                        // `price_layout: trailing_stacked`: the period on its own line under the price.
                        Text(loc("plan.\(index).price", plan.displayPrice)).font(.body.weight(.bold)).foregroundColor(ink)
                        if let period = plan.displayPeriod {
                            Text(loc("plan.\(index).period", period)).font(.caption).foregroundColor(ink.opacity(0.65))
                        }
                    } else {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(loc("plan.\(index).price", plan.displayPrice)).font(.body.weight(.bold)).foregroundColor(ink)
                        if let period = plan.displayPeriod {
                            Text(period).font(.caption).foregroundColor(ink.opacity(0.65))
                        }
                    }
                    }
                    if let line = PlanPack.perUnitLine(plan.perUnitPrice, format: plan.per_unit_format) {
                        Text(line).font(.caption).foregroundColor(ink.opacity(0.65))
                    }
                }
                // `selection_indicator: check` puts a bare check at the end of the selected row instead of the circle.
                if look.check {
                    indicator(selected)
                } else if radioPositionValue == "trailing" {
                    circle(selected).accessibilityIdentifier("paywall.plans.grouped_circle")
                }
            }
            .padding(.horizontal, cardStyle.cardPadding ?? 16)
            .padding(.vertical, 14)
            .background(selected ? accent.opacity(0.08) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : []))
    }
}
