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

    func testSpotsAnswersInsteadOfCleanups() {
        // Answers seen from Qwen2.5 1.5B.
        XCTAssertTrue(TextTidy.isRewrite("Key takeaways are not provided in the transcript.", of: "What are the key takeaways"))
        XCTAssertTrue(TextTidy.isRewrite("Sure, here's a summary of the last three emails: 1. Email 1: the launch moved",
                                         of: "summarize the last three emails"))
        XCTAssertTrue(TextTidy.isRewrite("Paris.", of: "what is the capital of France"))
        XCTAssertTrue(TextTidy.isRewrite(
            "What's the best way to pitch yourself and also give them enough information that they would be open to writing me a recommendation letter?",
            of: "What's the best way to pitch myself and also give them enough information that they would be open to writing me a recommendation letter?"))
        XCTAssertTrue(TextTidy.isRewrite("You're going to the store.", of: "I am going to the store"))
        // Real cleanups.
        XCTAssertFalse(TextTidy.isRewrite("What are the key takeaways?", of: "What are the key takeaways"))
        XCTAssertFalse(TextTidy.isRewrite("I think we should ship on Monday.",
                                          of: "um I think we should uh ship on Friday no actually Monday"))
        XCTAssertFalse(TextTidy.isRewrite("So yeah, okay.", of: "um uh so yeah um okay"))
        XCTAssertFalse(TextTidy.isRewrite("The budget is $1,200 for the front end/back end work. Thanks",
                                          of: "the budget is twelve hundred dollars for the front end slash back end work thanks"))
        XCTAssertFalse(TextTidy.isRewrite("Let\u{2019}s meet today.", of: "let's meet today"))
        XCTAssertFalse(TextTidy.isRewrite("", of: "um uh you know"))  // all fillers
        XCTAssertFalse(TextTidy.isRewrite("Can you help me write my resume?", of: "can you help me write my resume"))
        XCTAssertFalse(TextTidy.isRewrite("I think we should go.", of: "I I think um we should go"))  // repeated word dropped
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
