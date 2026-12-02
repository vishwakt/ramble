import Foundation

/// One dictation, as counts only. Ramble never stores what you said.
struct DictationRecord: Codable, Equatable {
    let date: Date
    let words: Int  // words pasted
    let spokenWords: Int  // words heard, including fillers
    let seconds: Double  // length of the recording
}

struct StatsSummary: Equatable {
    var words = 0
    var minutesSaved = 0.0
    var wordsPerMinute = 0
}

enum Stats {
    /// Average typing speed used to estimate time saved.
    static let typingWPM = 40.0

    static func summary(_ records: [DictationRecord]) -> StatsSummary {
        let words = records.reduce(0) { $0 + $1.words }
        let spoken = records.reduce(0) { $0 + $1.spokenWords }
        let seconds = records.reduce(0) { $0 + $1.seconds }
        let typingMinutes = Double(words) / typingWPM
        return StatsSummary(
            words: words,
            minutesSaved: max(0, typingMinutes - seconds / 60),
            wordsPerMinute: seconds > 0 ? Int((Double(spoken) / (seconds / 60)).rounded()) : 0)
    }

    static func today(_ records: [DictationRecord], now: Date = Date(), calendar: Calendar = .current) -> StatsSummary {
        summary(records.filter { calendar.isDate($0.date, inSameDayAs: now) })
    }

    static func thisWeek(_ records: [DictationRecord], now: Date = Date(), calendar: Calendar = .current) -> StatsSummary {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return StatsSummary() }
        return summary(records.filter { week.contains($0.date) })
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    // MARK: Storage

    static var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ramble/stats.json")
    }

    static func load(from url: URL = fileURL) -> [DictationRecord] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([DictationRecord].self, from: data)) ?? []
    }

    static func save(_ records: [DictationRecord], to url: URL = fileURL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(records).write(to: url, options: .atomic)
    }
}
