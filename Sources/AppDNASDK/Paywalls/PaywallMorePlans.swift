import SwiftUI

/// A plans section's `more_plans_label`: the section starts COLLAPSED to one plan, drawn as a plain summary (its name
/// and description, no card), under a centred text link that reveals every plan in the section's own layout. Absent or
/// blank: every plan drawn, as before. The same rules as Android `PaywallMorePlans` and the console's
/// `more-plans.ts`, pinned by the shared fixture `dto_parsing/paywall_more_plans`.
enum PaywallMorePlans {
    static let linkIdentifier = "paywall.more_plans.link"
    static let summaryIdentifier = "paywall.more_plans.summary"

    /// The link's label, or nil (no collapse).
    static func label(_ raw: String?) -> String? {
        guard let t = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    /// The plan the collapsed section shows: the selected one, else the default, else the first.
    static func summaryId(_ plans: [(id: String, isDefault: Bool)], selectedId: String?) -> String? {
        if let s = selectedId, plans.contains(where: { $0.id == s }) { return s }
        return plans.first(where: { $0.isDefault })?.id ?? plans.first?.id
    }

    /// The plan layout the section draws (by decision: one tap on the link shows the plans the author put
    /// in the section, the same on iOS and Android). A `single_hero` layout shows one plan, so behind the link it would
    /// hide the rest again; with a label it draws as `vertical_stack`. Every other layout is drawn as authored.
    static func shownStyle(_ style: String, label: String?) -> String {
        if label != nil, style.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "single_hero" { return "vertical_stack" }
        return style
    }

    /// The plan ids drawn: all of them unless the section is collapsed and not yet revealed.
    static func visibleIds(_ plans: [(id: String, isDefault: Bool)], label: String?, revealed: Bool, selectedId: String?) -> [String] {
        if label == nil || revealed { return plans.map(\.id) }
        return summaryId(plans, selectedId: selectedId).map { [$0] } ?? []
    }
}

/// The `single_hero` plans layout: the hero card is the `is_default` plan, else the first; every other plan waits
/// behind the layout's "More options" toggle. The same rule as Android `PaywallSingleHero` and the console preview, pinned
/// by the shared fixture `dto_parsing/paywall_more_plans` (its fourth field).
enum PaywallSingleHero {
    static let toggleIdentifier = "paywall.single_hero.toggle"
    static func heroIndex(_ defaults: [Bool]) -> Int { defaults.firstIndex(of: true) ?? 0 }
    /// The hero card draws the selected (accent) border only while it IS the selection, as every other plan card and
    /// Android's `PlanCard` do. It kept the accent after "More options" and another pick.
    static func heroBorderSelected(heroId: String, selectedId: String?) -> Bool { heroId == selectedId }
    /// The hero's price: the section's authored price colour when set; else the accent while the hero IS the selection,
    /// and the ink readable on the page once another plan is chosen, as Android's `PlanCard` draws an unselected price.
    static func heroPriceHex(selected: Bool, styleColor: String?, accentHex: String, pageBackgroundHex: String?) -> String {
        if let c = styleColor?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty { return c }
        return selected ? accentHex : PaywallTextDefaults.readableHex(on: pageBackgroundHex)
    }
}

/// The collapsed plans section: the link, then the one plan as a plain summary. The summary is the plan already
/// selected (or the one the paywall selects on appear), so it is what the CTA buys and is not itself a control; tapping
/// the link reveals every plan to choose from.
struct PaywallMorePlansCollapsed: View {
    let label: String
    let plan: PaywallPlan?
    let planIndex: Int
    let ink: Color
    let loc: (String, String) -> String
    let onReveal: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Button(action: onReveal) {
                Text(loc("plans.more_plans_label", label))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(PaywallMorePlans.linkIdentifier)
            if let plan {
                VStack(spacing: 2) {
                    Text(loc("plan.\(planIndex).name", plan.displayName))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(ink)
                    if let desc = plan.description, !desc.isEmpty {
                        Text(loc("plan.\(planIndex).description", desc))
                            .font(.system(size: 14))
                            .foregroundColor(ink.opacity(0.75))
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isSelected)
                .accessibilityIdentifier(PaywallMorePlans.summaryIdentifier)
            }
        }
    }
}
