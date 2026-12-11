import CoreGraphics
import Foundation

/**
 the paywall box model, the console's own numbers, which both SDKs adopt (owner, 10 Dec: "Phones adopt
 console").

 Paywall sections stack EDGE TO EDGE: no gap between two sections, in the body, the pinned bottom zone and either pane
 of a split layout. The space between them is each section's own box: how far its first content sits below its top
 edge and its last content above its bottom edge. `layout.spacing` is only the space a header keeps below its text
 (unless the header authors a margin). The authored `style.margin` is added outside the box; anything inside a card is
 part of the content.

 An authored `style.container.padding.top` / `.bottom` REPLACES the box's side; for the types whose box is drawn by an
 inner element (features chips, countdown banner / boxed, spacer, divider, guarantee) it ADDS; `faq` ignores it.

 Console `src/lib/paywall/section-box.ts`, Android `PaywallSectionBox`; shared fixture `dto_parsing/paywall_section_box`.
 */
enum PaywallSectionBox {
    struct Box: Equatable { var top: CGFloat; var bottom: CGFloat }

    /// The space between two sections: none.
    static let sectionGap: CGFloat = 0

    /// The plan layouts that keep extra room between the section's box and the first / last card.
    static func plansExtra(_ layout: String) -> Box {
        switch layout {
        case "horizontal_scroll", "carousel": return Box(top: 12, bottom: 4)
        case "carousel_cards": return Box(top: 12, bottom: 8)
        case "grouped_list", "grid": return Box(top: 10, bottom: 0)
        default: return Box(top: 0, bottom: 0)
        }
    }

    /// The plans layout the section draws: `plan_display_style`, else the legacy `layout_type`, else vertical_stack.
    static func planLayout(_ d: PaywallSectionData?) -> String {
        d?.planDisplayStyle ?? d?.layoutType ?? "vertical_stack"
    }

    private static func hasExplicitMargin(_ m: SpacingMargin?) -> Bool {
        guard let m else { return false }
        return [m.top, m.bottom, m.left, m.right, m.leading, m.trailing].contains { v in v.map { $0 != 0 } ?? false }
    }

    private static func nonBlank(_ s: String?) -> Bool { !(s?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }

    /// The box before any authored container padding, how a container combines with it, and the inner room.
    private static func base(_ s: PaywallSection, layoutSpacing: CGFloat, heroTop: Bool) -> (box: Box, kind: String, inner: Box)? {
        let d = s.data
        let zero = Box(top: 0, bottom: 0)
        switch s.type {
        case "header":
            return (Box(top: PaywallHeaderInset.topInset(authored: d?.topInset),
                        bottom: hasExplicitMargin(s.style?.margin) ? 0 : max(0, layoutSpacing)), "header", zero)
        case "features":
            if d?.layoutType == "chips" { return (Box(top: nonBlank(d?.title) ? 16 : 12, bottom: 12), "features:chips", zero) }
            if nonBlank(d?.title) { return (Box(top: 0, bottom: 16), "features:titled", Box(top: 16, bottom: 0)) }
            return (Box(top: 16, bottom: 16), "features", zero)
        case "plans":
            return (Box(top: 16, bottom: 16), "plans", plansExtra(planLayout(d)))
        case "image":
            if d?.bleed == true { return (zero, "image", zero) }
            return (Box(top: heroTop && d?.bleedTop == true ? 0 : 16, bottom: 16), "image", zero)
        case "spacer":
            return (Box(top: d?.spacerHeight ?? d?.height ?? 24, bottom: 0), "spacer", zero)
        case "testimonial":
            return (d?.layout == "minimal" ? zero : Box(top: 16, bottom: 16), "testimonial", zero)
        case "countdown":
            switch d?.layout {
            case "banner": return (Box(top: 12, bottom: 12), "countdown:banner", zero)
            case "boxed": return (Box(top: 28, bottom: 28), "countdown:boxed", zero)
            default: return (Box(top: 8, bottom: 8), "countdown", zero)
            }
        case "timeline":
            if d?.markerStyle != "icon_disc" && d?.orientation != "horizontal" {
                return (Box(top: 16, bottom: 16), "timeline", Box(top: 0, bottom: 16))
            }
            return (Box(top: 16, bottom: 16), "timeline", zero)
        case "divider":
            return (Box(top: d?.marginTop ?? 8, bottom: d?.marginBottom ?? 8), "divider", zero)
        case "sticky_footer":
            // a 1px rule along its top edge (kept under an authored container), then 12
            return (Box(top: 12, bottom: 12), "sticky_footer", Box(top: 1, bottom: 0))
        case "legal", "chart":
            return (Box(top: 8, bottom: 8), s.type, zero)
        case "promo_input", "toggle":
            return (Box(top: 12, bottom: 12), s.type, zero)
        case "guarantee", "faq":
            return (zero, s.type, zero)
        case "cta", "social_proof", "lottie", "video", "video_background", "rive", "card", "carousel", "icon_grid",
             "comparison_table", "reviews_carousel":
            return (Box(top: 16, bottom: 16), s.type, zero)
        default:
            return nil
        }
    }

    /// The space above the pinned CTA: the cta section's 16 box top, also as the first pinned section (Android and the
    /// console's preview draw the same 16).
    static let pinnedCtaTop: CGFloat = 16

    /// The types whose section container the renderer applies around the whole box, not inside their own view.
    static func containerWrapsBox(_ type: String) -> Bool {
        ["header", "features", "plans", "social_proof", "countdown", "legal", "carousel", "timeline", "icon_grid",
         "comparison_table", "promo_input", "toggle", "reviews_carousel", "chart", "image", "testimonial", "card"].contains(type)
    }

    private static let addsContainer: Set<String> = ["features:chips", "countdown:banner", "countdown:boxed", "spacer", "divider", "guarantee"]

    /// The box in two parts: `outer` is the section wrapper's padding (an authored container already applied), `inner`
    /// the room a layout keeps inside it. nil for a type no surface draws.
    static func parts(_ s: PaywallSection, layoutSpacing: CGFloat = 16, heroTop: Bool = false) -> (outer: Box, inner: Box)? {
        guard let b = base(s, layoutSpacing: layoutSpacing, heroTop: heroTop) else { return nil }
        if b.kind == "faq" { return (b.box, b.inner) }
        let pad = s.style?.container?.padding
        let top = pad?.top.map { CGFloat($0) }, bottom = pad?.bottom.map { CGFloat($0) }
        var outer = addsContainer.contains(b.kind)
            ? Box(top: b.box.top + (top ?? 0), bottom: b.box.bottom + (bottom ?? 0))
            : Box(top: top ?? b.box.top, bottom: bottom ?? b.box.bottom)
        if b.kind == "features:titled" { outer.top = 0 }
        // a bleed_top hero runs to the top edge whatever its container says
        if s.type == "image" && heroTop && s.data?.bleedTop == true && s.data?.bleed != true { outer.top = 0 }
        return (outer, b.inner)
    }

    /// The whole box (outer + inner), in points; nil for a type no surface draws.
    static func box(_ s: PaywallSection, layoutSpacing: CGFloat = 16, heroTop: Bool = false) -> Box? {
        guard let p = parts(s, layoutSpacing: layoutSpacing, heroTop: heroTop) else { return nil }
        return Box(top: p.outer.top + p.inner.top, bottom: p.outer.bottom + p.inner.bottom)
    }
}

extension SectionStyleConfig {
    /// The same style with no container: for a section whose container the renderer draws around its whole box.
    var withoutContainer: SectionStyleConfig {
        SectionStyleConfig(container: nil, elements: elements, margin: margin, position: position)
    }
}
