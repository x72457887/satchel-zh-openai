import XCTest
@testable import Satchel

final class SummaryIntentTests: XCTestCase {
    func testSlashCommandGivesTheTopic() {
        XCTAssertEqual(SummaryIntent.target(in: "/summarize solar panels in the UK"), "solar panels in the UK")
        XCTAssertEqual(SummaryIntent.target(in: "/summary https://example.com/a"), "https://example.com/a")
        XCTAssertEqual(SummaryIntent.target(in: "/tldr the 2024 budget"), "the 2024 budget")
    }

    func testBritishSpellingWorks() {
        XCTAssertEqual(SummaryIntent.target(in: "/summarise battery recycling"), "battery recycling")
    }

    func testPlainWordingNeedsALink() {
        XCTAssertNotNil(SummaryIntent.target(in: "Summarise https://example.com/news please"))
        XCTAssertNotNil(SummaryIntent.target(in: "can you tldr https://example.com/post"))
        XCTAssertNil(SummaryIntent.target(in: "summarise my notes from yesterday"))
    }

    func testOrdinaryMessagesAreNotSummaries() {
        XCTAssertNil(SummaryIntent.target(in: "what is a summary of a book?"))
        XCTAssertNil(SummaryIntent.target(in: "hello"))
        XCTAssertNil(SummaryIntent.target(in: "/summarize"))
    }

    func testInstructionAsksForSourcesAndNoGuessing() {
        XCTAssertTrue(SummaryIntent.instruction.contains("Cite sources"))
        XCTAssertTrue(SummaryIntent.instruction.contains("instead of guessing"))
    }
}
