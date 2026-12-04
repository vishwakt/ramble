import AppKit
import FluidAudio
import Foundation

/// A model on this Mac that Ramble can use, and the files to remove to delete it.
struct StoredModel: Identifiable {
    let id: String  // a SpeechModel raw value, ModelStorage.vocabularyHelperID, or a Hugging Face repo ID
    let name: String
    let files: [URL]
    let bytes: Int64
}

/// Finds and deletes Ramble's models. They live in folders other apps can share (FluidAudio's folder, the
/// Hugging Face cache), so Ramble remembers which ones it downloaded itself. Uninstall deletes only those
/// and leaves models that were already on the Mac for the apps that put them there.
enum ModelStorage {
    static let vocabularyHelperID = "parakeet-ctc-110m"
    private static let downloadedKey = "downloadedModels"

    /// IDs of the models Ramble downloaded itself.
    static var downloadedByRamble: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: downloadedKey) ?? [])
    }

    static func recordDownload(_ id: String) {
        UserDefaults.standard.set(downloadedByRamble.union([id]).sorted(), forKey: downloadedKey)
    }

    /// Versions before 1.1.1 kept no record. On a Mac that already ran Ramble, count the models it can use
    /// as its own, since it most likely downloaded them.
    static func startRecording(ranBefore: Bool) {
        guard UserDefaults.standard.object(forKey: downloadedKey) == nil else { return }
        UserDefaults.standard.set(ranBefore ? onDisk().map(\.id) : [], forKey: downloadedKey)
    }

    /// Every model Ramble can use that is on this Mac. `customID` is the custom cleanup model, if any.
    static func onDisk(customID: String = "") -> [StoredModel] {
        var found: [StoredModel] = []
        for model in SpeechModel.allCases where model.isDownloaded {
            found.append(stored(model.rawValue, model.name, [model.folder]))
        }
        let helper = CtcModels.defaultCacheDirectory(for: .ctc110m)
        if CtcModels.modelsExist(at: helper) {
            found.append(stored(vocabularyHelperID, "Parakeet dictionary helper", [helper]))
        }
        var cleanupIDs = CleanupModel.all.filter { $0.sizeGB != nil }.map(\.id)
        for id in [customID] + downloadedByRamble.sorted() where id.contains("/") && !cleanupIDs.contains(id) {
            cleanupIDs.append(id)
        }
        for id in cleanupIDs where HuggingFaceCache.hasModel(id) {
            found.append(stored(id, CleanupModel.all.first { $0.id == id }?.name ?? id, HuggingFaceCache.files(of: id)))
        }
        return found
    }

    static func delete(_ model: StoredModel) throws {
        for url in model.files where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        UserDefaults.standard.set(downloadedByRamble.subtracting([model.id]).sorted(), forKey: downloadedKey)
    }

    static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private static func stored(_ id: String, _ name: String, _ files: [URL]) -> StoredModel {
        StoredModel(id: id, name: name, files: files, bytes: files.reduce(0) { $0 + size(of: $1) })
    }

    /// Disk space used by a file or folder, not following links.
    private static func size(of url: URL) -> Int64 {
        let key = URLResourceKey.totalFileAllocatedSizeKey
        func one(_ url: URL) -> Int64 { Int64((try? url.resourceValues(forKeys: [key]))?.totalFileAllocatedSize ?? 0) }
        guard let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [key]) else { return 0 }
        var total = one(url)
        for case let item as URL in items { total += one(item) }
        return total
    }
}

extension SpeechModel {
    var folder: URL {
        switch self {
        case .parakeetV3: AsrModels.defaultCacheDirectory(for: .v3)
        case .parakeetV2: AsrModels.defaultCacheDirectory(for: .v2)
        case .whisperTurbo, .whisperSmallEn: WhisperTranscriber.localFolder(whisperKitName!)
        }
    }
}

/// macOS gives an app no chance to clean up when it is dragged to the Trash, so Ramble offers its own uninstall.
@MainActor
enum Uninstaller {
    static func run(_ state: AppState) {
        let all = ModelStorage.onDisk(customID: state.customCleanupID)
        let ours = ModelStorage.downloadedByRamble
        let delete = all.filter { ours.contains($0.id) }
        let keep = all.filter { !ours.contains($0.id) }
        func list(_ models: [StoredModel]) -> String {
            models.map { "• \($0.name), \(ModelStorage.format($0.bytes))" }.joined(separator: "\n")
        }

        var text = "This moves Ramble to the Trash and deletes its settings, your dictionary and your stats"
        text += delete.isEmpty ? "." : ", and the models it downloaded:\n\n" + list(delete)
        if !keep.isEmpty {
            text += "\n\nThese were on your Mac before Ramble, so they stay for the apps that use them:\n\n" + list(keep)
        }
        let alert = NSAlert()
        alert.messageText = "Uninstall Ramble?"
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Uninstall").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        for model in delete { try? ModelStorage.delete(model) }
        try? LaunchAtLogin.set(false)
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.removeItem(at: support.appendingPathComponent("Ramble"))
        if let id = Bundle.main.bundleIdentifier {
            // Takes Ramble off the Microphone and Accessibility lists in System Settings.
            let reset = Process()
            reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            reset.arguments = ["reset", "All", id]
            try? reset.run()
            reset.waitUntilExit()
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        try? FileManager.default.trashItem(at: Bundle.main.bundleURL, resultingItemURL: nil)
        exit(0)  // not NSApp.terminate, which could save settings again on the way out
    }
}
