import Foundation

/// A word or phrase the user wants spelled their way, plus what Ramble tends to type instead.
struct DictionaryEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var term: String  // e.g. "Claude Code"
    var heardAs: [String] = []  // e.g. ["cloud code"]

    var isValid: Bool { !term.trimmingCharacters(in: .whitespaces).isEmpty }
}

enum PersonalDictionary {
    /// Replaces each "heard as" variant, and the term in the wrong case, with the term exactly as written.
    /// Matches whole words only, ignoring case. Longer variants win over shorter ones.
    static func apply(_ entries: [DictionaryEntry], to text: String) -> String {
        let pairs = entries.filter(\.isValid).flatMap { entry in
            ([entry.term] + entry.heardAs).map { (variant: $0.trimmingCharacters(in: .whitespaces), term: entry.term) }
        }
        .filter { !$0.variant.isEmpty }
        .sorted { $0.variant.count > $1.variant.count }

        var result = text
        for (variant, term) in pairs {
            // Any run of spaces in the variant matches any run of whitespace in the text.
            let words = variant.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
            let pattern = "(?<![\\p{L}\\p{N}])" + words.joined(separator: "\\s+") + "(?![\\p{L}\\p{N}])"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            result = regex.stringByReplacingMatches(
                in: result, range: NSRange(result.startIndex..., in: result),
                withTemplate: NSRegularExpression.escapedTemplate(for: term))
        }
        return result
    }

    /// Extra instruction for the cleanup model, or nil when the dictionary is empty.
    static func cleanupHint(_ entries: [DictionaryEntry]) -> String? {
        let terms = entries.filter(\.isValid).map(\.term)
        guard !terms.isEmpty else { return nil }
        return "The speaker uses these words. Spell them exactly as written here: " + terms.joined(separator: ", ") + "."
    }

    // MARK: Storage

    static var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ramble/dictionary.json")
    }

    static func load(from url: URL = fileURL) -> [DictionaryEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([DictionaryEntry].self, from: data)) ?? []
    }

    static func save(_ entries: [DictionaryEntry], to url: URL = fileURL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(entries).write(to: url, options: .atomic)
    }
}
