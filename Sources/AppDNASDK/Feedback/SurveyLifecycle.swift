import Foundation

/**
 One survey on screen, and what is reported for it. The same three calls in any order report the same things on both
 platforms (Android `SurveyLifecycle`; shared fixture `event_emission/survey_completes_at_submit`):

 - `submit`: `.completed`, at once and once. The thank-you that follows is only a view.
 - `dismiss`: before a submit, `.dismissed` once. After one, the user closed the thank-you early: that is `close`,
   never a dismissal.
 - `close`: the survey has left the screen after a submit (the hold ran out, a swipe, its presenter taken away).
   Reported once, after `.completed`.

 Main thread.
 */
final class SurveyLifecycle {
    /// When the host's `onSurveyCompleted` is called: at Submit (true), or once the thank-you has closed (false).
    /// The answers are sent, and `survey_completed` tracked, at Submit either way. At the close on iOS: the survey
    /// is presented over the host's root, so a screen the host presented at Submit was refused, or taken down with the
    /// survey (`SurveyHostPresentsFromCallbackTests`). Android calls it at Submit: there the host's own screen is an
    /// activity, or part of one, and stays.
    static let completedCallbackAtSubmit = false

    private enum State { case open, submitted, ended }
    private var state = State.open
    private let onResult: (SurveyResult) -> Void
    private let onClosed: () -> Void
    /// The questions answered so far, for a dismissal the survey's own view does not report (a swipe).
    var answeredCount = 0

    init(onResult: @escaping (SurveyResult) -> Void, onClosed: @escaping () -> Void) {
        self.onResult = onResult
        self.onClosed = onClosed
    }

    func submit(_ answers: [SurveyAnswer]) {
        guard state == .open else { return }
        state = .submitted
        onResult(.completed(answers: answers))
    }

    func dismiss(answeredCount: Int) {
        switch state {
        case .open:
            state = .ended
            onResult(.dismissed(answeredCount: answeredCount))
        case .submitted: close()
        case .ended: break
        }
    }

    func close() {
        guard state == .submitted else { return }
        state = .ended
        onClosed()
    }

    /// The survey left the screen without its view saying so (a swipe, a tap outside, the host).
    func gone() { dismiss(answeredCount: answeredCount) }

    /// What the survey's view reports.
    func report(_ result: SurveyResult) {
        switch result {
        case .completed(let answers): submit(answers)
        case .dismissed(let count): dismiss(answeredCount: count)
        }
    }
}
