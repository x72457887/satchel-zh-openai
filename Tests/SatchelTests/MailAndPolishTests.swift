import XCTest
@testable import Satchel

final class MailAndPolishTests: XCTestCase {
    // MARK: reading the server's replies

    func testTaggedReplyIsFoundAndSkipsLiteralText() {
        // The message text itself contains a line that looks like a tag; it must be skipped.
        let body = "S3 OK fake\r\nmore"
        let reply = "* 1 FETCH (UID 7 BODY[] {\(body.utf8.count)}\r\n\(body))\r\nS3 OK Fetch completed\r\n"
        let scan = IMAPWire.scan(Data(reply.utf8), tag: "S3")
        XCTAssertTrue(scan.done)
        XCTAssertTrue(scan.ok)
        XCTAssertEqual(scan.end, reply.utf8.count)
    }

    func testIncompleteReplyIsNotDone() {
        XCTAssertFalse(IMAPWire.scan(Data("* 1 FETCH (BODY[] {20}\r\nshort".utf8), tag: "S1").done)
        XCTAssertFalse(IMAPWire.scan(Data("* SEARCH 1 2\r\n".utf8), tag: "S1").done)
    }

    func testRefusedLoginIsNotOk() {
        let scan = IMAPWire.scan(Data("S1 NO [AUTHENTICATIONFAILED] Invalid credentials\r\n".utf8), tag: "S1")
        XCTAssertTrue(scan.done)
        XCTAssertFalse(scan.ok)
    }

    func testFirstLiteralAndSearchResults() {
        let reply = "* 4 FETCH (UID 9 BODY[HEADER.FIELDS (FROM)] {13}\r\nFrom: a@b.com)\r\nS2 OK done\r\n"
        XCTAssertEqual(IMAPWire.firstLiteral(in: Data(reply.utf8)).map { String(decoding: $0, as: UTF8.self) }, "From: a@b.com")
        XCTAssertEqual(IMAPWire.searchResults(in: Data("* SEARCH 3 8 21\r\nS1 OK done\r\n".utf8)), [3, 8, 21])
        XCTAssertEqual(IMAPWire.searchResults(in: Data("* SEARCH\r\nS1 OK done\r\n".utf8)), [])
        XCTAssertEqual(IMAPWire.existsCount(in: Data("* 42 EXISTS\r\n* 0 RECENT\r\n".utf8)), 42)
    }

    func testQuotingStopsInjection() {
        XCTAssertEqual(IMAPWire.quote("pass\"word\\"), "\"pass\\\"word\\\\\"")
        XCTAssertEqual(IMAPWire.quote("a\r\nS9 DELETE x"), "\"aS9 DELETE x\"")
    }

    // MARK: email text

    func testSubjectsAreDecoded() {
        XCTAssertEqual(MailText.decodeHeader("=?UTF-8?B?SGVsbG8gd29ybGQ=?="), "Hello world")
        XCTAssertEqual(MailText.decodeHeader("=?UTF-8?Q?Caf=C3=A9_menu?="), "Café menu")
        XCTAssertEqual(MailText.decodeHeader("Plain subject"), "Plain subject")
        XCTAssertEqual(MailText.decodeHeader("=?UTF-8?B?SGVsbG8g?= =?UTF-8?B?d29ybGQ=?="), "Hello world")
    }

    func testPlainEmailIsRead() {
        let raw = "From: a@b.com\r\nSubject: Hi\r\nContent-Type: text/plain; charset=utf-8\r\n\r\nSee you at 5.\r\n"
        XCTAssertEqual(MailText.readableText(from: Data(raw.utf8)), "See you at 5.")
    }

    func testPlainPartIsPreferredAndAttachmentsAreNamed() {
        let raw = """
        Content-Type: multipart/mixed; boundary="OUTER"

        --OUTER
        Content-Type: multipart/alternative; boundary="INNER"

        --INNER
        Content-Type: text/plain; charset=utf-8
        Content-Transfer-Encoding: quoted-printable

        Caf=C3=A9 at noon
        --INNER
        Content-Type: text/html; charset=utf-8

        <p>HTML version</p>
        --INNER--
        --OUTER
        Content-Type: application/pdf; name="invoice.pdf"
        Content-Disposition: attachment; filename="invoice.pdf"
        Content-Transfer-Encoding: base64

        JVBERi0x
        --OUTER--
        """
        let text = MailText.readableText(from: Data(raw.utf8))
        XCTAssertTrue(text.contains("Café at noon"))
        XCTAssertFalse(text.contains("HTML version"))
        XCTAssertTrue(text.contains("invoice.pdf"))
    }

    func testWebPageEmailBecomesText() {
        let raw = "Content-Type: text/html\r\n\r\n<html><style>p{color:red}</style><script>evil()</script><p>Hello &amp; welcome</p><p>Second</p></html>"
        let text = MailText.readableText(from: Data(raw.utf8))
        XCTAssertTrue(text.contains("Hello & welcome"))
        XCTAssertTrue(text.contains("Second"))
        XCTAssertFalse(text.contains("evil"))
        XCTAssertFalse(text.contains("<"))
    }

    func testBase64BodyWithCutOffEndStillReads() {
        let raw = "Content-Type: text/plain\r\nContent-Transfer-Encoding: base64\r\n\r\nSGVsbG8gdGhlcmUgZnJpZW5k\r\nSGVsb"
        XCTAssertTrue(MailText.readableText(from: Data(raw.utf8)).hasPrefix("Hello there friend"))
    }

    // MARK: providers

    func testProviderIsGuessedFromTheAddress() {
        XCTAssertEqual(MailProvider.guess(from: "me@icloud.com"), .icloud)
        XCTAssertEqual(MailProvider.guess(from: "me@gmail.com"), .gmail)
        XCTAssertEqual(MailProvider.guess(from: "me@yahoo.co.uk"), .yahoo)
        XCTAssertEqual(MailProvider.guess(from: "me@school.org"), .other)
        XCTAssertEqual(MailProvider.icloud.host, "imap.mail.me.com")
        XCTAssertEqual(MailProvider.gmail.host, "imap.gmail.com")
        for provider in MailProvider.allCases { XCTAssertFalse(provider.steps.isEmpty) }
    }

    func testMailDraftRefusesBadAddresses() async {
        let result = await MainActor.run { MailBox.draft(to: "not an address", subject: "x", body: "y") }
        XCTAssertTrue(result.hasPrefix("ERROR"))
    }

    // MARK: what's new, titles and search

    func testReleaseNotesAreShownWithoutRawMarkdown() {
        let blocks = ReleaseNotesParser.blocks("## 1.3.0\n\n### Added\n- **Connections** for `GitHub`\n* Another\nPlain line")
        XCTAssertEqual(blocks.map(\.kind), [.heading, .heading, .bullet, .bullet, .text])
        XCTAssertEqual(blocks[0].text, "1.3.0")
        XCTAssertEqual(String(ReleaseNotesParser.inline("**Connections** for `GitHub`").characters), "Connections for GitHub")
    }

    @MainActor
    func testAutomaticTitles() {
        XCTAssertEqual(AppModel.automaticTitle(from: "/summarize https://example.com"), "Summary: https://example.com")
        XCTAssertEqual(AppModel.automaticTitle(from: "/image a red boat"), "Picture: a red boat")
        XCTAssertEqual(AppModel.automaticTitle(from: String(repeating: "a", count: 100)).count, 42)
    }

    func testPlainCodingRequestsDoNotSearchTheWeb() {
        XCTAssertTrue(WebSearch.isPlainCodingTask("Write a Python function that checks for a palindrome"))
        XCTAssertFalse(WebSearch.isPlainCodingTask("What is the latest version of Python?"))
        XCTAssertFalse(WebSearch.isPlainCodingTask("Who won the match yesterday?"))
    }
}
