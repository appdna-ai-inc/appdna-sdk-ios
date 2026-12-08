import Foundation

/// One press leaves a step at most once.
///
/// Every submission that asks the host (or a webhook) takes a `Ticket`. When the flow leaves the step, completes or is
/// dismissed, every ticket of that arrival is dead: its answer is recorded in analytics, and moves nothing. The index
/// alone cannot say this: completing the flow and a self-route leave it unchanged. An identical submission made while
/// the first is still in flight (a double tap) is not sent at all.
///
/// Main thread only. Android `AdvanceGate`.
final class AdvanceGate {
    /// One submission. `pressAction` is the press it belongs to: the email pair's legacy half joins its `email_login` call.
    final class Ticket {
        let serial: Int
        let stepIndex: Int
        let stepId: String
        let action: String?
        let pressAction: String?
        let data: [String: Any]?
        let press: EmailPairPress

        init(serial: Int, stepIndex: Int, stepId: String, action: String?, pressAction: String?, data: [String: Any]?, press: EmailPairPress) {
            self.serial = serial
            self.stepIndex = stepIndex
            self.stepId = stepId
            self.action = action
            self.pressAction = pressAction
            self.data = data
            self.press = press
        }
    }

    private var serial = 0
    private var finished = false
    private var inFlight: [Ticket] = []

    /// Is an answer for the step on screen still awaited?
    var isWaiting: Bool { !inFlight.isEmpty }

    /// The ticket for a submission, or nil when it must not be sent (an identical one is in flight, or the flow ended).
    func begin(stepId: String, stepIndex: Int, data: [String: Any]?) -> Ticket? {
        if finished { return nil }
        // A payload that differs is a different submission; `isLive` still lets only one of them move the flow.
        if inFlight.contains(where: { $0.stepId == stepId && $0.stepIndex == stepIndex && Self.same($0.data, data) }) { return nil }
        let action = data?["action"] as? String
        let legacyHalf = action == "social_login" && (data?["provider"] as? String) == "email"
        let canonical = legacyHalf ? inFlight.last(where: { $0.action == "email_login" }) : nil
        let ticket = Ticket(
            serial: serial, stepIndex: stepIndex, stepId: stepId, action: action,
            pressAction: canonical?.action ?? action, data: data, press: canonical?.press ?? EmailPairPress()
        )
        ticket.press.asked.append(action)
        inFlight.append(ticket)
        return ticket
    }

    /// Is this ticket's answer still awaited? Not once the press stopped waiting on it (a refusal shown, or decided).
    func isAwaited(_ ticket: Ticket) -> Bool { inFlight.contains { $0 === ticket } }

    /// May this ticket still act on the flow, which is now at `currentIndex`?
    func isLive(_ ticket: Ticket, currentIndex: Int) -> Bool {
        !finished && !ticket.press.decided && ticket.serial == serial && ticket.stepIndex == currentIndex
    }

    /// Folds an answer in. Nil: nothing to apply, because the flow left the step or the press decided otherwise.
    func answered(_ ticket: Ticket, _ result: StepAdvanceResult, currentIndex: Int) -> StepAdvanceResult? {
        inFlight.removeAll { $0 === ticket }
        guard isLive(ticket, currentIndex: currentIndex) else { return nil }
        let press = ticket.press
        press.answers.append((ticket.action, result))
        switch EmailPairRule.decide(press) {
        case .wait:
            return nil
        case .interim(let refusal):
            // A refusal is shown now and the press stays open for the other call. Nothing waits on that call
            // (no spinner, and a retry is sent), but if it later moves the flow on, that still counts.
            press.shownIndex = press.answers.count - 1
            inFlight.removeAll { $0.press === press }
            return refusal
        case .decided(let applied, let answerIndex):
            // Decided: nothing waits on the press's other call, and its late answer is ignored.
            press.decided = true
            inFlight.removeAll { $0.press === press }
            return answerIndex == press.shownIndex ? nil : applied
        }
    }

    /// The flow left the step (forward, back, skipped, jumped or handed over to a paywall).
    func left() {
        serial += 1
        inFlight.removeAll()
    }

    /// The flow completed or was dismissed.
    func finish() {
        finished = true
        left()
    }

    private static func same(_ a: [String: Any]?, _ b: [String: Any]?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (a?, b?): return NSDictionary(dictionary: a).isEqual(to: b)
        default: return false
        }
    }
}

/// One press and the host calls it made: one, or the email provider's `email_login` + legacy `social_login` pair.
final class EmailPairPress {
    var asked: [String?] = []
    var answers: [(action: String?, result: StepAdvanceResult)] = []
    var decided = false
    /// The index in `answers` of a refusal already applied while the press stayed open.
    var shownIndex: Int?
}

/// Which answer of a press is applied. Any press but the email pair has one answer, its own.
///
/// The email pair (#2927): the LEGACY `social_login` answer drives, as it always has, so a host that handles only the
/// legacy action behaves exactly as before and no host is required to handle `email_login`. `email_login` is additive:
/// its answer is used only when the legacy answer does not move the flow on (a block, a stay, or a wrapper's
/// unhandled reply), so a host that handles only `email_login` still signs its users in. Either way the press moves
/// the flow at most once. Both refuse: the legacy refusal is shown, unless the legacy call was unhandled and
/// `email_login` said something.
///
/// Reads the host's RAW answers: an unhandled one must not have been turned into a block yet.
enum EmailPairRule {
    enum Decision {
        /// Nothing to apply yet: the legacy answer, which drives, is still awaited.
        case wait
        /// Apply this refusal now; the press stays open, and its other answer may still move the flow.
        case interim(StepAdvanceResult)
        /// The press is decided: apply the answer at `answerIndex` in the press's answers.
        case decided(StepAdvanceResult, answerIndex: Int)
    }

    static func isUnhandled(_ result: StepAdvanceResult) -> Bool {
        guard case .proceedWithData(let data) = result else { return false }
        return data["__appdna_unhandled"] as? Bool == true
    }

    /// Does this answer move the flow on (proceed, skip)? A block, a stay and an unhandled reply do not.
    static func moves(_ result: StepAdvanceResult) -> Bool {
        switch result {
        case .block, .stay: return false
        default: return !isUnhandled(result)
        }
    }

    static func decide(_ press: EmailPairPress) -> Decision {
        guard press.asked.contains("email_login"), press.asked.contains("social_login") else {
            return .decided(press.answers[press.answers.count - 1].result, answerIndex: press.answers.count - 1)
        }
        let emailAt = press.answers.firstIndex(where: { $0.action == "email_login" })
        guard let legacyAt = press.answers.firstIndex(where: { $0.action == "social_login" }) else { return .wait }
        let legacy = press.answers[legacyAt].result
        if moves(legacy) { return .decided(legacy, answerIndex: legacyAt) }
        guard let emailAt else { return .interim(legacy) }
        let email = press.answers[emailAt].result
        if moves(email) { return .decided(email, answerIndex: emailAt) }
        if isUnhandled(legacy) && !isUnhandled(email) { return .decided(email, answerIndex: emailAt) }
        return .decided(legacy, answerIndex: legacyAt)
    }
}
