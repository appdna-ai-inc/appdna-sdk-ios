import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {
    /// REAL `AdvanceGate`: the ops the flow host performs, in order.
    func runAdvanceGate(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] advance_gate needs action.cases")
        }
        var out: [Any] = []
        for c in cases {
            let gate = AdvanceGate()
            var tickets: [String: AdvanceGate.Ticket] = [:]
            for op in c.objectValue?["ops"]?.arrayValue ?? [] {
                let o = op.objectValue ?? [:]
                let id = o["id"]?.stringValue ?? ""
                let index = Int(o["index"]?.doubleValue ?? 0)
                switch o["op"]?.stringValue {
                case "begin":
                    var data: [String: Any] = [:]
                    for (k, v) in o["data"]?.objectValue ?? [:] { data[k] = v.stringValue ?? "" }
                    let ticket = gate.begin(stepId: "s", stepIndex: index, data: data)
                    if let ticket { tickets[id] = ticket }
                    out.append(ticket == nil ? "dropped" : "sent")
                case "answer":
                    guard let ticket = tickets[id] else { XCTFail("[\(f.id)] no ticket \(id)"); continue }
                    let answer: StepAdvanceResult
                    switch o["result"]?.stringValue {
                    case "proceed": answer = .proceed
                    case "block": answer = .block(message: "no")
                    case "stay": answer = .stay()
                    case "unhandled": answer = .proceedWithData(["__appdna_unhandled": true])
                    default: XCTFail("[\(f.id)] unknown result"); continue
                    }
                    let applied = gate.answered(ticket, answer, currentIndex: index)
                    out.append(applied.map { EmailPairRule.isUnhandled($0) ? "unhandled" : StepAdvanceResultNaming.name($0) } ?? "ignored")
                case "left": gate.left()
                case "finish": gate.finish()
                default: XCTFail("[\(f.id)] unknown op")
                }
            }
        }
        h.state["results"] = out
    }
}
