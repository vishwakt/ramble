import Foundation

/// The shared Hugging Face cache (~/.cache/huggingface/hub), where MLX cleanup models live.
/// Other tools (Python's huggingface_hub, mlx-lm) use it too, so a model already there is not downloaded again.
enum HuggingFaceCache {
    static let hub = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cache/huggingface/hub")

    static func folder(_ repoID: String, in hub: URL = hub) -> URL {
        hub.appendingPathComponent("models--" + repoID.replacingOccurrences(of: "/", with: "--"))
    }

    /// True if a snapshot of the repo with weights is in the cache.
    static func hasModel(_ repoID: String, in hub: URL = hub) -> Bool {
        let snapshots = folder(repoID, in: hub).appendingPathComponent("snapshots")
        let fm = FileManager.default
        return ((try? fm.contentsOfDirectory(atPath: snapshots.path)) ?? []).contains { snapshot in
            ((try? fm.contentsOfDirectory(atPath: snapshots.appendingPathComponent(snapshot).path)) ?? [])
                .contains { $0.hasSuffix(".safetensors") }
        }
    }

    /// What to remove to delete a repo: its folder, its lock folder, and the files it links to in the
    /// cache's shared blob store that no other repo links to.
    static func files(of repoID: String, in hub: URL = hub) -> [URL] {
        let repo = folder(repoID, in: hub)
        let others = ((try? FileManager.default.contentsOfDirectory(atPath: hub.path)) ?? [])
            .filter { $0.hasPrefix("models--") && $0 != repo.lastPathComponent }
        let usedElsewhere = others.reduce(into: Set<String>()) { $0.formUnion(linkedFiles(in: hub.appendingPathComponent($1))) }
        let shared = linkedFiles(in: repo).filter { !$0.hasPrefix(repo.resolvingSymlinksInPath().path + "/") && !usedElsewhere.contains($0) }
        return [repo, hub.appendingPathComponent(".locks/" + repo.lastPathComponent)]
            + shared.sorted().map { URL(fileURLWithPath: $0) }
    }

    /// The real paths of the files under a folder, following links.
    private static func linkedFiles(in folder: URL) -> Set<String> {
        guard let items = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { return [] }
        var paths = Set<String>()
        for case let url as URL in items {
            let real = url.resolvingSymlinksInPath()
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: real.path, isDirectory: &isDirectory), !isDirectory.boolValue {
                paths.insert(real.path)
            }
        }
        return paths
    }
}
