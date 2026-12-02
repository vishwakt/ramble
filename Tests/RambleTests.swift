import XCTest

final class KeyGestureTests: XCTestCase {
    func testHoldRecordsUntilRelease() {
        var g = KeyGesture()
        XCTAssertEqual(g.press(at: 0), .start)
        XCTAssertEqual(g.release(at: 1.5), .stop)
        XCTAssertEqual(g.phase, .idle)
    }

    func testSingleQuickTapIsDiscarded() {
        var g = KeyGesture()
        XCTAssertEqual(g.press(at: 0), .start)
        XCTAssertEqual(g.release(at: 0.1), .scheduleTimeout(at: 0.5))
        XCTAssertEqual(g.timeout(at: 0.5), .cancel)
        XCTAssertEqual(g.phase, .idle)
    }

    func testDoubleTapKeepsRecordingUntilNextPress() {
        var g = KeyGesture()
        XCTAssertEqual(g.press(at: 0), .start)
        XCTAssertEqual(g.release(at: 0.1), .scheduleTimeout(at: 0.5))
        XCTAssertEqual(g.press(at: 0.3), .becomeHandsFree)
        XCTAssertEqual(g.release(at: 0.35), .none)
        XCTAssertEqual(g.timeout(at: 0.5), .none, "a stale timer must not cancel hands-free mode")
        XCTAssertEqual(g.press(at: 20), .stop)
        XCTAssertEqual(g.release(at: 20.1), .none, "the stopping press's release is ignored")
        XCTAssertEqual(g.phase, .idle)
        XCTAssertEqual(g.press(at: 30), .start, "ready for the next dictation")
    }

    func testTapsTooFarApartAreTwoSeparateTaps() {
        var g = KeyGesture()
        _ = g.press(at: 0)
        _ = g.release(at: 0.1)
        XCTAssertEqual(g.timeout(at: 0.5), .cancel)
        XCTAssertEqual(g.press(at: 0.8), .start)
    }

    func testEarlyTimeoutIsIgnored() {
        var g = KeyGesture()
        _ = g.press(at: 0)
        _ = g.release(at: 0.1)
        XCTAssertEqual(g.timeout(at: 0.4), .none)
        XCTAssertEqual(g.phase, .awaitingSecondTap(until: 0.5))
    }
}

final class StatsTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 1  // Sunday
        return c
    }()

    private func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

    func testSummary() {
        // 40 words typed take 1 min at 40 wpm; speaking them took 15 s, so 0.75 min saved.
        let s = Stats.summary([DictationRecord(date: Date(), words: 40, spokenWords: 45, seconds: 15)])
        XCTAssertEqual(s.words, 40)
        XCTAssertEqual(s.minutesSaved, 0.75, accuracy: 0.001)
        XCTAssertEqual(s.wordsPerMinute, 180)
    }

    func testTimeSavedNeverNegative() {
        let s = Stats.summary([DictationRecord(date: Date(), words: 2, spokenWords: 2, seconds: 30)])
        XCTAssertEqual(s.minutesSaved, 0)
    }

    func testEmpty() {
        XCTAssertEqual(Stats.summary([]), StatsSummary())
    }

    func testTodayAndThisWeek() {
        let now = date("2026-12-02T15:00:00Z")  // a Wednesday
        let records = [
            DictationRecord(date: date("2026-12-02T09:00:00Z"), words: 10, spokenWords: 10, seconds: 5),  // today
            DictationRecord(date: date("2026-11-30T09:00:00Z"), words: 20, spokenWords: 20, seconds: 10),  // Monday
            DictationRecord(date: date("2026-11-28T09:00:00Z"), words: 99, spokenWords: 99, seconds: 30),  // last week
        ]
        XCTAssertEqual(Stats.today(records, now: now, calendar: calendar).words, 10)
        XCTAssertEqual(Stats.thisWeek(records, now: now, calendar: calendar).words, 30)
    }

    func testWordCount() {
        XCTAssertEqual(Stats.wordCount("Hey Sarah,\nship it  on Monday."), 6)
        XCTAssertEqual(Stats.wordCount(""), 0)
    }

    func testSaveAndLoad() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "/stats.json")
        let records = [DictationRecord(date: date("2026-12-02T09:00:00Z"), words: 3, spokenWords: 4, seconds: 2)]
        Stats.save(records, to: url)
        XCTAssertEqual(Stats.load(from: url), records)
    }
}
