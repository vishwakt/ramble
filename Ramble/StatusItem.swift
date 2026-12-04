import AppKit
import Combine
import SwiftUI

/// The menu bar icon. Click for the Ramble panel; right-click (or Control-click) for Settings and Quit.
@MainActor
final class StatusItemController: NSObject {
    private let state: AppState
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var iconUpdates: AnyCancellable?

    init(state: AppState) {
        self.state = state
        super.init()
        let host = NSHostingController(rootView: MenuView().environmentObject(state))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient

        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        iconUpdates = state.$status.sink { [weak self] status in
            self?.item.button?.image = NSImage(systemSymbolName: status.icon, accessibilityDescription: "Ramble")
        }
    }

    @objc private func clicked() {
        guard let event = NSApp.currentEvent, let button = item.button else { return }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            popover.performClose(nil)
            item.menu = contextMenu()
            button.performClick(nil)  // shows the menu in the usual place
            item.menu = nil  // so the next left click opens the panel again
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            state.accessibilityOK = Permissions.accessibilityGranted(prompt: false)
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Edit Dictionary…", action: #selector(openDictionary), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Setup Guide…", action: #selector(openSetup), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Ramble", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    @objc private func openSettings() { Windows.showSettings(state) }
    @objc private func openDictionary() { Windows.showDictionary(state) }
    @objc private func openSetup() { Windows.showSetup(state) }
    @objc private func checkForUpdates() { state.updater?.checkNow() }
}

/// Ramble's regular windows. A menu-bar app has no Dock icon, so each one brings the app forward.
@MainActor
enum Windows {
    private static var open: [String: NSWindow] = [:]

    static func showSettings(_ state: AppState) {
        show("settings", title: "Ramble Settings", resizable: false) { SettingsView().environmentObject(state) }
    }

    static func showSetup(_ state: AppState) {
        show("setup", title: "Set Up Ramble", resizable: false) { SetupView().environmentObject(state) }
    }

    static func close(_ id: String) {
        open[id]?.close()
    }

    static func showDictionary(_ state: AppState) {
        show("dictionary", title: "Ramble Dictionary", resizable: true) { DictionaryView().environmentObject(state) }
    }

    private static func show<V: View>(_ id: String, title: String, resizable: Bool, content: () -> V) {
        NSApp.activate(ignoringOtherApps: true)
        if let window = open[id] {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: content()))
        window.title = title
        if !resizable { window.styleMask.remove(.resizable) }
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        open[id] = window
    }
}
