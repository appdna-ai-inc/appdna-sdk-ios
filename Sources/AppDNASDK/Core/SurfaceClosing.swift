import Foundation

/// Links wait while an SDK surface (a message, a finished flow, a paywall) is leaving the screen.
///
/// A host usually answers a link by presenting a screen on the top view controller. While one of our surfaces is being
/// dismissed, that top view controller is ours: UIKit refuses the presentation, or takes the host's screen down with
/// the surface. So a surface's own link, and any other link that arrives meanwhile (a push tapped during the
/// animation), is delivered once the surface is gone, in order.
///
/// A dismissal whose completion never comes (it was interrupted) must not hold links for ever: after `limit` seconds
/// the surface counts as gone.
enum SurfaceClosing {
    static let limit: TimeInterval = 2
    /// Runs `block` after `seconds`; a seam for tests.
    static var schedule: (_ seconds: TimeInterval, _ block: @escaping () -> Void) -> Void = { s, b in
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: b)
    }
    private static let lock = NSLock()
    private static var closing = 0
    private static var waiting: [() -> Void] = []

    /// Starts `dismiss`, and runs `then` ONCE when it reports done (or `limit` passed), then whatever waited.
    static func close(_ dismiss: (_ done: @escaping () -> Void) -> Void, then: @escaping () -> Void) {
        lock.lock(); closing += 1; lock.unlock()
        var finished = false
        let finish = {
            lock.lock()
            if finished { lock.unlock(); return }
            finished = true
            closing -= 1
            let due = closing == 0 ? waiting : []
            if closing == 0 { waiting = [] }
            lock.unlock()
            then()
            due.forEach { $0() }
        }
        dismiss(finish)
        schedule(limit, finish)
    }

    /// Runs `block` now, or when the last closing surface is gone.
    static func whenClear(_ block: @escaping () -> Void) {
        lock.lock()
        if closing > 0 { waiting.append(block); lock.unlock(); return }
        lock.unlock()
        block()
    }

    static func resetForTesting() {
        lock.lock(); closing = 0; waiting = []; lock.unlock()
        schedule = { s, b in DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: b) }
    }
}
