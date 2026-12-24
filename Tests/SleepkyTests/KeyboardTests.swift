import AppKit
import Testing

@testable import Sleepky

/// Records what `Keyboard` starts and stops, and lets a test deliver results late.
@MainActor
final class FakeBlocks {
    private(set) var onBlocking: [@Sendable () -> Void] = []
    private(set) var onFailure: [@Sendable (KeyBlock.Failure) -> Void] = []
    private(set) var stopped: [Int] = []
    private(set) var permissionRequests = 0
    var hasPermission = true
    var isInputProtected = false
    var currentEventType: NSEvent.EventType?

    func makeKeyboard() -> Keyboard {
        Keyboard(
            startBlock: { onBlocking, onFailure in
                guard self.hasPermission else { return nil }
                let index = self.onBlocking.count
                self.onBlocking.append(onBlocking)
                self.onFailure.append(onFailure)
                return { self.stopped.append(index) }
            },
            isInputProtected: { self.isInputProtected },
            currentEventType: { self.currentEventType },
            hasPermission: { self.hasPermission },
            requestPermission: { self.permissionRequests += 1 })
    }
}

/// Lets the main-actor tasks that are already queued run.
@MainActor
func settle() async { await Task { @MainActor in }.value }

/// Serialized, because a workspace notification reaches the `Keyboard` of every test that is running.
@MainActor
@Suite(.serialized)
struct KeyboardTests {
    @Test func isOffOnlyAfterBlockingIsConfirmed() async {
        let blocks = FakeBlocks()
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        #expect(!keyboard.isOff)
        blocks.onBlocking[0]()
        await settle()
        #expect(keyboard.isOff)
        keyboard.turnOn()
        #expect(!keyboard.isOff)
        #expect(blocks.stopped == [0])
    }

    @Test func lateConfirmationIsIgnored() async {
        let blocks = FakeBlocks()
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        blocks.onBlocking[0]()
        keyboard.turnOn()
        await settle()
        #expect(!keyboard.isOff)
    }

    @Test func lateFailureDoesNotEndTheNextBlock() async {
        let blocks = FakeBlocks()
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        keyboard.turnOff()
        blocks.onBlocking[1]()
        blocks.onFailure[0](.timeLimit)
        await settle()
        #expect(keyboard.isOff)
        #expect(keyboard.reason == nil)
        keyboard.turnOn()
    }

    @Test(arguments: [
        (KeyBlock.Failure.timeLimit, Keyboard.Reason.timeLimit), (.permissionLost, .permissionLost),
        (.noEvents, .noEvents),
    ])
    func failureTurnsTheKeyboardOnAndSaysWhy(failure: KeyBlock.Failure, reason: Keyboard.Reason) async {
        let blocks = FakeBlocks()
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        blocks.onBlocking[0]()
        blocks.onFailure[0](failure)
        await settle()
        #expect(!keyboard.isOff)
        #expect(keyboard.reason == reason)
        #expect(blocks.stopped == [0])
    }

    @Test func missingPermissionIsRequestedAndExplainedUntilItIsGranted() {
        let blocks = FakeBlocks()
        blocks.hasPermission = false
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        #expect(!keyboard.isOff)
        #expect(keyboard.reason == .permission)
        #expect(blocks.permissionRequests == 1)
        keyboard.recheckPermission()
        #expect(keyboard.reason == .permission)
        blocks.hasPermission = true
        keyboard.recheckPermission()
        #expect(keyboard.reason == nil)
    }

    @Test func protectedInputIsRefused() {
        let blocks = FakeBlocks()
        blocks.isInputProtected = true
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        #expect(blocks.onBlocking.isEmpty)
        #expect(keyboard.reason == .protectedInput)
        // The permission is there, but it is not the reason.
        keyboard.recheckPermission()
        #expect(keyboard.reason == .protectedInput)
    }

    @Test func protectedInputTurnsTheKeyboardOn() async throws {
        let blocks = FakeBlocks()
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        blocks.onBlocking[0]()
        await settle()
        #expect(keyboard.isOff)
        blocks.isInputProtected = true
        for _ in 0..<100 where keyboard.isOff { try await Task.sleep(for: .milliseconds(50)) }
        #expect(!keyboard.isOff)
        #expect(keyboard.reason == .protectedInput)
        #expect(blocks.stopped == [0])
    }

    @Test(arguments: [NSEvent.EventType.keyDown, .keyUp]) func switchingOffWithAKeyIsRefused(type: NSEvent.EventType) {
        let blocks = FakeBlocks()
        blocks.currentEventType = type
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        #expect(blocks.onBlocking.isEmpty)
        #expect(keyboard.reason == .usedKey)
    }

    @Test func switchingOffWithAClickIsAllowed() {
        let blocks = FakeBlocks()
        blocks.currentEventType = .leftMouseUp
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        #expect(blocks.onBlocking.count == 1)
        #expect(keyboard.reason == nil)
    }

    /// The screen lock is not tested: its notification would reach every app on the Mac.
    @Test(arguments: [
        NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
        NSWorkspace.sessionDidResignActiveNotification,
    ])
    func sleepAndUserSwitchTurnTheKeyboardOn(name: Notification.Name) async {
        let blocks = FakeBlocks()
        let keyboard = blocks.makeKeyboard()
        keyboard.turnOff()
        blocks.onBlocking[0]()
        await settle()
        #expect(keyboard.isOff)
        NSWorkspace.shared.notificationCenter.post(name: name, object: nil)
        #expect(!keyboard.isOff)
        #expect(blocks.stopped == [0])
    }
}
