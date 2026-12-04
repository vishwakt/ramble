import XCTest

final class HubCacheTests: XCTestCase {
    private var hub: URL!

    override func setUpWithError() throws {
        hub = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: hub, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: hub)
    }

    /// Lays out a repo the way the cache does: snapshot links into the repo's blobs, large blobs linked on
    /// into the shared store.
    private func makeRepo(_ id: String, small: String, sharedBlobs: [String]) throws {
        let repo = HuggingFaceCache.folder(id, in: hub)
        let fm = FileManager.default
        try fm.createDirectory(at: repo.appendingPathComponent("blobs"), withIntermediateDirectories: true)
        try fm.createDirectory(at: repo.appendingPathComponent("snapshots/abc"), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: repo.appendingPathComponent("blobs/\(small)"))
        try fm.createSymbolicLink(atPath: repo.appendingPathComponent("snapshots/abc/config.json").path,
                                 withDestinationPath: "../../blobs/\(small)")
        for (i, blob) in sharedBlobs.enumerated() {
            let store = hub.appendingPathComponent("blobs/\(blob.prefix(2))")
            try fm.createDirectory(at: store, withIntermediateDirectories: true)
            if !fm.fileExists(atPath: store.appendingPathComponent(blob).path) {
                try Data("weights".utf8).write(to: store.appendingPathComponent(blob))
            }
            try fm.createSymbolicLink(atPath: repo.appendingPathComponent("blobs/w\(i)").path,
                                     withDestinationPath: "../../blobs/\(blob.prefix(2))/\(blob)")
            try fm.createSymbolicLink(atPath: repo.appendingPathComponent("snapshots/abc/model\(i).safetensors").path,
                                     withDestinationPath: "../../blobs/w\(i)")
        }
    }

    func testFindsModelWithWeights() throws {
        try makeRepo("org/a", small: "s1", sharedBlobs: ["aa11"])
        XCTAssertTrue(HuggingFaceCache.hasModel("org/a", in: hub))
        XCTAssertFalse(HuggingFaceCache.hasModel("org/b", in: hub))
    }

    func testDeletesOnlyBlobsNoOtherRepoUses() throws {
        try makeRepo("org/a", small: "s1", sharedBlobs: ["aa11", "cc33"])
        try makeRepo("org/b", small: "s2", sharedBlobs: ["bb22", "cc33"])
        let files = HuggingFaceCache.files(of: "org/a", in: hub).map { $0.resolvingSymlinksInPath().path }
        let resolvedHub = hub.resolvingSymlinksInPath().path
        XCTAssertTrue(files.contains(resolvedHub + "/models--org--a"))
        XCTAssertTrue(files.contains(resolvedHub + "/blobs/aa/aa11"))
        XCTAssertFalse(files.contains(resolvedHub + "/blobs/cc/cc33"), "org/b still uses it")
        XCTAssertFalse(files.contains { $0.contains("bb22") || $0.contains("models--org--b") })
        XCTAssertFalse(files.contains { $0.contains("models--org--a/") }, "the repo folder covers its own files")
    }
}
