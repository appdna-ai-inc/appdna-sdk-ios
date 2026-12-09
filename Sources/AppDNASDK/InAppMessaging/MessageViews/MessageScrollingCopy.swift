import SwiftUI

/*
 A modal or full-screen message's hero and copy scroll once they are taller than the room its buttons leave, and the
 buttons stay pinned under them.

 The card used to be one VStack, so a message taller than the screen or the sheet (a long body, or content blocks
 under it) grew past the edge and its CTA was cut off with nothing to scroll: the message could not be acted on.

 The layout is the survey's (`SurveyRenderer.surveyBody`): `ViewThatFits` offers the copy unscrolled first, laid out
 exactly as before, and a ScrollView only when that does not fit. `ViewThatFits` needs a height to fit IN, and a `fit`
 bottom sheet lays its content out with NO height proposal (`frame(maxHeight:).fixedSize(vertical:)`, which is what
 makes the sheet hug its content), under which every candidate "fits". So `MessageRoomProposal` turns a missing height
 proposal into the room the presenter knows (`messageRoomHeight`: the sheet's or card's cap, or the classic modal's
 screen), and leaves a real proposal alone.
 */

private struct MessageRoomHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    /// The height a message card may take (the sheet's or card's cap, or the screen less its margins). Nil: unknown.
    var messageRoomHeight: CGFloat? {
        get { self[MessageRoomHeightKey.self] }
        set { self[MessageRoomHeightKey.self] = newValue }
    }
}

/// Proposes `room` as the height when the parent proposes none (or more than the room); otherwise passes the proposal.
struct MessageRoomProposal: Layout {
    let room: CGFloat?

    private func bounded(_ proposal: ProposedViewSize) -> ProposedViewSize {
        guard let room else { return proposal }
        let h = proposal.height.map { Swift.min($0, room) } ?? room
        return ProposedViewSize(width: proposal.width, height: h)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let first = subviews.first else { return .zero }
        return first.sizeThatFits(bounded(proposal))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// The copy laid out as before while it fits; scrolling (with its indicator) once it does not.
struct MessageScrollingCopy<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content()
            ScrollView(.vertical, showsIndicators: true) {
                content()
            }
            .accessibilityIdentifier("message.copy_area")
        }
    }
}
