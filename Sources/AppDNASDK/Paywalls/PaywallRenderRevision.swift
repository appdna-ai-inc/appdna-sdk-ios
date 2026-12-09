import Foundation

/**
 The paywall document's `render_revision`: which drawing rules the paywall was published under.

 The console stamps the current revision on every publish. A paywall published before the stamp existed carries
 none (read as 0) and draws exactly as it always has, so a newer SDK never changes a paywall that is already live;
 re-publishing it opts it in. Each rule is applied to the document before it is decoded, so every site that draws
 the decoded value follows it and nothing else needs to know about revisions.

 Revisions:
 - 1: a section's container (`style.container`) and each of its element styles (`style.elements.<key>`, flattened
   or under `element_style`) that names no `corner_radius` takes its `border.radius`, as the console preview draws
   it. Below 1 such a container is clipped square, as before.

 Android `PaywallRenderRevision`; shared fixture `paywall_container_border_radius`.
 */
enum PaywallRenderRevision {
    /// The first revision whose containers take `border.radius`.
    static let containerBorderRadius = 1

    /// The document's revision: a whole, positive number, else 0 (absent, a string, a bool, a fraction).
    static func of(_ doc: [String: Any]) -> Int {
        guard let n = doc["render_revision"] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return 0 }
        let d = n.doubleValue
        guard d >= 1, d.rounded() == d, d < 1_000_000 else { return 0 }
        return Int(d)
    }

    /// `doc` with every rule its revision reaches applied; `doc` itself when it reaches none.
    static func applied(_ doc: [String: Any]) -> [String: Any] {
        guard of(doc) >= containerBorderRadius else { return doc }
        var out = doc
        if let sections = out["sections"] as? [[String: Any]] { out["sections"] = sections.map(section) }
        if var layout = out["layout"] as? [String: Any], let sections = layout["sections"] as? [[String: Any]] {
            layout["sections"] = sections.map(section)
            out["layout"] = layout
        }
        return out
    }

    private static func section(_ s: [String: Any]) -> [String: Any] {
        guard var style = s["style"] as? [String: Any] else { return s }
        var out = s
        if let container = style["container"] as? [String: Any] { style["container"] = promoted(container) }
        if let elements = style["elements"] as? [String: Any] {
            style["elements"] = elements.mapValues { v -> Any in (v as? [String: Any]).map(promoted) ?? v }
        }
        out["style"] = style
        return out
    }

    /// The container with `corner_radius` filled from `border.radius` when it names none; its nested
    /// `element_style` likewise.
    private static func promoted(_ m: [String: Any]) -> [String: Any] {
        var out = m
        let own = m["corner_radius"]
        if own == nil || own is NSNull,
           let border = m["border"] as? [String: Any],
           let r = border["radius"] as? NSNumber, CFGetTypeID(r) != CFBooleanGetTypeID() {
            out["corner_radius"] = r
        }
        if let nested = m["element_style"] as? [String: Any] { out["element_style"] = promoted(nested) }
        return out
    }
}
