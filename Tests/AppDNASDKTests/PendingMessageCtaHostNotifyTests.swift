import XCTest
@testable import AppDNASDK

/// #2767 — a CTA tap on a journey-delivered (pending) message tells the host's `onMessageAction`, exactly as a message
/// shown by its trigger does (`MessageManager`): the action type and `{"url": ...}`. Synthetic values only.
final class PendingMessageCtaHostNotifyTests: XCTestCase {
    private final class Recorder: AppDNAInAppMessageDelegate {
        var calls: [(String, String, [String: Any]?)] = []
        var onCall: (() -> Void)?
        func onMessageAction(messageId: String, action: String, data: [String: Any]?) {
            calls.append((messageId, action, data)); onCall?()
        }
    }

    override func tearDown() { AppDNA.inAppMessages.setDelegate(nil); super.tearDown() }

    private func decode(_ json: String) -> CTAAction { try! JSONDecoder().decode(CTAAction.self, from: Data(json.utf8)) }

    func testADeepLinkCtaOnAPendingMessageReachesOnMessageActionWithItsURL() {
        let host = Recorder(); AppDNA.inAppMessages.setDelegate(host)
        let done = expectation(description: "onMessageAction"); host.onCall = { done.fulfill() }
        PendingMessageListener.notifyHostOfCTA(messageId: "d1", action: decode(#"{"type":"deep_link","url":"exampleapp://offer"}"#))
        wait(for: [done], timeout: 2)
        XCTAssertEqual(host.calls.count, 1)
        XCTAssertEqual(host.calls.first?.0, "d1")
        XCTAssertEqual(host.calls.first?.1, "deep_link")
        XCTAssertEqual(host.calls.first?.2?["url"] as? String, "exampleapp://offer")
    }

    func testACtaWithNoActionIsReportedAsDismissWithNoData() {
        let host = Recorder(); AppDNA.inAppMessages.setDelegate(host)
        let done = expectation(description: "onMessageAction"); host.onCall = { done.fulfill() }
        PendingMessageListener.notifyHostOfCTA(messageId: "d2", action: nil)
        wait(for: [done], timeout: 2)
        XCTAssertEqual(host.calls.first?.1, "dismiss")
        XCTAssertNil(host.calls.first?.2)
    }
}
