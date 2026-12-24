import XCTest
@testable import Satchel

final class FeatureTests: XCTestCase {
    // MARK: memory import

    func testMemoryImportReadsBulletsHeadingsAndDates() {
        let raw = """
        Here are the things I remember about you:

        ## Identity
        - Your name is Arthur
        - Lives in Twickenham

        **Preferences**
        - Prefers British English
        - 2024-05-01: Likes tea

        Work:
        1. Works as the IT person at a school
        """
        let found = MemoryImport.parse(raw)
        XCTAssertEqual(found.map { $0.text }, ["Your name is Arthur", "Lives in Twickenham", "Prefers British English", "Likes tea", "Works as the IT person at a school"])
        XCTAssertEqual(found.map { $0.category }, ["Identity", "Identity", "Preferences", "Preferences", "Work"])
    }

    func testMemoryImportSkipsDuplicatesAndLeadIns() {
        let found = MemoryImport.parse("Sure! Here you go:\n- Likes cycling to work\n- likes cycling to work\n- ok\n---\n")
        XCTAssertEqual(found.map { $0.text }, ["Likes cycling to work"])
    }

    func testMemoryImportReadsJSON() {
        let raw = #"{"memories":[{"id":"1","content":"Has a dog called Max","created":"2024"},{"id":"2","content":"Teaches maths"}]}"#
        XCTAssertEqual(MemoryImport.parse(raw).map { $0.text }, ["Has a dog called Max", "Teaches maths"])
        XCTAssertEqual(MemoryImport.parse(#"["Plays the guitar", "Lives near the river"]"#).count, 2)
    }

    func testMemoryImportSplitsLongParagraphsAndCapsLength() {
        let paragraph = (1...12).map { "Sentence number \($0) is about the person and keeps going on for a while." }.joined(separator: " ")
        let found = MemoryImport.parse(paragraph)
        XCTAssertGreaterThan(found.count, 1)
        XCTAssertTrue(found.allSatisfy { $0.text.count <= MemoryImport.maxLength })
    }

    func testCategoryGuesses() {
        XCTAssertEqual(MemoryImport.guessCategory("Prefers short answers"), "Preferences")
        XCTAssertEqual(MemoryImport.guessCategory("Her sister is a nurse"), "People")
        XCTAssertEqual(MemoryImport.guessCategory("Is building a booking website"), "Projects")
        XCTAssertEqual(MemoryImport.guessCategory("Something unremarkable"), "General")
        XCTAssertFalse(MemoryImport.promptForOtherAssistant.isEmpty)
    }

    // MARK: chats

    func testExportMarkdownAndFileName() {
        var chat = Conversation(title: "Trip: Paris/Rome?")
        chat.messages = [ChatMessage(role: "user", content: "Where should we go?"), ChatMessage(role: "assistant", content: "Paris first.")]
        let text = ChatExport.markdown(chat)
        XCTAssertTrue(text.hasPrefix("# Trip: Paris/Rome?"))
        XCTAssertTrue(text.contains("**You**\n\nWhere should we go?"))
        XCTAssertTrue(text.contains("**Assistant**\n\nParis first."))
        let name = ChatExport.fileName(for: chat)
        XCTAssertTrue(name.hasSuffix(".md"))
        XCTAssertFalse(name.contains("/") || name.contains(":") || name.contains("?"))
        XCTAssertEqual(ChatExport.fileName(for: Conversation(title: "  ")), "Chat.md")
    }

    func testPinnedChatsComeFirstAndOldFilesStillLoad() throws {
        var old = Conversation(title: "Old")
        old.updated = Date(timeIntervalSince1970: 100)
        old.pinned = true
        var recent = Conversation(title: "Recent")
        recent.updated = Date(timeIntervalSince1970: 900)
        XCTAssertEqual([recent, old].sorted(by: Conversation.sidebarOrder).map { $0.title }, ["Old", "Recent"])

        let json = #"{"id":"6B1F4F3E-5B1B-4D86-9C57-1E5D5B7F2A11","title":"From 1.4","messages":[]}"#
        let decoded = try JSONDecoder().decode(Conversation.self, from: Data(json.utf8))
        XCTAssertFalse(decoded.pinned)
        let round = try JSONDecoder().decode(Conversation.self, from: JSONEncoder().encode(old))
        XCTAssertTrue(round.pinned)
    }

    // MARK: instructions and shortcuts

    @MainActor
    func testReplyStyleAndSlashShortcuts() {
        XCTAssertNil(AppModel.replyStyleInstruction("Balanced"))
        XCTAssertTrue(AppModel.replyStyleInstruction("Short")?.contains("short") == true)
        XCTAssertTrue(AppModel.replyStyleInstruction("Detailed")?.contains("thorough") == true)
        XCTAssertNotNil(SlashShortcuts.expand("/recap"))
        XCTAssertNotNil(SlashShortcuts.expand("  /Shorter \n"))
        XCTAssertNil(SlashShortcuts.expand("/recap please"))
        XCTAssertNil(SlashShortcuts.expand("what is a recap"))
    }
}
