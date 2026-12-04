import AppKit
import Sparkle

/// Checks GitHub once a day for a newer Ramble, using Sparkle. Nothing installs until the user agrees, and
/// Sparkle only installs updates signed with Ramble's update key.
final class Updater: NSObject, SPUStandardUserDriverDelegate {
    private var controller: SPUStandardUpdaterController!
    private weak var state: AppState?

    @MainActor init(state: AppState) {
        self.state = state
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    @MainActor func checkNow() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    // Ramble runs in the background, so an update found by the daily check opens behind other windows
    // instead of taking focus while the user types, and the pill says it is there.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                   state userState: SPUUserUpdateState) {
        guard !userState.userInitiated else { return }
        let version = update.displayVersionString
        Task { @MainActor in self.state?.announce("Ramble \(version) is available · see the update window") }
    }
}
