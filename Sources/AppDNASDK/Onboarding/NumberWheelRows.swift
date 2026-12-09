import CoreGraphics

/// The vertical number wheel's (`wheel_picker`) authored drum: its height and its row pitch. Shared fixture:
/// `dto_parsing/number_wheel_rows`; Android `NumberWheelRows`.
///
/// `visible_items` divides the drum into rows of `authoredRow` (34), the drum `visible_items × 34` with `visible_items`
/// clamped to 1…9; an authored `wheel_height` wins for the height. With neither authored the height is nil: the wheel
/// takes its natural size.
enum NumberWheelRows {
    static let authoredRow: CGFloat = 34

    /// The drum height, or nil for the wheel's natural height.
    static func drumHeight(wheelHeight: Double?, visibleItems: Int?) -> CGFloat? {
        wheelHeight.map { CGFloat($0) } ?? visibleItems.map { CGFloat(max(1, min(9, $0))) * authoredRow }
    }

    /// The authored row pitch, or nil for the column's own (scaled) row.
    static func rowPitch(visibleItems: Int?) -> CGFloat? { visibleItems == nil ? nil : authoredRow }

    /// The end padding that lets the first and last row reach the band: half the drum less one row, as the wheel
    /// column insets its scroll content (`WheelScrollView`).
    static func endPadding(drum: CGFloat, row: CGFloat) -> CGFloat { max(0, (drum - row) / 2) }
}
