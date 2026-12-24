import XCTest
@testable import Satchel

final class ShareTests: XCTestCase {
    // MARK: Markdown to HTML

    func testMarkdownNeverLetsMarkupThrough() {
        let html = MarkdownHTML.render("Hello <script>alert(1)</script> & <img src=x onerror=alert(2)>")
        XCTAssertFalse(html.contains("<script"))
        XCTAssertFalse(html.contains("<img"))
        XCTAssertTrue(html.contains("&lt;script&gt;"))
        XCTAssertTrue(html.contains("&amp;"))
        XCTAssertEqual(MarkdownHTML.escape("a\"b'c"), "a&quot;b&#39;c")
    }

    func testOnlyWebLinksAreClickable() {
        let good = MarkdownHTML.render("See [the site](https://example.com/a?b=1) now")
        XCTAssertTrue(good.contains("<a href=\"https://example.com/a?b=1\""))
        let bad = MarkdownHTML.render("Click [here](javascript:alert(1)) or [there](data:text/html,hi)")
        XCTAssertFalse(bad.contains("<a "))
        XCTAssertFalse(bad.contains("href"))
    }

    func testMarkdownBlocks() {
        let html = MarkdownHTML.render("""
        # Title

        - one
        - two with `code <b>`

        1. first
        2. second

        > quoted

        ```swift
        let x = 1 < 2
        ```

        This is **bold** and *slanted*.
        """)
        XCTAssertTrue(html.contains("<h3>Title</h3>"))
        XCTAssertTrue(html.contains("<ul>"))
        XCTAssertTrue(html.contains("<li>two with <code>code &lt;b&gt;</code></li>"))
        XCTAssertTrue(html.contains("<ol>"))
        XCTAssertTrue(html.contains("<blockquote>quoted</blockquote>"))
        XCTAssertTrue(html.contains("<pre><code>let x = 1 &lt; 2</code></pre>"))
        XCTAssertTrue(html.contains("<strong>bold</strong>"))
        XCTAssertTrue(html.contains("<em>slanted</em>"))
    }

    func testUnclosedCodeFenceStillRenders() {
        let html = MarkdownHTML.render("```\nprint(1)")
        XCTAssertTrue(html.contains("<pre><code>print(1)</code></pre>"))
    }

    // MARK: Sharing

    private func sampleChat() -> Conversation {
        var chat = Conversation(title: "Trip <plan> & notes")
        chat.messages = [
            ChatMessage(role: "user", content: "Where should we go? <script>x</script>"),
            ChatMessage(role: "assistant", content: "Paris first.\n\n- museums\n- food"),
            ChatMessage(role: "user", content: "   ")
        ]
        return chat
    }

    func testLinesKeepOnlyRealTurns() {
        let lines = ChatShare.lines(sampleChat())
        XCTAssertEqual(lines.map { $0.role }, ["u", "a"])
        XCTAssertEqual(lines[1].text, "Paris first.\n\n- museums\n- food")
    }

    func testWebPageHasNoScriptsAndIsLocked() {
        let page = ChatShare.html(sampleChat())
        XCTAssertFalse(page.lowercased().contains("<script"))
        XCTAssertTrue(page.contains("Content-Security-Policy"))
        XCTAssertTrue(page.contains("default-src 'none'"))
        XCTAssertTrue(page.contains("<title>Trip &lt;plan&gt; &amp; notes</title>"))
        XCTAssertTrue(page.contains("<li>museums</li>"))
        XCTAssertFalse(page.contains("Paris first.\n\n- museums"))
    }

    func testShareLinkRoundTrips() throws {
        let chat = sampleChat()
        let link = try XCTUnwrap(ChatShare.link(chat))
        XCTAssertTrue(link.hasPrefix(ChatShare.viewerAddress + "#v1."))
        var text = String(link.dropFirst((ChatShare.viewerAddress + "#v1.").count))
        XCTAssertFalse(text.contains("+") || text.contains("/") || text.contains("="))
        text = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }
        let packed = try XCTUnwrap(Data(base64Encoded: text))
        let unpacked = try (packed as NSData).decompressed(using: .zlib) as Data
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: unpacked) as? [String: Any])
        XCTAssertEqual(object["v"] as? Int, 1)
        XCTAssertEqual(object["t"] as? String, "Trip <plan> & notes")
        let messages = try XCTUnwrap(object["m"] as? [[String]])
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0], ["u", "Where should we go? <script>x</script>"])
        XCTAssertEqual(messages[1][0], "a")
    }

    func testVeryLongChatsGetNoLink() {
        var chat = Conversation(title: "Long")
        var seed = 12345
        var noise = ""
        for _ in 0..<200_000 {
            seed = (seed &* 1103515245 &+ 12345) & 0x7fffffff
            noise.append(Character(UnicodeScalar(UInt8(97 + seed % 26))))
        }
        chat.messages = [ChatMessage(role: "user", content: noise)]
        XCTAssertNil(ChatShare.link(chat))
        XCTAssertFalse(ChatShare.html(chat).isEmpty)
    }

    func testBase64URLHasNoUnsafeCharacters() {
        let data = Data([0xfb, 0xff, 0xfe, 0x01])
        let text = ChatShare.base64URL(data)
        XCTAssertEqual(text, "-__-AQ")
    }

    // MARK: Memory meter

    func testContextUsage() {
        let some = ContextBudget.usage(messageTokens: 1000, summaryTokens: 500, contextTokens: 8000)
        XCTAssertEqual(some.used, 3000)
        XCTAssertEqual(some.fraction, 0.375, accuracy: 0.0001)
        let over = ContextBudget.usage(messageTokens: 50_000, summaryTokens: 0, contextTokens: 8000)
        XCTAssertEqual(over.fraction, 1.0)
        let empty = ContextBudget.usage(messageTokens: -5, summaryTokens: -5, overheadTokens: 0, contextTokens: 0)
        XCTAssertEqual(empty.used, 0)
        XCTAssertEqual(empty.fraction, 0)
    }
}
