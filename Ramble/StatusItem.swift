import AppKit
import Combine
import SwiftUI

/// The menu bar icon. Click for the Ramble panel; right-click (or Control-click) for Settings and Quit.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let state: AppState
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var iconUpdates: AnyCancellable?
    private var outsideClicks: Any?

    init(state: AppState) {
        self.state = state
        super.init()
        let host = NSHostingController(rootView: MenuView().environmentObject(state))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.delegate = self

        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        iconUpdates = state.$status.sink { [weak self] status in
            self?.item.button?.image = status.menuBarImage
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
            showPanel()
        }
    }

    /// Opens the panel under the icon. Returns false if the icon is not on screen, which happens when
    /// a full menu bar hides it, for example behind a MacBook's camera notch.
    @discardableResult func showPanel() -> Bool {
        guard let button = item.button, button.window?.occlusionState.contains(.visible) == true else { return false }
        state.accessibilityOK = Permissions.accessibilityGranted(prompt: false)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // .transient only closes the panel when Ramble stops being the active app, which a menu bar app
        // often never is. Close it on any click in another app or on the desktop as well.
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.popover.performClose(nil)
        }
        return true
    }

    func popoverDidClose(_ notification: Notification) {
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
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
        show("setup", title: "Set Up Ramble", resizable: false, onClose: { state.showMenuBarPanel() }) {
            SetupView().environmentObject(state)
        }
    }

    static func close(_ id: String) {
        open[id]?.close()
    }

    static func showDictionary(_ state: AppState) {
        show("dictionary", title: "Ramble Dictionary", resizable: true) { DictionaryView().environmentObject(state) }
    }

    private static var closeObservers: [String: NSObjectProtocol] = [:]

    private static func show<V: View>(_ id: String, title: String, resizable: Bool,
                                      onClose: (@MainActor () -> Void)? = nil, content: () -> V) {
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
        if let onClose {
            closeObservers[id] = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
                MainActor.assumeIsolated { onClose() }
            }
        }
    }
}

/// The app icon's mark for the menu bar: sound bars settling into lines of text, as a template image
/// that macOS tints for light and dark menu bars. Proportions follow design/icon.swift.
enum MenuBarIcon {
    static func mark(opacity: CGFloat) -> NSImage {
        let unit: CGFloat = 15.0 / 420  // the tallest bar is 15 pt
        let bars: [CGFloat] = [150, 300, 420, 240]
        let lines: [(width: CGFloat, alpha: CGFloat)] = [(210, 1), (150, 0.8), (190, 0.6)]
        let thick = 58 * unit, gap = 34 * unit, lineGap = 44 * unit
        let width = CGFloat(bars.count) * (thick + gap) + 6 * unit + 210 * unit
        let size = NSSize(width: ceil(width), height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            let mid = size.height / 2
            var x: CGFloat = 0
            for height in bars {
                NSColor.black.withAlphaComponent(opacity).setFill()
                let h = height * unit
                NSBezierPath(roundedRect: NSRect(x: x, y: mid - h / 2, width: thick, height: h),
                             xRadius: thick / 2, yRadius: thick / 2).fill()
                x += thick + gap
            }
            x += 6 * unit
            var y = mid + thick + lineGap - thick / 2  // three lines centered on the middle
            for line in lines {
                NSColor.black.withAlphaComponent(opacity * line.alpha).setFill()
                NSBezierPath(roundedRect: NSRect(x: x, y: y, width: line.width * unit, height: thick),
                             xRadius: thick / 2, yRadius: thick / 2).fill()
                y -= thick + lineGap
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Ramble"
        return image
    }
}
