import AppKit
import SwiftUI
import Testing

@testable import Sleepky

extension KeyboardTests {
    /// Not tested: opening the panel and the About window, because both take the focus from the app in use.
    @Test func iconShowsTheStateAndReopeningTurnsTheKeyboardOn() async {
        let blocks = FakeBlocks()
        let keyboard = blocks.makeKeyboard()
        _ = NSApplication.shared
        let app = SleepkyApp(keyboard: keyboard)
        defer { NSStatusBar.system.removeStatusItem(app.statusItem) }
        var label: String? { app.statusItem.button?.image?.accessibilityDescription }

        app.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        #expect(label == "Sleepky, keyboard is on")
        keyboard.turnOff()
        blocks.onBlocking[0]()
        await settle()
        await settle()
        #expect(label == "Sleepky, keyboard is off")
        #expect(!app.applicationShouldHandleReopen(.shared, hasVisibleWindows: false))
        #expect(!keyboard.isOff)
        await settle()
        #expect(label == "Sleepky, keyboard is on")
    }

    @Test func panelGrowsToShowTheTimeOrTheReason() async {
        let blocks = FakeBlocks()
        let keyboard = blocks.makeKeyboard()
        func height() -> CGFloat {
            NSHostingView(rootView: Panel(keyboard: keyboard, openAbout: {})).fittingSize.height
        }

        let idle = height()
        keyboard.turnOff()
        blocks.onBlocking[0]()
        await settle()
        #expect(height() > idle)
        keyboard.turnOn()
        #expect(height() == idle)
        blocks.hasPermission = false
        keyboard.turnOff()
        #expect(height() > idle)
    }

    @Test(arguments: [
        (Keyboard.Reason.permission, true), (.permissionLost, true), (.noEvents, true), (.protectedInput, false),
        (.usedKey, false), (.timeLimit, false),
    ])
    func onlyPermissionProblemsLinkToSettings(reason: Keyboard.Reason, needsSettings: Bool) {
        #expect(reason.needsSettings == needsSettings)
        #expect(reason.message.contains("Privacy & Security") == needsSettings)
    }
}
