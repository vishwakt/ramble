import XCTest

final class TextTidyTests: XCTestCase {
    func testRemovesSpaceBeforePunctuation() {
        XCTAssertEqual(TextTidy.apply("What is the capital of France ? I need it ."), "What is the capital of France? I need it.")
    }

    func testDropsLeadingZeroOnTimes() {
        XCTAssertEqual(TextTidy.apply("Let's meet at 03:30 p.m. or 10:05."), "Let's meet at 3:30 p.m. or 10:05.")
    }

    func testDropsPauseCommaBeforeEndPunctuation() {
        XCTAssertEqual(TextTidy.apply("Capital of France, ?\n\nThanks."), "Capital of France?\n\nThanks.")
        XCTAssertEqual(TextTidy.apply("Wait; ! Done, ."), "Wait! Done.")
        XCTAssertEqual(TextTidy.apply("France?  \n\nThanks."), "France?\n\nThanks.")
        XCTAssertEqual(TextTidy.apply("France, ?. New paragraph."), "France? New paragraph.")
    }

    func testPercentSign() {
        XCTAssertEqual(TextTidy.apply("Prices drop 25 percent, or 3.5 Percent."), "Prices drop 25%, or 3.5%.")
        XCTAssertEqual(TextTidy.apply("A big percentage of people"), "A big percentage of people")
    }

    func testDropsQuotesAroundWholeOutput() {
        let input = "remind me to call the dentist"
        XCTAssertEqual(TextTidy.unquote("\"remind me to call the dentist\"", input: input), input)
        XCTAssertEqual(TextTidy.unquote("\u{201C}Remind me.\u{201D}", input: input), "Remind me.")
        // Kept: the speaker quoted it, or the quotes are not around the whole text.
        XCTAssertEqual(TextTidy.unquote("\"Hi,\" she said.", input: "quote hi she said"), "\"Hi,\" she said.")
        XCTAssertEqual(TextTidy.unquote("\"Yes\" and \"no\"", input: "yes and no"), "\"Yes\" and \"no\"")
        XCTAssertEqual(TextTidy.unquote("\"Stop.\"", input: "\"stop\""), "\"Stop.\"")
    }

    func testLeavesOtherTextAlone() {
        for s in ["Use .NET and 3.5 GB.", "Ratio 1:10, room 101.", "Version 2.04:30 build", "Price: $99!"] {
            XCTAssertEqual(TextTidy.apply(s), s)
        }
    }
}
