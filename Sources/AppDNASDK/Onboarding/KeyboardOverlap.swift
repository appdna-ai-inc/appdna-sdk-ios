import SwiftUI
import UIKit

/// How far the software keyboard covers the bottom of the screen, in points (0 when it is down).
///
/// The step's scroll view ignores the keyboard's safe area on purpose: without that, focusing a field made iOS
/// re-position the form (a Location field's inline suggestions pushed the fields above it away). The cost was a form
/// whose last blocks sat UNDER the keyboard with no way to scroll them up, so a Continue in the scrolling content could
/// be covered and the user was stuck. `ThreeZoneStepLayout` pads the scroll content by this height while the keyboard
/// is up, so everything can be scrolled above it and nothing moves on its own.
final class KeyboardOverlap: ObservableObject {
    @Published private(set) var height: CGFloat = 0
    private var tokens: [NSObjectProtocol] = []

    init(center: NotificationCenter = .default) {
        tokens.append(center.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            self?.height = Self.overlap(keyboardFrame: frame, screenHeight: UIScreen.main.bounds.height)
        })
        tokens.append(center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            self?.height = 0
        })
    }

    deinit { tokens.forEach { NotificationCenter.default.removeObserver($0) } }

    /// The part of the screen's height the keyboard frame covers, from its top edge down.
    static func overlap(keyboardFrame: CGRect, screenHeight: CGFloat) -> CGFloat {
        guard keyboardFrame.height > 0, keyboardFrame.minY < screenHeight else { return 0 }
        return max(0, screenHeight - keyboardFrame.minY)
    }
}
