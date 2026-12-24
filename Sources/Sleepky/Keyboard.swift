import Accessibility
import AppKit
import Carbon
import Observation

/// The on/off switch. Turns the keyboard on whenever it cannot be sure that keys are blocked.
@MainActor
@Observable
final class Keyboard {
    /// Why the keyboard is on although the user did not ask for it.
    enum Reason {
        case permission, permissionLost, noEvents, protectedInput, usedKey, timeLimit
    }

    /// Starts to block keys and returns the function that stops it, or nil if the permission is missing.
    typealias StartBlock = (
        _ onBlocking: @escaping @Sendable () -> Void, _ onFailure: @escaping @Sendable (KeyBlock.Failure) -> Void
    ) -> (() -> Void)?

    private(set) var turnsOnAt: Date?
    private(set) var reason: Reason?
    var isOff: Bool { turnsOnAt != nil }

    @ObservationIgnored private let startBlock: StartBlock
    @ObservationIgnored private let isInputProtected: () -> Bool
    @ObservationIgnored private let currentEventType: () -> NSEvent.EventType?
    @ObservationIgnored private let hasPermission: () -> Bool
    @ObservationIgnored private let requestPermission: () -> Void
    @ObservationIgnored private var stopBlock: (() -> Void)?
    /// Identifies the current block, so that late results from an earlier one are ignored.
    @ObservationIgnored private var blockID: UUID?
    @ObservationIgnored private var inputTimer: Timer?
    @ObservationIgnored private var activity: NSObjectProtocol?

    init(
        startBlock: @escaping StartBlock = { onBlocking, onFailure in
            KeyBlock(onBlocking: onBlocking, onFailure: onFailure).map { block in { block.stop() } }
        },
        isInputProtected: @escaping () -> Bool = { IsSecureEventInputEnabled() },
        currentEventType: @escaping () -> NSEvent.EventType? = { NSApplication.shared.currentEvent?.type },
        hasPermission: @escaping () -> Bool = { KeyBlock.hasPermission() },
        requestPermission: @escaping () -> Void = { CGRequestPostEventAccess() }
    ) {
        self.startBlock = startBlock
        self.isInputProtected = isInputProtected
        self.currentEventType = currentEventType
        self.hasPermission = hasPermission
        self.requestPermission = requestPermission
        for name in [
            NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification,
        ] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(turnOn), name: name, object: nil)
        }
        // Undocumented, but there is no public notification for the screen lock. By default, macOS holds distributed
        // notifications back while the app is in the background, and Sleepky almost always is.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(turnOn), name: Notification.Name("com.apple.screenIsLocked"), object: nil,
            suspensionBehavior: .deliverImmediately)
    }

    func turnOff() {
        turnOn()
        reason = nil
        // Someone who can use the switch only with a key could not turn the keyboard on again.
        if let type = currentEventType(), type == .keyDown || type == .keyUp {
            return explain(.usedKey)
        }
        guard !isInputProtected() else { return explain(.protectedInput) }

        let id = UUID()
        blockID = id
        stopBlock = startBlock(
            { [weak self] in Task { @MainActor in self?.didStartBlocking(id) } },
            { [weak self] failure in Task { @MainActor in self?.didFail(failure, id) } })
        if stopBlock == nil {
            explain(.permission)
            requestPermission()
        }
    }

    @objc func turnOn() {
        stopBlock?()
        stopBlock = nil
        blockID = nil
        turnsOnAt = nil
        inputTimer?.invalidate()
        inputTimer = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    /// Removes a request for the permission after the user has granted it.
    func recheckPermission() {
        if reason == .permission || reason == .permissionLost, hasPermission() { reason = nil }
    }

    private func didStartBlocking(_ id: UUID) {
        guard id == blockID else { return }
        turnsOnAt = Date(timeIntervalSinceNow: TimeInterval(EventPolicy.timeLimitSeconds))
        AccessibilityNotification.Announcement("Keyboard is off").post()
        // Without this, App Nap can delay the checks.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "The keyboard is off")
        // On the main thread, because IsSecureEventInputEnabled is not thread-safe.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self, self.isInputProtected() { self.turnOnEarly(.protectedInput) }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        inputTimer = timer
    }

    private func didFail(_ failure: KeyBlock.Failure, _ id: UUID) {
        guard id == blockID else { return }
        switch failure {
        case .timeLimit: turnOnEarly(.timeLimit)
        case .permissionLost: turnOnEarly(.permissionLost)
        case .noEvents: turnOnEarly(.noEvents)
        }
    }

    /// Beeps, because the user may still be wiping the keys.
    private func turnOnEarly(_ reason: Reason) {
        turnOn()
        explain(reason)
        NSSound.beep()
    }

    private func explain(_ reason: Reason) {
        self.reason = reason
        AccessibilityNotification.Announcement(reason.message).post()
    }
}
