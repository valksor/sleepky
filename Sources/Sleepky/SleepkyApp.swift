import SwiftUI

/// Uses a status item and a popover instead of `MenuBarExtra`, whose window can come away from the menu bar when its
/// content changes height.
@main
@MainActor
final class SleepkyApp: NSObject, NSApplicationDelegate {
    private let keyboard: Keyboard
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()

    init(keyboard: Keyboard = Keyboard()) { self.keyboard = keyboard }

    static func main() {
        let delegate = SleepkyApp()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) { NSApplication.shared.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panel = NSHostingController(
            rootView: Panel(keyboard: keyboard, openAbout: { [weak self] in self?.openAbout() }))
        panel.sizingOptions = .preferredContentSize
        popover.contentViewController = panel
        popover.behavior = .transient
        popover.animates = false
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        // .transient alone does not close the panel after a click in another app.
        // This sees only mouse clicks, never keys.
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.closePanelAfterClickOutside() }
        }
        updateIcon()
    }

    /// Opening the app again is a way out when macOS has no room for the icon in the menu bar.
    /// If the keyboard is already on, it shows the panel, so that something visible happens.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let wasOff = keyboard.isOff
        keyboard.turnOn()
        if !wasOff, !popover.isShown { togglePanel() }
        return false
    }

    @objc private func togglePanel() {
        guard let button = statusItem.button, !popover.isShown else { return popover.performClose(nil) }
        keyboard.recheckPermission()
        // Gives the panel the focus.
        NSApplication.shared.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    /// Leaves a click on the icon to `togglePanel()`. Otherwise the panel would close and open again at once.
    private func closePanelAfterClickOutside() {
        // NSMouseInRect, because `contains` leaves out the top edge of the screen, where the icon is.
        if let icon = statusItem.button?.window?.frame, NSMouseInRect(NSEvent.mouseLocation, icon, false) { return }
        popover.close()
    }

    /// macOS adds the icon, name, version and copyright from Info.plist.
    private func openAbout() {
        popover.performClose(nil)
        let text = NSMutableAttributedString(
            string: "Turns the keyboard off so you can clean it.\n\nSource code and help")
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        text.addAttributes(
            [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor, .paragraphStyle: centered],
            range: NSRange(location: 0, length: text.length))
        text.addAttribute(
            .link, value: URL(string: "https://github.com/valksor/sleepky")!,
            range: (text.string as NSString).range(of: "Source code and help"))
        NSApplication.shared.activate()
        NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: text])
    }

    private func updateIcon() {
        let isOff = withObservationTracking {
            keyboard.isOff
        } onChange: { [weak self] in
            Task { @MainActor in self?.updateIcon() }
        }
        let pillow = isOff ? nil : Bundle.main.image(forResource: "AppIcon")
        pillow?.size = NSSize(width: 18, height: 18)
        // The tests run without the app bundle, so they get the keyboard symbol.
        let image = pillow ?? NSImage(systemSymbolName: isOff ? "lock.fill" : "keyboard", accessibilityDescription: nil)
        image?.accessibilityDescription = isOff ? "Sleepky, keyboard is off" : "Sleepky, keyboard is on"
        statusItem.button?.image = image
    }
}

struct Panel: View {
    let keyboard: Keyboard
    let openAbout: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { !keyboard.isOff }, set: { $0 ? keyboard.turnOn() : keyboard.turnOff() })) {
                Text("Keyboard").frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)

            if let time = keyboard.turnsOnAt {
                note("Turns on again at \(time.formatted(date: .omitted, time: .shortened))")
            }
            if let reason = keyboard.reason {
                note(reason.message)
                if reason.needsSettings {
                    Link("Open System Settings", destination: Self.settings)
                }
            }

            Divider()
            VStack(spacing: 2) {
                row("About Sleepky", action: openAbout)
                row("Quit Sleepky") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 260)
    }

    private func row(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private static let settings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
}

extension Keyboard.Reason {
    var needsSettings: Bool { self == .permission || self == .permissionLost || self == .noEvents }

    var message: String {
        switch self {
        case .permission: "Sleepky needs your permission to block keys. \(Self.instructions)"
        case .permissionLost: "The permission was removed, so the keyboard is on. \(Self.instructions)"
        case .noEvents: "macOS does not let Sleepky block keys, so the keyboard is on. \(Self.instructions)"
        case .protectedInput:
            "An app is protecting what you type, for example in a password field or a terminal. macOS does not let "
                + "Sleepky block keys then, so the keyboard is on. Switch to another app, then try again."
        case .usedKey:
            "Use the trackpad or mouse to switch the keyboard off. You need it to switch the keyboard on again."
        case .timeLimit: "The keyboard is on because the time limit ended."
        }
    }

    /// macOS 27.3 renamed the Accessibility permission and added a per-app choice that is not enough for Sleepky.
    private static var instructions: String {
        let steps =
            if #available(macOS 27.3, *) {
                "In Privacy & Security > System & App Protection Override, add Sleepky and choose Override System "
                    + "Protections. Choose Apps is not enough."
            } else {
                "In Privacy & Security > Accessibility, turn on Sleepky."
            }
        return steps + " If it is already there, remove it and add it again. Then use the switch again."
    }
}
