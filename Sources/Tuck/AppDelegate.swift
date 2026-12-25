import AppKit
import ServiceManagement
import TuckCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var store: Store!
    private var panel: PanelController!
    private var restoreIcon: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let demo = ProcessInfo.processInfo.environment["TUCK_DEMO_DIR"]
        let directory = demo.map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Tuck")
        let pasteboard = demo == nil ? NSPasteboard.general : NSPasteboard(name: .init("tuck-demo"))

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = statusItem.button!
        button.image = Glyph.pocket
        button.setAccessibilityLabel("Tuck")
        button.target = self
        button.action = #selector(statusClicked)
        // Acting on mouse down instead of mouse up makes opening feel immediate.
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])

        store = Store(directory: directory)
        panel = PanelController(store: store, pasteboard: pasteboard, button: button)
        panel.onCopy = { [weak self] in self?.flashCopied() }
    }

    func applicationWillTerminate(_ notification: Notification) { store.retryFailedSave() }

    @objc private func statusClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            panel.toggle()
        }
    }

    private func flashCopied() {
        restoreIcon?.cancel()
        statusItem.button?.image = Glyph.symbol("checkmark", size: 14, weight: .bold)
        let restore = DispatchWorkItem { [weak self] in
            self?.statusItem.button?.image = Glyph.pocket
        }
        restoreIcon = restore
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: restore)
    }

    private func showMenu() {
        panel.close()
        let menu = NSMenu()
        let login = menu.addItem(
            withTitle: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit Tuck", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}
