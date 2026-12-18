import Foundation
import UIKit

/// Process-wide single upload owner. The in-process flush (EventQueue) and the
/// background uploader (BackgroundUploader) must be mutually exclusive, else both POST the same rows
/// concurrently (DUP). A non-blocking claim: whoever holds it uploads; the other skips this cycle.
enum EventUploadCoordinator {
    private static let lock = NSLock()
    private static var uploading = false

    static func tryAcquire() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if uploading { return false }
        uploading = true
        return true
    }

    static func release() {
        lock.lock()
        defer { lock.unlock() }
        uploading = false
    }

    /// The `event_id`s an upload owner resolved (delivered, or dropped on a permanent 4xx) in this process,
    /// most recent `maxResolved`. The claim stops two owners POSTing at once, not one owner re-sending what
    /// another already sent: a queue holds in-memory copies of the events it loaded from disk, and the
    /// background uploader — or the last upload of a queue `shutdown()` ended, while the next `configure()`'s
    /// queue loaded the same events — removes them from disk only. Every owner records what it resolved
    /// here while it holds the claim; a queue drops those from memory before it uploads. Android
    /// `EventUploadCoordinator.markResolved`, same rule.
    static let maxResolved = 10_000
    private static var resolved: [String] = []
    private static var resolvedSet: Set<String> = []

    static func markResolved<S: Sequence>(_ ids: S) where S.Element == String {
        lock.lock()
        defer { lock.unlock() }
        for id in ids where !id.isEmpty && !resolvedSet.contains(id) {
            resolved.append(id)
            resolvedSet.insert(id)
        }
        if resolved.count > maxResolved {
            let drop = resolved.count - maxResolved
            for id in resolved.prefix(drop) { resolvedSet.remove(id) }
            resolved.removeFirst(drop)
        }
    }

    static func wasResolved(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return resolvedSet.contains(id)
    }

    static func clearResolvedForTesting() {
        lock.lock(); resolved.removeAll(); resolvedSet.removeAll(); lock.unlock()
    }
}

/// The event queue's failure pause (paused after `maxConsecutiveFailures` failed upload cycles), persisted so
/// the background uploader can honour it. The pause lives in the queue's memory; the BGProcessingTask runs
/// outside the queue and used to upload whatever the pause said, so backgrounding a paused app started exactly
/// the uploads the pause stops. The queue writes the gate when it pauses and when a foreground or
/// `AppDNA.flush()` clears the pause, and clears it when a new queue starts (a new `configure()` starts
/// unpaused, in memory and here alike); the uploader reads it before it uploads. Android `UploadPauseGate`,
/// same rule.
///
/// One queue owns the gate at a time: the newest. A queue `claim()`s it when it starts and writes with the
/// owner token it got back; a write from any other token is ignored. A queue `shutdown()` ended can still
/// fail its last upload after the next `configure()`'s queue cleared the gate — that stale write used to
/// set the pause for the new session, and the background uploader then skipped its runs.
enum UploadPauseGate {
    private static let key = "ai.appdna.sdk.upload_paused"
    private static let lock = NSLock()
    private static var owner: UInt64 = 0

    /// A new queue takes the gate: it is cleared, and from now on only the returned owner's writes count.
    static func claim() -> UInt64 {
        lock.lock(); defer { lock.unlock() }
        owner &+= 1
        UserDefaults.standard.set(false, forKey: key)
        return owner
    }

    /// Set the gate — if `owner` still owns it (a queue that a newer one replaced writes nothing).
    static func set(_ paused: Bool, owner token: UInt64) {
        lock.lock(); defer { lock.unlock() }
        guard token == owner else {
            Log.debug("Upload pause from a replaced event queue ignored")
            return
        }
        UserDefaults.standard.set(paused, forKey: key)
    }

    /// The background uploader's pause after a 401 / 403 (`APIClient.rejectionPausesUploads`). It owns no token —
    /// it runs outside the queue — so it sets the gate whoever owns it; the owning queue clears it at the next
    /// foreground or `AppDNA.flush()`, and a new queue clears it when it claims the gate.
    static func pauseFromBackgroundUpload() {
        lock.lock(); defer { lock.unlock() }
        UserDefaults.standard.set(true, forKey: key)
    }

    /// Test seam: set the gate whoever owns it.
    static func setForTesting(_ paused: Bool) {
        lock.lock(); defer { lock.unlock() }
        UserDefaults.standard.set(paused, forKey: key)
    }

    static var isPaused: Bool { UserDefaults.standard.bool(forKey: key) }
}

/// Manages in-memory + disk event queue with automatic flushing.
/// Adaptive batch sizing based on network conditions.
final class EventQueue {
    private let queue = DispatchQueue(label: "ai.appdna.sdk.eventqueue")
    private let apiClient: APIClient
    private let eventStore: EventStore
    /// The host's / the bootstrap's cap on the adaptive batch size (`RuntimeSettings`); nil: no cap. On `queue`.
    private var batchSizeCap: Int?
    /// Seconds between scheduled flushes. On the main thread (the timer's run loop).
    private var flushInterval: TimeInterval
    /// (`backoff_bounded_and_jittered`) — the retry schedule is a STATIC seam, so the
    /// shared resilience fixture can assert the same three numbers against iOS and Android. As
    /// instance-private `let`s they were unreachable from a test, and the two platforms' schedules
    /// could drift with nothing to notice: bounded backoff is only bounded if somebody checks the
    /// bound. Mirrors Android `EventQueue.MAX_RETRIES` / `RETRY_DELAYS_MS`.
    static let maxRetries = 3
    static let retryBaseDelays: [TimeInterval] = [1, 2, 4]

    private let maxRetries = EventQueue.maxRetries
    private let retryDelays: [TimeInterval] = EventQueue.retryBaseDelays

    /// The jitter fraction applied to every backoff delay. Mirrors Android `EventQueue.JITTER_PCT`.
    /// A named constant, not a literal inside `jittered`, so the shared `backoff_bounded_and_jittered`
    /// fixture can assert that the two platforms spread by the SAME amount.
    static let jitterFraction = 0.25

    /// Applies ±25% full jitter to a backoff delay, matching Android's
    /// `EventQueue.kt`. Without it, every client throttled by the same 429 retries
    /// on the identical wall clock and stampedes the server again.
    static func jittered(_ base: TimeInterval) -> TimeInterval {
        let spread = base * jitterFraction
        return max(0, base + TimeInterval.random(in: -spread...spread))
    }
    // Client redelivery horizon — never re-send an event older than this (past the
    // server dedup window it would double-count). Compiled default 7d, tracking the horizon.
    private let redeliveryHorizonMs: Int64 = 7 * 24 * 60 * 60 * 1000

    private var pendingEvents: [SDKEvent] = []
    private var flushTimer: Timer?
    private var retryCount = 0
    private var consecutiveFailures = 0
    // Single-flush-authority guard (mirrors Android's flushMutex). Set on the serial
    // `queue`; a second performFlush while a batch is in-flight would grab the same prefix + POST it
    // twice (removal happens only AFTER the async upload awaits).
    private var isFlushing = false
    private let maxConsecutiveFailures = 5
    /// This queue's token for `UploadPauseGate` (see `UploadPauseGate.claim()`).
    private let pauseOwner: UInt64
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    /// The current effective batch size — the network-sized one, capped by `batchSizeCap`. On `queue`.
    private var effectiveBatchSize: Int {
        RuntimeSettings.effectiveBatchSize(adaptive: NetworkMonitor.shared.adaptiveBatchSize, cap: batchSizeCap)
    }

    init(
        apiClient: APIClient,
        eventStore: EventStore,
        eventTracker: EventTracker,
        batchSizeCap: Int?,
        flushInterval: TimeInterval
    ) {
        self.apiClient = apiClient
        self.eventStore = eventStore
        self.batchSizeCap = batchSizeCap
        self.flushInterval = flushInterval
        // The background uploader sends batches no larger than this queue does.
        BatchSizeCapGate.set(batchSizeCap)

        // A new queue (a new `configure()`) starts unpaused; so does the gate the background uploader reads,
        // which this queue owns from now on (a queue ended before it can no longer write it).
        self.pauseOwner = UploadPauseGate.claim()

        // Load persisted events from disk — on this queue's own serial queue, not in `init`. `init` runs inside
        // `configure()`, and the store's file queue can be busy (the last flush of a queue `shutdown()` ended, a
        // background upload): the load waited for it there and so did the whole configure. Queued first, it
        // still runs before any `enqueue` / flush of this queue, which are queued after it.
        // Only the in-memory window (the newest `maxInMemoryEvents`) is loaded — disk keeps them
        // all, RAM holds the most recent 1000 — and only those lines are decoded.
        let window = maxInMemoryEvents
        queue.async { [weak self] in
            guard let self else { return }
            let persisted = self.eventStore.loadNewest(window)
            guard !persisted.isEmpty else { return }
            self.pendingEvents = persisted + self.pendingEvents
            if self.pendingEvents.count > window {
                self.pendingEvents.removeFirst(self.pendingEvents.count - window)
            }
            Log.info("Loaded \(persisted.count) persisted events from disk (\(self.eventStore.pendingCount) pending)")
        }

        // Start flush timer on main run loop
        DispatchQueue.main.async { [weak self] in
            self?.startFlushTimer()
        }

        // Observe app backgrounding for flush + background upload
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        // Observe foregrounding to CLEAR the consecutive-failure pause latch and retry.
        // Without this, 5 transient upload failures paused the in-process queue for the REMAINDER of the
        // process's life (consecutiveFailures only reset on a successful upload or a fresh EventQueue), so
        // after a transient ingest outage iOS event delivery stalled until force-quit — while Android
        // self-heals on the next foreground (ProcessLifecycleOwner onStart). This brings iOS into parity.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }

    deinit {
        flushTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    /// Maximum in-memory events. Beyond this, oldest events are dropped (still on disk).
    private let maxInMemoryEvents = EventQueue.maxInMemoryEvents
    static let maxInMemoryEvents = 1000

    /// Add an event to the queue. Triggers threshold flush if adaptive batch size reached.
    /// `onPersisted` fires on the serial queue AFTER the event is durably on disk
    /// used by the dropped-meta path to decrement the loss counter only once its meta is safe.
    func enqueue(_ event: SDKEvent, onPersisted: (() -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self else { return }

            // Cap in-memory events to prevent memory pressure
            if self.pendingEvents.count >= self.maxInMemoryEvents {
                self.pendingEvents.removeFirst(self.pendingEvents.count - self.maxInMemoryEvents + 1)
            }
            self.pendingEvents.append(event)

            // Persist to disk immediately
            self.eventStore.save(events: [event])
            onPersisted?() // Meta now durable → safe to decrement the drop counter

            // Check adaptive threshold. A threshold flush keeps the failure pause: during an
            // outage every `track()` reaching the batch size would otherwise run a full upload cycle.
            let currentBatchSize = self.effectiveBatchSize
            if currentBatchSize > 0 && self.pendingEvents.count >= currentBatchSize {
                self.runFlush(.threshold)
            }
        }
    }

    /// Who asked for a flush — and so whether it clears the failure pause (`consecutiveFailures`,
    /// paused at `maxConsecutiveFailures`). Only the app coming to the foreground and the host's own
    /// `AppDNA.flush()` give a paused queue another chance; the batch threshold, the interval timer,
    /// a retry's backoff, backgrounding and `shutdown()` keep the pause, so a failing server is not
    /// hammered by every `track()` or every 30 s tick. Android's `EventQueue.FlushTrigger` is the same
    /// table; the shared `flush_pause_gate` fixture asserts both.
    enum FlushTrigger: String, CaseIterable {
        case threshold, scheduled, background, shutdown, foreground, explicit

        var clearsPauseGate: Bool {
            switch self {
            case .foreground, .explicit: return true
            case .threshold, .scheduled, .background, .shutdown: return false
            }
        }
    }

    /// A scheduled flush — the interval timer and a retry's backoff. Keeps the failure pause.
    func flush() {
        flush(.scheduled)
    }

    /// Host-initiated flush (`AppDNA.flush()`): clears the failure-pause gate first so a queue paused
    /// after N failures gets another chance. Matches Android's public `flush()`.
    func flushClearingPause() {
        flush(.explicit)
    }

    /// `AppDNA.shutdown()`'s one last upload attempt of the queued events. The queue is captured
    /// strongly until the attempt has finished: `shutdown()` drops its reference right after this call,
    /// and with a weak capture the attempt never ran — or ran without its queue and left the process-wide
    /// upload claim (`EventUploadCoordinator`) held, so no later queue in the process could upload.
    /// What the attempt does not send stays on disk for the next `configure`. Keeps the failure pause.
    func flushForShutdown() {
        Self.uploadActivity.begin()
        queue.async { [self] in
            self.runFlush(.shutdown)
            Self.uploadActivity.end()
        }
    }

    /// Shutdown flushes not yet run plus uploads not yet resolved, process-wide. Test-only reader
    /// (`uploadsInFlightForTesting`): a test that shuts a configured SDK down waits for this to reach 0
    /// before it restores what the upload's outcome may have touched (the dropped-events counter).
    final class ActivityCounter: @unchecked Sendable {
        private let lock = NSLock(); private var n = 0
        func begin() { lock.lock(); n += 1; lock.unlock() }
        func end() { lock.lock(); n -= 1; lock.unlock() }
        var value: Int { lock.lock(); defer { lock.unlock() }; return n }
    }
    static let uploadActivity = ActivityCounter()
    static var uploadsInFlightForTesting: Int { uploadActivity.value }

    func flush(_ trigger: FlushTrigger) {
        queue.async { [weak self] in
            self?.runFlush(trigger)
        }
    }

    /// On `queue`.
    private func runFlush(_ trigger: FlushTrigger) {
        if trigger.clearsPauseGate {
            consecutiveFailures = 0
            UploadPauseGate.set(false, owner: pauseOwner)
        }
        performFlush()
    }

    /// Purge ALL pending events (in-memory + on-disk) WITHOUT uploading
    /// called when analytics consent is revoked so queued-but-unsent events are never transmitted.
    /// A server-side consent gate is defeated if the SDK later flushes events captured while consent
    /// was true, so revoke must drop them at the source.
    func clear() {
        queue.async { [weak self] in
            guard let self else { return }
            self.pendingEvents.removeAll()
            self.eventStore.clearAll()
            Log.info("Event queue purged — analytics consent revoked")
        }
    }

    /// Apply runtime settings resolved after a bootstrap (`RuntimeSettings`): the cap takes effect at the
    /// next threshold check and upload (and in the background uploader); a changed interval reschedules
    /// the flush timer.
    func applyRuntimeSettings(batchSizeCap: Int?, flushInterval: TimeInterval) {
        queue.async { [weak self] in
            guard let self else { return }
            self.batchSizeCap = batchSizeCap
            BatchSizeCapGate.set(batchSizeCap)
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.flushInterval != flushInterval else { return }
            self.flushInterval = flushInterval
            self.startFlushTimer()
        }
    }

    /// Test readers: the cap in force (after pending `applyRuntimeSettings`) and the timer's interval.
    var batchSizeCapForTesting: Int? { queue.sync { batchSizeCap } }
    var effectiveBatchSizeForTesting: Int { queue.sync { effectiveBatchSize } }
    var flushTimerIntervalForTesting: TimeInterval? {
        let read = { self.flushTimer?.timeInterval }
        return Thread.isMainThread ? read() : DispatchQueue.main.sync(execute: read)
    }

    // MARK: - Private

    private func startFlushTimer() {
        flushTimer?.invalidate()
        flushTimer = Timer.scheduledTimer(withTimeInterval: flushInterval, repeats: true) { [weak self] _ in
            self?.flush()
        }
    }

    @objc private func appWillEnterForeground() {
        // Clear the failure-pause latch on foreground so a queue paused by a transient
        // outage resumes (mirrors Android onAppForeground: paused=false; consecutiveFailures=0), then
        // attempt a drain. Reset on the serial queue to stay consistent with all other failure-count writes.
        queue.async { [weak self] in
            guard let self else { return }
            if self.consecutiveFailures >= self.maxConsecutiveFailures {
                Log.info("Foregrounded — clearing event-upload pause and retrying")
            }
            self.runFlush(.foreground)
        }
    }

    @objc private func appDidEnterBackground() {
        enterBackground(holdBackgroundTask: true)
    }

    /// The app went to the background: flush, then schedule the background upload unless paused. A test drives
    /// it with `holdBackgroundTask: false` (no `UIApplication` background task).
    func enterBackground(holdBackgroundTask: Bool) {
        if holdBackgroundTask {
            // Guard against duplicate background tasks
            guard backgroundTask == .invalid else { return }

            // Request background time to ensure flush completes before suspension
            backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
                self?.endBackgroundTask()
            }
        }
        flush(.background)
        // End background task after flush dispatch completes on the same serial queue
        queue.async { [weak self] in
            guard let self else { return }
            self.endBackgroundTask()
            // Schedule background upload for remaining events — unless the queue is paused:
            // backgrounding keeps the pause, and a background upload would bypass it.
            if self.consecutiveFailures >= self.maxConsecutiveFailures {
                Log.debug("Uploads paused — no background upload scheduled until the next foreground / AppDNA.flush()")
            } else {
                (Self.scheduleBackgroundUploadForTesting ?? { BackgroundUploader.shared?.scheduleUploadIfNeeded() })()
            }
        }
    }

    /// Test seam: replaces the background-upload schedule `appDidEnterBackground` makes (nil in production).
    static var scheduleBackgroundUploadForTesting: (() -> Void)?

    /// Test seam: the state after `maxConsecutiveFailures` failed cycles (the pause, and its persisted gate).
    func pauseForTesting() {
        queue.sync {
            consecutiveFailures = maxConsecutiveFailures
            UploadPauseGate.set(true, owner: pauseOwner)
        }
    }

    /// Test reader: failed upload cycles in a row (the queue pauses at `maxConsecutiveFailures`).
    var consecutiveFailuresForTesting: Int { queue.sync { consecutiveFailures } }
    /// Test reader: retries scheduled for the current batch (a kept batch's backoff).
    var retryCountForTesting: Int { queue.sync { retryCount } }

    /// Test reader: the events in the in-memory window (after the load queued by `init`).
    var inMemoryCountForTesting: Int { queue.sync { pendingEvents.count } }

    /// On `queue`. The in-memory window is drained, but the store may hold more — the older events of a backlog
    /// larger than the window (`init` loads only the newest `maxInMemoryEvents`), or events that left the window
    /// when it was full. Load the oldest of them, so the in-process queue keeps sending them. Before, a drained
    /// window stayed empty until the next `track()` or launch, and only the background uploader sent the rest.
    ///
    /// Events another owner already resolved are not loaded — and are removed from the store here: they can still
    /// be stored when that owner's removal did not reach the disk. Left there, a front of `maxInMemoryEvents` of them
    /// made every reload find nothing, and the events behind them were never sent by the queue. Android
    /// `EventQueue.reloadWindowFromDisk`, same rule.
    private func reloadWindowFromDisk() {
        // Each pass removes what it skips, so the next one reads further; the bound only guards a store that keeps
        // failing to remove (each pass is one window).
        for _ in 0..<Self.maxReloadPasses {
            guard eventStore.pendingCount > 0 else { return }
            let oldest = eventStore.loadOldest(maxInMemoryEvents)
            var resolved: Set<String> = []
            var more: [SDKEvent] = []
            for event in oldest {
                if EventUploadCoordinator.wasResolved(event.event_id) { resolved.insert(event.event_id) } else { more.append(event) }
            }
            if !resolved.isEmpty {
                eventStore.removeSent(eventIds: resolved)
                Log.debug("Removed \(resolved.count) stored event(s) another upload already delivered")
            }
            if !more.isEmpty {
                pendingEvents = more
                Log.debug("Reloaded \(more.count) persisted events into the drained in-memory window")
                return
            }
            if resolved.isEmpty { return }
        }
    }

    /// Window reloads one drain makes at most (`reloadWindowFromDisk`).
    static let maxReloadPasses = 20

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    /// Drop events past the redelivery horizon before any flush — re-sending them
    /// past the server dedup window would double-count. The drop is counted.
    private func pruneStaleEvents() {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        // Remove stale from the in-memory working set only (NO count here); eventStore.pruneStale is the
        // SINGLE, meta-aware count source (the persisted copies of these events live on disk), so the loss
        // metric can't be double-incremented by the in-process flush AND the background upload both pruning.
        // The same clock-jump clamp the store uses — otherwise the
        // in-memory set and the disk set disagree about what is stale.
        pendingEvents.removeAll { EventStore.isStale(tsMs: $0.ts_ms, nowMs: nowMs, horizonMs: redeliveryHorizonMs) }
        eventStore.pruneStale(horizonMs: redeliveryHorizonMs)
    }

    private func performFlush() {
        // Already on queue
        pruneStaleEvents()
        if pendingEvents.isEmpty { reloadWindowFromDisk() }
        guard !pendingEvents.isEmpty else { return }

        // Stop hammering the server after repeated failures — wait for next app session
        if consecutiveFailures >= maxConsecutiveFailures {
            Log.debug("Paused event flush after \(consecutiveFailures) consecutive failures. Events saved to disk.")
            return
        }

        // Skip flush if no network
        let currentBatchSize = effectiveBatchSize
        guard currentBatchSize > 0 else {
            Log.debug("No network — skipping flush, \(pendingEvents.count) events queued")
            return
        }

        // Only one flush may be in-flight — otherwise a timer/threshold/retry/background
        // flush grabs the same prefix before the async removal and POSTs it twice.
        guard !isFlushing else {
            Log.debug("Flush already in progress — skipping overlapping flush")
            return
        }
        isFlushing = true

        // Also claim the cross-path upload owner so the background uploader cannot
        // POST the same batch concurrently. If the background path holds it, back off this cycle.
        guard EventUploadCoordinator.tryAcquire() else {
            isFlushing = false
            Log.debug("Flush deferred — background uploader is active")
            return
        }

        // Events another upload owner already resolved — the background uploader, or the last upload of a
        // queue `shutdown()` ended while this one loaded the same events from disk — are not sent again:
        // that owner removed them from disk, but this queue still holds its in-memory copies.
        // Removed from the store too: the other owner's removal may not have reached it.
        let resolvedElsewhere = Set(pendingEvents.lazy.map(\.event_id).filter(EventUploadCoordinator.wasResolved))
        if !resolvedElsewhere.isEmpty {
            pendingEvents.removeAll { resolvedElsewhere.contains($0.event_id) }
            eventStore.removeSent(eventIds: resolvedElsewhere)
            Log.debug("Skipped \(resolvedElsewhere.count) event(s) another upload already delivered")
        }
        guard !pendingEvents.isEmpty else {
            isFlushing = false
            EventUploadCoordinator.release()
            return
        }

        pendingEvents.removeAll { _ in true }
        let batch = Array(pendingEvents.prefix(currentBatchSize > 0 ? currentBatchSize : pendingEvents.count))
        let eventIds = Set(batch.map(\.event_id))

        Log.debug("Flushing \(batch.count) events")

        let payload: [String: Any] = ["batch": batch.map { event -> [String: Any] in
            guard let data = try? JSONEncoder().encode(event),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return [:]
            }
            return dict
        }]

        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload) else {
            Log.error("Failed to serialize event batch")
            isFlushing = false // Release the guard on this early-return path
            EventUploadCoordinator.release() // Release the cross-path claim
            return
        }

        // Strong: the upload always finishes and releases the flush guard and the process-wide upload
        // claim below, even when the queue's owner let go meanwhile (`flushForShutdown`). With a weak
        // capture a released queue returned here and the claim stayed held for the rest of the process.
        Self.uploadActivity.begin()
        Task { [self] in
            let success = await self.apiClient.sendEvents(bodyData)

            self.queue.async {
                if success {
                    // Remove sent events from memory and disk
                    self.pendingEvents.removeAll { eventIds.contains($0.event_id) }
                    self.eventStore.removeSent(eventIds: eventIds)
                    EventUploadCoordinator.markResolved(eventIds)
                    self.retryCount = 0
                    self.consecutiveFailures = 0
                    Log.debug("Flush successful: \(batch.count) events delivered")
                } else if self.apiClient.lastEventUploadRejectedPermanently {
                    // 🔴 DROP THE POISON BATCH — don't just pause. The ingest route refused this batch's
                    // CONTENT (400 / 413 / 422 in its own error shape): it fails identically forever, and `flush()` always takes
                    // the OLDEST `batchSize` events (`prefix`, above). Pausing WITHOUT removing this
                    // batch leaves it at the head of `pendingEvents`; the pause latch resets each new
                    // session, so it re-POSTs, 4xxs, and re-pauses forever — head-of-line-blocking
                    // EVERY later event until the 7-day disk horizon evicts it. Android drops it (see
                    // EventQueue.kt ClientError branch); iOS must too. A 401 / 403 / 404 or a page from a
                    // tunnel or proxy never lands here — those say nothing about the batch and keep it (below).
                    // The whole batch is a real loss, so count it into the
                    // server-visible dropped counter — each normal event +1, plus any carried
                    // `_sdk_events_dropped` meta count — so nothing vanishes silently.
                    var loss = 0
                    for event in batch {
                        if event.event_name == "_sdk_events_dropped" {
                            loss += (event.properties?["count"]?.value as? Int) ?? 0
                        } else {
                            loss += 1
                        }
                    }
                    if loss > 0 { DroppedEventsCounter.increment(loss) }
                    self.pendingEvents.removeAll { eventIds.contains($0.event_id) }
                    self.eventStore.removeSent(eventIds: eventIds)
                    EventUploadCoordinator.markResolved(eventIds)
                    // INCREMENT the failure latch (was: jump straight to
                    // maxConsecutiveFailures). The poison batch is already dropped above, so a
                    // single 400 (one malformed event) must NOT pause the whole queue for the
                    // session — that stalled every subsequent HEALTHY event until foreground.
                    // Android increments here (bumpFailureCounter → pause only at 5); iOS now
                    // matches, so it pauses only on SUSTAINED failure,
                    // and a lone bad batch self-heals on the next successful flush.
                    self.consecutiveFailures += 1
                    self.retryCount = 0
                    if self.consecutiveFailures >= self.maxConsecutiveFailures {
                        UploadPauseGate.set(true, owner: self.pauseOwner)
                        Log.error("Dropped batch of \(batch.count) after permanent 4xx; \(self.consecutiveFailures) consecutive failures — uploads paused until next foreground.")
                    } else {
                        Log.error("Dropping batch of \(batch.count) events after permanent 4xx (retry won't help); continuing with next batch.")
                    }
                } else if self.apiClient.lastEventUploadRejectionPausesUploads {
                    // A 401 / 403 (`APIClient.rejectionPausesUploads`) is about the key — or a tunnel or proxy in the
                    // way — not the batch: every batch would be refused alike, so retrying on a timer only drains the
                    // battery. The batch is KEPT (memory and disk), and uploads pause now (the background uploader
                    // too, through the gate) until the next foreground or `AppDNA.flush()`. Android `EventQueue`,
                    // same rule.
                    self.consecutiveFailures = max(self.consecutiveFailures + 1, self.maxConsecutiveFailures)
                    self.retryCount = 0
                    UploadPauseGate.set(true, owner: self.pauseOwner)
                    Log.error("Event upload refused; \(batch.count) events kept — uploads paused until next foreground / AppDNA.flush().")
                } else {
                    if self.retryCount < self.maxRetries {
                        // A server-supplied Retry-After wins over our backoff schedule.
                        // Otherwise: exponential base + jitter, so a fleet that was
                        // throttled together does not retry in lockstep. Matches Android.
                        let base = self.retryDelays[min(self.retryCount, self.retryDelays.count - 1)]
                        let delay = self.apiClient.consumeRetryAfter() ?? Self.jittered(base)
                        self.retryCount += 1
                        Log.debug("Flush failed, retrying in \(String(format: "%.2f", delay))s (attempt \(self.retryCount)/\(self.maxRetries))")
                        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [weak self] in
                            self?.flush(.scheduled)
                        }
                    } else {
                        self.consecutiveFailures += 1
                        self.retryCount = 0
                        if self.consecutiveFailures >= self.maxConsecutiveFailures {
                            UploadPauseGate.set(true, owner: self.pauseOwner)
                            Log.warning("Too many consecutive flush failures (\(self.consecutiveFailures)). Event uploads paused until next session.")
                        } else {
                            Log.warning("Max retries reached (\(self.maxRetries)). Will try again on next flush cycle.")
                        }
                    }
                }
                // Release the single-flush guard once this batch's upload is resolved
                // (success removal, permanent-fail pause, or retry scheduled).
                self.isFlushing = false
                EventUploadCoordinator.release() // Release the cross-path upload claim
                Self.uploadActivity.end()
            }
        }
    }
}
