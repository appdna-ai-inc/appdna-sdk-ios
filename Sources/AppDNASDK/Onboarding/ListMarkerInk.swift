import Foundation

/**
 The colour a list's marker is drawn in, the same on Android and in the console preview (shared fixture
 `dto_parsing/list_marker_ink`). A marker takes the ink of the item it numbers: the list's authored text colour,
 else the unstyled ink read off what is behind the list (`color == nil`). A number is text, so it is drawn at full
 strength: at 0.6 even a near-black ink fell below WCAG AA (4.5:1) on a pale card. A bullet dot is decoration and
 keeps 0.5. A check mark is its own `check_color` (else green).
 */
enum ListMarkerInk {
    struct Resolved: Equatable { let color: String?; let alpha: Double }

    static func resolve(style: String?, textColor: String?, checkColor: String?) -> Resolved {
        let authored = textColor.flatMap { $0.isEmpty ? nil : $0 }
        switch style ?? "bullet" {
        case "numbered": return Resolved(color: authored, alpha: 1)
        case "check": return Resolved(color: checkColor.flatMap { $0.isEmpty ? nil : $0 } ?? "#22C55E", alpha: 1)
        default: return Resolved(color: authored, alpha: 0.5)
        }
    }
}
