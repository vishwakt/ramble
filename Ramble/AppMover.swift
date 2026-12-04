import AppKit

/// Offers to move Ramble into Applications when it is opened from somewhere else, usually Downloads.
/// Outside Applications, macOS runs a downloaded app from a temporary read-only copy, which stops
/// automatic updates and opening at login, and the app is easy to lose.
@MainActor
enum AppMover {
    private static let suppressKey = "moveToApplicationsSuppressed"

    /// Returns true if Ramble is moving and about to quit (the copy in Applications opens instead).
    static func offerIfNeeded() -> Bool {
        let source = originalLocation()
        let folder = applicationsFolder()
        guard !source.path.hasPrefix(folder.path + "/"),
              !UserDefaults.standard.bool(forKey: suppressKey) else { return false }

        let alert = NSAlert()
        alert.messageText = "Move Ramble to your Applications folder?"
        alert.informativeText = "Ramble is running from \(source.deletingLastPathComponent().lastPathComponent). "
            + "In Applications it can update itself and open when you log in."
        alert.addButton(withTitle: "Move to Applications")
        alert.addButton(withTitle: "Not Now")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don't ask again"
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()
        if alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: suppressKey) }
        guard answer == .alertFirstButtonReturn else { return false }

        let destination = folder.appendingPathComponent(source.lastPathComponent)
        do {
            // An older Ramble may be running from Applications; quit it before replacing it.
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            where app != .current { app.terminate() }
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.trashItem(at: destination, resultingItemURL: nil)
            }
            try FileManager.default.moveItem(at: source, to: destination)
        } catch {
            let failed = NSAlert()
            failed.messageText = "Ramble could not move itself"
            failed.informativeText = "Drag Ramble into your Applications folder in Finder, then open it from there.\n\n"
                + error.localizedDescription
            failed.runModal()
            return false
        }
        // The user already chose to open this app. Without this, macOS would keep running it from a
        // temporary copy, because it was not moved in Finder.
        run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", destination.path])
        run("/usr/bin/open", ["-n", destination.path], wait: false)
        return true
    }

    /// Where the app really is. A downloaded app opened in place runs from a temporary copy
    /// (App Translocation); this finds the original, for example in Downloads.
    private static func originalLocation() -> URL {
        let url = Bundle.main.bundleURL
        guard url.path.contains("/AppTranslocation/"),
              let security = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY),
              let symbol = dlsym(security, "SecTranslocateCreateOriginalPathForURL") else { return url }
        typealias Original = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        let original = unsafeBitCast(symbol, to: Original.self)
        return original(url as CFURL, nil)?.takeRetainedValue() as URL? ?? url
    }

    /// /Applications. Testing can point it elsewhere with `-testApplicationsFolder <path>`.
    private static func applicationsFolder() -> URL {
        URL(fileURLWithPath: UserDefaults.standard.string(forKey: "testApplicationsFolder") ?? "/Applications")
    }

    private static func run(_ tool: String, _ arguments: [String], wait: Bool = true) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try? process.run()
        if wait { process.waitUntilExit() }
    }
}
