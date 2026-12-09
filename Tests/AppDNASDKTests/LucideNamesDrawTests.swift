import XCTest
import UIKit
@testable import AppDNASDK
@_spi(AppDNAInternal) import AppDNANotificationExtension

/// Every Lucide name the console's icon picker offers, and the two it did not (`pencil`, `arrow-up-right`), resolves to an
/// SF Symbol this system has, so none of them draws the question-mark fallback. Control: an unknown name is in no table.
final class LucideNamesDrawTests: XCTestCase {
    static let picker: [String] = [
        "activity", "alert-circle", "arrow-down", "arrow-left", "arrow-right", "arrow-right-circle", "arrow-up", "circle-arrow-right",
        "bar-chart", "battery", "bell", "bookmark", "calendar", "camera", "check", "check-circle",
        "chevron-down", "chevron-left", "chevron-right", "chevron-up", "clock", "cloud", "code", "copy",
        "cpu", "credit-card", "crown", "dollar-sign", "download", "edit", "external-link", "eye",
        "eye-off", "file", "filter", "flag", "folder", "frown", "gift", "globe",
        "grid", "hard-drive", "heart", "help-circle", "home", "image", "info", "layers",
        "link", "list", "lock", "mail", "map-pin", "message-circle", "minus", "moon",
        "music", "navigation", "package", "palette", "phone", "pie-chart", "plus", "refresh-cw",
        "rocket", "search", "send", "settings", "share", "shield", "sliders", "smile",
        "sparkles", "star", "sun", "tag", "terminal", "thumbs-down", "thumbs-up", "trash",
        "trending-up", "trophy", "unlock", "upload", "user", "users", "video", "wifi",
        "x", "x-circle", "zap", "lock-open", "shield-check", "calendar-days", "bar-chart-2", "toggle-left",
        "toggle-right", "circle-check", "circle-arrow-out-up-right", "fire",
    ]

    private func missing(_ names: [String]) -> [String] {
        names.filter { SFSymbolTables.lucide[$0].flatMap { UIImage(systemName: $0) } == nil }
    }

    func testEveryPickerNameDraws() { XCTAssertEqual(missing(Self.picker), [], "picker names with no symbol") }

    func testPencilAndArrowUpRightDraw() {
        XCTAssertEqual(missing(["pencil", "arrow-up-right"]), [], "lucide names with no symbol")
        XCTAssertEqual(missing(["not-a-lucide-name"]), ["not-a-lucide-name"], "CONTROL: an unknown name is missing")
        XCTAssertNotEqual(SFSymbolTables.lucide["arrow-up-right"], SFSymbolTables.lucide["arrow-up"], "its own symbol, not a neighbour's")
    }
}
