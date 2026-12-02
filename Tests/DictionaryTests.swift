import XCTest

final class DictionaryTests: XCTestCase {
    private let entries = [
        DictionaryEntry(term: "Claude Code", heardAs: ["cloud code", "clod code"]),
        DictionaryEntry(term: "Kowalczyk", heardAs: ["cove all chick"]),
        DictionaryEntry(term: "iPhone"),
    ]

    func testReplacesHeardAsVariants() {
        XCTAssertEqual(PersonalDictionary.apply(entries, to: "I use cloud code daily."), "I use Claude Code daily.")
        XCTAssertEqual(PersonalDictionary.apply(entries, to: "My name is Anna cove all chick"), "My name is Anna Kowalczyk")
    }

    func testIgnoresCaseAndExtraSpaces() {
        XCTAssertEqual(PersonalDictionary.apply(entries, to: "Cloud   Code is great"), "Claude Code is great")
    }

    func testFixesCasingOfTheTermItself() {
        XCTAssertEqual(PersonalDictionary.apply(entries, to: "my iphone and IPHONE"), "my iPhone and iPhone")
    }

    func testWholeWordsOnly() {
        let e = [DictionaryEntry(term: "Ramble", heardAs: ["ram"])]
        XCTAssertEqual(PersonalDictionary.apply(e, to: "Program ram rambling"), "Program Ramble rambling")
    }

    func testKeepsAdjacentPunctuation() {
        XCTAssertEqual(PersonalDictionary.apply(entries, to: "(cloud code), then cloud code!"), "(Claude Code), then Claude Code!")
    }

    func testTermWithRegexCharacters() {
        let e = [DictionaryEntry(term: "C++", heardAs: ["c plus plus"]), DictionaryEntry(term: "$HOME", heardAs: ["dollar home"])]
        XCTAssertEqual(PersonalDictionary.apply(e, to: "c plus plus in dollar home"), "C++ in $HOME")
    }

    func testIgnoresEmptyEntries() {
        let e = [DictionaryEntry(term: "  ", heardAs: ["x"]), DictionaryEntry(term: "Ramble", heardAs: [""])]
        XCTAssertEqual(PersonalDictionary.apply(e, to: "x marks the spot"), "x marks the spot")
        XCTAssertNil(PersonalDictionary.cleanupHint([DictionaryEntry(term: "")]))
    }

    func testCleanupHint() {
        XCTAssertEqual(PersonalDictionary.cleanupHint(entries),
                       "The speaker uses these words. Spell them exactly as written here: Claude Code, Kowalczyk, iPhone.")
    }

    func testSaveAndLoad() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "/dictionary.json")
        PersonalDictionary.save(entries, to: url)
        XCTAssertEqual(PersonalDictionary.load(from: url), entries)
    }
}
