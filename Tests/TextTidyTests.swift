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

    func testLeavesOtherTextAlone() {
        for s in ["Use .NET and 3.5 GB.", "Ratio 1:10, room 101.", "Version 2.04:30 build", "Price: $99!"] {
            XCTAssertEqual(TextTidy.apply(s), s)
        }
    }
}
