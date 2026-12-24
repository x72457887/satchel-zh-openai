import XCTest
@testable import Satchel

final class ContextBudgetTests: XCTestCase {
    func testEverythingFitsWhenThereIsRoom() {
        let plan = ContextBudget.plan(systemTokens: 1000, messageTokens: [500, 500, 500, 500], contextTokens: 4096)
        XCTAssertEqual(plan.keepFrom, 0)
        XCTAssertNil(plan.newestLimit)
    }

    func testOldestMessagesAreDroppedFirst() {
        let plan = ContextBudget.plan(systemTokens: 1000, messageTokens: [500, 500, 500, 500], contextTokens: 2048)
        XCTAssertEqual(plan.keepFrom, 3, "only the newest message fits")
        XCTAssertNil(plan.newestLimit)
    }

    func testTheNewestMessageIsAlwaysKept() {
        let plan = ContextBudget.plan(systemTokens: 1000, messageTokens: [100, 10_000], contextTokens: 4096)
        XCTAssertEqual(plan.keepFrom, 1)
        XCTAssertNotNil(plan.newestLimit)
        XCTAssertGreaterThanOrEqual(plan.newestLimit ?? 0, 512)
    }

    func testNoMessagesIsFine() {
        let plan = ContextBudget.plan(systemTokens: 100, messageTokens: [], contextTokens: 4096)
        XCTAssertEqual(plan.keepFrom, 0)
    }

    func testShortenKeepsTheStartAndTheEnd() {
        let text = "START" + String(repeating: "x", count: 20_000) + "END"
        let short = ContextBudget.shorten(text, toTokens: 500)
        XCTAssertTrue(short.hasPrefix("START"))
        XCTAssertTrue(short.hasSuffix("END"))
        XCTAssertTrue(short.contains("left out"))
        XCTAssertLessThanOrEqual(ContextBudget.estimateTokens(short), 520)
    }

    func testShortenLeavesShortTextAlone() {
        XCTAssertEqual(ContextBudget.shorten("hello", toTokens: 500), "hello")
    }

    func testShortenCopesWithChineseText() {
        let text = String(repeating: "你好世界", count: 3000)
        let short = ContextBudget.shorten(text, toTokens: 500)
        XCTAssertLessThanOrEqual(ContextBudget.estimateTokens(short), 520)
    }
}

final class MemoryRankingTests: XCTestCase {
    private func item(_ text: String, _ importance: Int = 2) -> (text: String, importance: Int, updated: Date) {
        (text: text, importance: importance, updated: Date())
    }

    func testWordFormsShareAStem() {
        XCTAssertEqual(MemoryRanking.stems("live lives lived living").count, 1)
        XCTAssertTrue(MemoryRanking.stems("I like dogs").contains(MemoryRanking.stems("dog").first!))
    }

    func testChineseIsSplitIntoCharacters() {
        XCTAssertTrue(MemoryRanking.stems("我喜欢喝茶").contains("茶"))
    }

    func testRelatedMemoryIsSpottedInTheSameCategory() {
        let existing = [(text: "Lives in London", category: "Identity"), (text: "Likes tea", category: "Preferences")]
        XCTAssertEqual(MemoryRanking.relatedMemory(to: "Lives in Paris", category: "Identity", among: existing), "Lives in London")
        XCTAssertNil(MemoryRanking.relatedMemory(to: "Lives in Paris", category: "Work", among: existing))
    }

    func testExactDuplicatesAreNotReportedAsRelated() {
        let existing = [(text: "Lives in London", category: "Identity")]
        XCTAssertNil(MemoryRanking.relatedMemory(to: "Lives in London", category: "Identity", among: existing))
    }

    func testASmallCollectionIsSentWhole() {
        let items = (0..<5).map { item("Fact number \($0)") }
        XCTAssertEqual(MemoryRanking.select(items, query: "hello").count, 5)
    }

    func testALargeCollectionSendsImportantAndRelevantMemoriesOnly() {
        var items = [item("The user lives in Twickenham", 3), item("Dog is called Max")]
        items += (0..<20).map { item("Unrelated thing about topic \($0)") }
        let chosen = MemoryRanking.select(items, query: "what is my dog doing").map { items[$0].text }
        XCTAssertTrue(chosen.contains("The user lives in Twickenham"))
        XCTAssertTrue(chosen.contains("Dog is called Max"))
        XCTAssertFalse(chosen.contains { $0.hasPrefix("Unrelated") })
    }

    func testABroadQuestionSendsMore() {
        let items = (0..<20).map { item("Unrelated thing about topic \($0)") }
        XCTAssertEqual(MemoryRanking.select(items, query: "what do you know about me").count, 20)
    }

    func testTheMemoryBlockStaysWithinItsSizeLimit() {
        let long = String(repeating: "word ", count: 60)
        let items = (0..<40).map { item(long + "\($0)", 3) }
        let chosen = MemoryRanking.select(items, query: "anything")
        XCTAssertGreaterThan(chosen.count, 0)
        XCTAssertLessThanOrEqual(chosen.reduce(0) { $0 + ContextBudget.estimateTokens(items[$1].text) }, 700)
    }
}

final class DictationTextTests: XCTestCase {
    func testAGrowingPhraseIsNeverANewPhrase() {
        var previous: String? = nil
        for text in ["Hello", "Hello this", "Hello this is", "Hello this is a normal", "Hello this is a normal sentence"] {
            XCTAssertFalse(DictationText.startedNewPhrase(previous: previous, current: text), text)
            previous = text
        }
    }

    func testACorrectedStartIsNotANewPhrase() {
        XCTAssertFalse(DictationText.startedNewPhrase(previous: "hello this is a test", current: "Hello this is a test of it"))
        XCTAssertFalse(DictationText.startedNewPhrase(previous: "Hi", current: "Hello there"))
    }

    func testAShortDifferentTextAfterALongOneIsANewPhrase() {
        XCTAssertTrue(DictationText.startedNewPhrase(previous: "this is a normal sentence I am saying", current: "New"))
        XCTAssertTrue(DictationText.startedNewPhrase(previous: "this is a normal sentence I am saying", current: "New word"))
    }

    func testTheFirstResultIsNotANewPhrase() {
        XCTAssertFalse(DictationText.startedNewPhrase(previous: nil, current: "Hello"))
    }

    func testPunctuationAndCaseAreIgnored() {
        XCTAssertFalse(DictationText.startedNewPhrase(previous: "Hello, this is a test", current: "hello"))
    }
}
