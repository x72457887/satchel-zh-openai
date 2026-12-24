import XCTest
@testable import Satchel

final class ActionLogTests: XCTestCase {
    private let sample = """
    2026-12-05T09:00:00Z | run_command | command=ls ~/Documents | file1 / file2
    2026-12-05T09:05:00Z | write_file | path=/tmp/a.txt | Wrote 12 characters
    not a log line
    2026-12-05T09:10:00Z | mail_recent | count=3 | 3 messages | with a bar
    """

    func testNewestEntryComesFirst() {
        let entries = ActionLog.parse(sample)
        XCTAssertEqual(entries.map { $0.action }, ["mail_recent", "write_file", "run_command"])
    }

    func testLinesThatDoNotFitAreSkipped() {
        XCTAssertEqual(ActionLog.parse(sample).count, 3)
    }

    func testResultKeepsAnyExtraBars() {
        XCTAssertEqual(ActionLog.parse(sample).first?.result, "3 messages | with a bar")
    }

    func testTimeIsRead() {
        XCTAssertNotNil(ActionLog.parse(sample).first?.when)
    }

    func testLimitIsRespected() {
        XCTAssertEqual(ActionLog.parse(sample, limit: 2).count, 2)
        XCTAssertTrue(ActionLog.parse(sample, limit: 0).isEmpty)
    }

    func testEmptyTextGivesNothing() {
        XCTAssertTrue(ActionLog.parse("").isEmpty)
    }

    func testMissingFileGivesNothing() {
        XCTAssertTrue(ActionLog.recent(at: URL(fileURLWithPath: "/nonexistent/actions.log")).isEmpty)
    }

    func testOnlyTheEndOfABigFileIsRead() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("actions-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: url) }
        var text = ""
        for index in 0..<5000 { text += "2026-12-05T09:00:00Z | run_command | n=\(index) | ok\n" }
        try text.write(to: url, atomically: true, encoding: .utf8)
        let entries = ActionLog.recent(at: url, limit: 3, maxBytes: 2000)
        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries.first?.details, "n=4999")
    }
}
