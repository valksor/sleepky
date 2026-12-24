import CoreGraphics
import Foundation
import Synchronization

/// Nanoseconds from a clock that keeps running during sleep and ignores changes to the system time.
func nowNanos() -> UInt64 { clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) }

/// The state of one "keyboard off" period. `ended` is final, so a late result can never block the keyboard again.
final class BlockState: Sendable {
    enum Phase { case testing, blocking, ended }

    let deadline: UInt64
    private let phase = Mutex(Phase.testing)

    init(deadline: UInt64) { self.deadline = deadline }

    var current: Phase { phase.withLock { $0 } }

    /// Returns true only for the call that starts the blocking phase.
    func confirm(now: UInt64) -> Bool {
        phase.withLock {
            guard $0 == .testing, now < deadline else { return false }
            $0 = .blocking
            return true
        }
    }

    /// Returns true only for the call that ends the period.
    func end() -> Bool {
        phase.withLock {
            guard $0 != .ended else { return false }
            $0 = .ended
            return true
        }
    }
}

/// The calls that need the permission or affect real input, so that tests can replace them.
struct TapSystem: Sendable {
    var now: @Sendable () -> UInt64 = { nowNanos() }
    var makeTap: @Sendable (CGEventTapPlacement, CGEventMask, UnsafeMutableRawPointer?) -> CFMachPort? = {
        CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: $0, options: .defaultTap, eventsOfInterest: $1, callback: tapCallback,
            userInfo: $2)
    }
    var isEnabled: @Sendable (CFMachPort) -> Bool = { CGEvent.tapIsEnabled(tap: $0) }
    var setEnabled: @Sendable (CFMachPort, Bool) -> Void = { CGEvent.tapEnable(tap: $0, enable: $1) }
    var post: @Sendable (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
}

/// Drops keyboard events with an event tap until `stop()`, the time limit, or a failed check.
///
/// The tap callback and the checks run on their own threads, so the time limit and the permission check work even if
/// the main thread hangs. If the process dies, macOS removes the tap. `BlockState` is never locked during a
/// CoreGraphics call.
///
/// `@unchecked`: the only non-Sendable member is `port`, which never changes and is safe to use from any thread.
final class KeyBlock: @unchecked Sendable {
    enum Failure { case timeLimit, permissionLost, noEvents }

    /// Marks the self-test event ("slpk"), so that the callback can recognize and drop it.
    private static let testMarker: Int64 = 0x736C_706B
    private static let testTimeout: UInt64 = 900_000_000

    private let system: TapSystem
    private let state: BlockState
    private let testDeadline: UInt64
    private let port: CFMachPort
    private let checks = DispatchQueue(label: "com.valksor.sleepky.checks", qos: .userInteractive)
    private let timer: DispatchSourceTimer
    private let onBlocking: @Sendable () -> Void
    private let onFailure: @Sendable (Failure) -> Void

    /// Returns nil if macOS refuses the event tap, which means that the permission is missing.
    /// The closures run on a background thread.
    init?(
        system: TapSystem = TapSystem(),
        onBlocking: @escaping @Sendable () -> Void,
        onFailure: @escaping @Sendable (Failure) -> Void
    ) {
        let now = system.now()
        let context = TapContext()
        let retained = Unmanaged.passRetained(context)
        guard let port = system.makeTap(.headInsertEventTap, EventPolicy.mask, retained.toOpaque()) else {
            retained.release()
            return nil
        }
        self.system = system
        state = BlockState(deadline: now + EventPolicy.timeLimitSeconds * 1_000_000_000)
        testDeadline = now + Self.testTimeout
        self.port = port
        timer = DispatchSource.makeTimerSource(queue: checks)
        self.onBlocking = onBlocking
        self.onFailure = onFailure

        context.block = self
        timer.setEventHandler { [weak self] in self?.check() }
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.resume()
        startTapThread(retained)
        postTestEvent()
    }

    deinit { stop() }

    func stop() { finish(nil) }

    // MARK: - Tap

    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            checks.async { [weak self] in self?.check() }
            return false
        }
        if event.getIntegerValueField(.eventSourceUserData) == Self.testMarker {
            if state.confirm(now: system.now()) { onBlocking() }
            return true
        }
        return state.current != .ended && EventPolicy.blocks(type, event, now: system.now(), deadline: state.deadline)
    }

    private func startTapThread(_ context: Unmanaged<TapContext>) {
        let state = state
        nonisolated(unsafe) let port = port
        nonisolated(unsafe) let context = context
        let thread = Thread {
            // nil if the block ended before this thread started.
            if let source = CFMachPortCreateRunLoopSource(nil, port, 0) {
                CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
                while state.current != .ended, CFRunLoopRunInMode(.defaultMode, 1, false) != .finished {}
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .defaultMode)
            }
            CFMachPortInvalidate(port)
            context.release()  // The callback runs only on this thread, so it cannot use the context after this.
        }
        thread.name = "com.valksor.sleepky.tap"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// Posts the release of F20, a key that Mac keyboards do not have. The callback always drops it.
    private func postTestEvent() {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0x5A, keyDown: false) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: Self.testMarker)
        system.post(event)
    }

    // MARK: - Checks

    func check() {
        let now = system.now()
        if now >= state.deadline { return finish(.timeLimit) }
        let isTesting = state.current == .testing
        guard CFMachPortIsValid(port), Self.hasPermission(system) else {
            return finish(isTesting ? .noEvents : .permissionLost)
        }
        if isTesting, now >= testDeadline { return finish(.noEvents) }
        if state.current != .ended, !system.isEnabled(port) {
            system.setEnabled(port, true)
            // stop() can run between the check and the enable.
            if state.current == .ended { return system.setEnabled(port, false) }
            if !system.isEnabled(port) { finish(.noEvents) }
        }
    }

    /// Creating an active tap is the only reliable test: `AXIsProcessTrusted()` can stay true after the user removes
    /// the app from the list. macOS refuses an active tap for any event type without the permission, so the probe asks
    /// for a drawing-tablet event, and no key, pointer or scroll event ever waits for it.
    static func hasPermission(_ system: TapSystem = TapSystem()) -> Bool {
        let mask: CGEventMask = 1 << CGEventType.tabletProximity.rawValue
        guard let probe = system.makeTap(.tailAppendEventTap, mask, nil) else { return false }
        system.setEnabled(probe, false)
        CFMachPortInvalidate(probe)
        return true
    }

    private func finish(_ failure: Failure?) {
        guard state.end() else { return }
        system.setEnabled(port, false)
        CFMachPortInvalidate(port)
        timer.cancel()
        if let failure { onFailure(failure) }
    }
}

/// What the C callback points to. The tap thread owns it, so it outlives every callback.
private final class TapContext {
    weak var block: KeyBlock?
}

let tapCallback: CGEventTapCallBack = { _, type, event, info in
    guard let info,
        let block = Unmanaged<TapContext>.fromOpaque(info).takeUnretainedValue().block,
        block.handle(type, event)
    else { return Unmanaged.passUnretained(event) }
    return nil
}
