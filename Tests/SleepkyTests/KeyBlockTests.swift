import AppKit
import Synchronization
import Testing

@testable import Sleepky

/// Replaces the event tap with a plain Mach port, so that no test needs the permission or touches real input.
private final class FakeTap: Sendable {
    /// `@unchecked`: the event and the pointer are only used while the block of the same test is alive.
    struct State: @unchecked Sendable {
        var now: UInt64 = 1_000
        var hasPermission = true
        var isEnabled = true
        var canEnable = true
        var testEvent: CGEvent?
        var info: UnsafeMutableRawPointer?
        var blockingCount = 0
        var failures: [KeyBlock.Failure] = []
        var beforeEnable: (@Sendable () -> Void)?
    }

    let state = Mutex(State())

    var system: TapSystem {
        TapSystem(
            now: { self.state.withLock { $0.now } },
            makeTap: { _, mask, info in
                nonisolated(unsafe) let info = info
                let isAllowed = self.state.withLock {
                    if mask == EventPolicy.mask { $0.info = info }
                    return $0.hasPermission
                }
                return isAllowed ? CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil) : nil
            },
            isEnabled: { _ in self.state.withLock { $0.isEnabled } },
            setEnabled: { _, enable in
                if enable { self.state.withLock { $0.beforeEnable }?() }
                self.state.withLock { $0.isEnabled = enable && $0.canEnable }
            },
            post: { event in
                nonisolated(unsafe) let event = event
                self.state.withLock { $0.testEvent = event }
            })
    }

    func makeBlock() -> KeyBlock? {
        KeyBlock(
            system: system,
            onBlocking: { self.state.withLock { $0.blockingCount += 1 } },
            onFailure: { failure in self.state.withLock { $0.failures.append(failure) } })
    }

    /// A block that has received its self-test event.
    func makeConfirmedBlock() throws -> KeyBlock {
        let block = try #require(makeBlock())
        #expect(try receiveTestEvent(block))
        return block
    }

    func receiveTestEvent(_ block: KeyBlock) throws -> Bool {
        let event = try #require(state.withLock { $0.testEvent })
        return block.handle(event.type, event)
    }

    func advance(seconds: UInt64) { state.withLock { $0.now += seconds * 1_000_000_000 } }
    var failures: [KeyBlock.Failure] { state.withLock { $0.failures } }
    var isEnabled: Bool { state.withLock { $0.isEnabled } }
}

struct KeyBlockTests {
    private let tap = FakeTap()

    private func key() throws -> CGEvent {
        try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
    }

    @Test func missingPermissionRefusesTheBlock() {
        tap.state.withLock { $0.hasPermission = false }
        #expect(tap.makeBlock() == nil)
        #expect(!KeyBlock.hasPermission(tap.system))
    }

    @Test func selfTestConfirmsBlockingOnce() throws {
        let block = try tap.makeConfirmedBlock()
        #expect(try tap.receiveTestEvent(block))
        #expect(tap.state.withLock { $0.blockingCount } == 1)
        block.check()
        #expect(tap.failures.isEmpty)
        #expect(tap.isEnabled)
    }

    @Test func keysAreDroppedOnlyUntilStop() throws {
        let block = try tap.makeConfirmedBlock()
        #expect(block.handle(.keyDown, try key()))
        block.stop()
        #expect(!block.handle(.keyDown, try key()))
        #expect(!tap.isEnabled)
        #expect(tap.failures.isEmpty)
    }

    @Test func callbackDropsKeysAndPassesOtherEvents() throws {
        let block = try tap.makeConfirmedBlock()
        let info = tap.state.withLock { $0.info }
        let proxy = try #require(CGEventTapProxy(bitPattern: 1))
        #expect(tapCallback(proxy, .keyDown, try key(), info) == nil)
        #expect(tapCallback(proxy, .mouseMoved, try key(), info) != nil)
        #expect(tapCallback(proxy, .keyDown, try key(), nil) != nil)
        withExtendedLifetime(block) {}
    }

    @Test func timeLimitEndsTheBlockOnce() throws {
        let block = try tap.makeConfirmedBlock()
        tap.advance(seconds: EventPolicy.timeLimitSeconds)
        #expect(!block.handle(.keyDown, try key()))
        block.check()
        block.check()
        #expect(tap.failures == [.timeLimit])
        #expect(!tap.isEnabled)
    }

    @Test func lostPermissionEndsTheBlock() throws {
        let block = try tap.makeConfirmedBlock()
        tap.state.withLock { $0.hasPermission = false }
        block.check()
        #expect(tap.failures == [.permissionLost])
    }

    @Test func permissionLostDuringTheSelfTestMeansNoEvents() throws {
        let block = try #require(tap.makeBlock())
        tap.state.withLock { $0.hasPermission = false }
        block.check()
        #expect(tap.failures == [.noEvents])
    }

    @Test func missingSelfTestEventEndsTheBlock() throws {
        let block = try #require(tap.makeBlock())
        block.check()
        #expect(tap.failures.isEmpty)
        tap.advance(seconds: 1)
        block.check()
        #expect(tap.failures == [.noEvents])
    }

    @Test(arguments: [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput])
    func disabledTapIsEnabledAgain(type: CGEventType) async throws {
        let block = try tap.makeConfirmedBlock()
        tap.state.withLock { $0.isEnabled = false }
        #expect(!block.handle(type, try key()))
        for _ in 0..<100 where !tap.isEnabled { try await Task.sleep(for: .milliseconds(5)) }
        #expect(tap.isEnabled)
        #expect(tap.failures.isEmpty)
        withExtendedLifetime(block) {}
    }

    @Test func tapThatStaysDisabledEndsTheBlock() throws {
        let block = try tap.makeConfirmedBlock()
        tap.state.withLock {
            $0.isEnabled = false
            $0.canEnable = false
        }
        block.check()
        #expect(tap.failures == [.noEvents])
    }

    @Test func stopWhileTheTapIsEnabledAgainLeavesItDisabled() throws {
        let block = try tap.makeConfirmedBlock()
        tap.state.withLock {
            $0.isEnabled = false
            $0.beforeEnable = { [weak block] in block?.stop() }
        }
        block.check()
        #expect(!tap.isEnabled)
        #expect(tap.failures.isEmpty)
    }

    @Test func releasingTheBlockStopsIt() throws {
        var block: KeyBlock? = try tap.makeConfirmedBlock()
        #expect(tap.isEnabled)
        withExtendedLifetime(block) {}
        block = nil
        #expect(!tap.isEnabled)
    }
}
