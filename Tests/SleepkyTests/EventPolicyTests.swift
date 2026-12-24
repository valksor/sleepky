import AppKit
import Testing

@testable import Sleepky

private let deadline: UInt64 = 1_000

private func blocks(_ event: CGEvent, now: UInt64 = deadline - 1) -> Bool {
    EventPolicy.blocks(event.type, event, now: now, deadline: deadline)
}

private func key(down: Bool = true) throws -> CGEvent {
    try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down))
}

private func system(subtype: Int16) throws -> CGEvent {
    let event = NSEvent.otherEvent(
        with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
        subtype: subtype, data1: 0, data2: 0)
    return try #require(event?.cgEvent)
}

@MainActor
struct EventPolicyTests {
    @Test func keysAreBlocked() throws {
        #expect(blocks(try key(down: true)))
        #expect(blocks(try key(down: false)))
        let modifier = try key()
        modifier.type = .flagsChanged
        #expect(blocks(modifier))
    }

    @Test(arguments: [Int16(8), 10]) func mediaAndEjectKeysAreBlocked(subtype: Int16) throws {
        #expect(blocks(try system(subtype: subtype)))
    }

    /// 0 unknown, 1 power key, 7 mouse buttons, 11 sleep, 12 restart, 13 shutdown.
    @Test(arguments: [Int16(0), 1, 7, 11, 12, 13]) func otherSystemEventsPass(subtype: Int16) throws {
        #expect(!blocks(try system(subtype: subtype)))
    }

    @Test(arguments: [Int16(1), 7, 8, 10, 13]) func subtypeFieldMatchesNSEvent(subtype: Int16) throws {
        #expect(try system(subtype: subtype).getIntegerValueField(EventPolicy.subtypeField) == Int64(subtype))
    }

    @Test(arguments: [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp, .rightMouseDown, .leftMouseDragged])
    func pointerPassesAndIsNotRequested(type: CGEventType) throws {
        let event = try #require(
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: .left))
        #expect(!blocks(event))
        #expect(EventPolicy.mask & (1 << type.rawValue) == 0)
    }

    @Test func scrollPassesAndIsNotRequested() throws {
        let event = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
        #expect(!blocks(event))
        #expect(EventPolicy.mask & (1 << CGEventType.scrollWheel.rawValue) == 0)
    }

    @Test func keysPassFromTheTimeLimitOnward() throws {
        #expect(!blocks(try key(), now: deadline))
        #expect(!blocks(try key(), now: deadline + 1))
        #expect(!blocks(try system(subtype: 8), now: deadline))
    }
}

struct BlockStateTests {
    @Test func confirmsOnce() {
        let state = BlockState(deadline: deadline)
        #expect(state.confirm(now: 0))
        #expect(!state.confirm(now: 0))
        #expect(state.current == .blocking)
    }

    @Test func lateSelfTestCannotRestartAnEndedBlock() {
        let state = BlockState(deadline: deadline)
        #expect(state.end())
        #expect(!state.end())
        #expect(!state.confirm(now: 0))
        #expect(state.current == .ended)
    }

    @Test func selfTestAtTheTimeLimitDoesNotCount() {
        #expect(!BlockState(deadline: deadline).confirm(now: deadline))
    }
}
