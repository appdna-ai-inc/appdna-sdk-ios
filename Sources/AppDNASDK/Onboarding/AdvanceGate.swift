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
    /// One submission. `pressAction` is the press it belongs to: the email pair's legacy half belongs to `email_login`.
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

    /// May this ticket still act on the flow, which is now at `currentIndex`?
    func isLive(_ ticket: Ticket, currentIndex: Int) -> Bool {
        !finished && !ticket.press.decided && ticket.serial == serial && ticket.stepIndex == currentIndex
    }

    /// Folds an answer in. Nil: nothing to apply, because the flow left the step or the press decided otherwise.
    func answered(_ ticket: Ticket, _ result: StepAdvanceResult, currentIndex: Int) -> StepAdvanceResult? {
        inFlight.removeAll { $0 === ticket }
        guard isLive(ticket, currentIndex: currentIndex) else { return nil }
        ticket.press.answers.append((ticket.action, result))
        guard let applied = EmailPairRule.decide(ticket.press) else { return nil }
        // Decided: nothing waits on the press's other call, and its late answer is ignored.
        ticket.press.decided = true
        inFlight.removeAll { $0.press === ticket.press }
        return applied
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
}

/// Which answer of a press is applied. The email pair: `email_login` decides. The legacy `social_login` answer counts only
/// when the host did not handle `email_login` at all; a block or a stay from `email_login` is never overruled by it, and
/// a refusal of it never holds back an `email_login` that proceeds. Any other press has one answer, its own.
///
/// Reads the host's RAW answers: an unhandled one must not have been turned into a block yet.
enum EmailPairRule {
    static func isUnhandled(_ result: StepAdvanceResult) -> Bool {
        guard case .proceedWithData(let data) = result else { return false }
        return data["__appdna_unhandled"] as? Bool == true
    }

    /// The answer to apply now, or nil while the one that decides is still awaited.
    static func decide(_ press: EmailPairPress) -> StepAdvanceResult? {
        guard press.asked.contains("email_login") else { return press.answers.last?.result }
        guard let email = press.answers.first(where: { $0.action == "email_login" })?.result else { return nil }
        guard isUnhandled(email), press.asked.contains("social_login") else { return email }
        return press.answers.first(where: { $0.action == "social_login" })?.result
    }
}
