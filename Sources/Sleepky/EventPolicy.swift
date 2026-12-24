import CoreGraphics

/// Decides which events are dropped while the keyboard is off. Anything not named here passes.
enum EventPolicy {
    static let timeLimitSeconds: UInt64 = 600

    /// `NX_SYSDEFINED` from IOLLEvent.h. Carries media keys, but also the power key and extra mouse buttons.
    static let systemDefined: UInt32 = 14
    /// `NX_SUBTYPE_AUX_CONTROL_BUTTONS` (volume, brightness, media) and `NX_SUBTYPE_EJECT_KEY`.
    private static let keySubtypes: Set<Int64> = [8, 10]

    /// Undocumented field with the subtype of a system-defined event; a test pins it to `NSEvent.subtype`.
    /// `NSEvent` itself is not an option: it must not be created off the main thread.
    static let subtypeField = CGEventField(rawValue: 99)!

    static let keyTypes: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
    static let mask: CGEventMask = keyTypes.reduce(1 << systemDefined) { $0 | 1 << $1.rawValue }

    static func blocks(_ type: CGEventType, _ event: CGEvent, now: UInt64, deadline: UInt64) -> Bool {
        guard now < deadline else { return false }
        if type.rawValue == systemDefined {
            return keySubtypes.contains(event.getIntegerValueField(subtypeField))
        }
        return keyTypes.contains(type)
    }
}
