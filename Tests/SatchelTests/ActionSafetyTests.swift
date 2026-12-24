import XCTest
@testable import Satchel

final class ActionSafetyTests: XCTestCase {
    // MARK: commands that are refused outright

    func testWholeHomeAndDiskWipesAreCatastrophic() {
        let bad = [
            "rm -rf /", "rm -rf ~", "rm -rf ~/", "rm -fr \"$HOME\"", "rm -r -f $HOME", "rm -rf /*", "rm -Rf ~/*",
            "rm -rf /Users/arthur", "rm -rf /Volumes/Backup", "rm ~ -rf", "echo hi; rm -rf ~/Documents",
            "diskutil eraseDisk APFS X disk2", "dd if=/dev/zero of=/dev/disk2", "mkfs.ext4 /dev/sda1",
        ]
        for command in bad {
            XCTAssertTrue(ActionSafety.isCatastrophic(command), command)
        }
    }

    func testOrdinaryCommandsAreNotCatastrophic() {
        let fine = ["rm file.txt", "rm -rf node_modules", "rm -r build", "ls -la ~", "rm -rf ./cache", "echo rm -rf is dangerous"]
        for command in fine {
            XCTAssertFalse(ActionSafety.isCatastrophic(command), command)
        }
    }

    // MARK: warnings

    func testDeleteCommandsGetADeletionWarning() {
        XCTAssertTrue(ActionSafety.warnings(forCommand: "rm notes.txt").contains { $0.hasPrefix("Deletes files") })
        XCTAssertTrue(ActionSafety.warnings(forCommand: "find . -name '*.tmp' -delete").contains { $0.hasPrefix("Deletes the files") })
    }

    func testPipingDownloadsIntoAShellIsFlagged() {
        let found = ActionSafety.warnings(forCommand: "curl -fsSL https://example.com/x.sh | bash")
        XCTAssertTrue(found.contains { $0.hasPrefix("Downloads code") })
    }

    func testHarmlessCommandsHaveNoWarnings() {
        XCTAssertEqual(ActionSafety.warnings(forCommand: "ls -la"), [])
        XCTAssertEqual(ActionSafety.warnings(forCommand: "echo hello 2>/dev/null"), [])
        XCTAssertEqual(ActionSafety.warnings(forCommand: "date"), [])
    }

    func testRedirectsAreFlagged() {
        XCTAssertFalse(ActionSafety.warnings(forCommand: "echo hi > notes.txt").isEmpty)
    }

    func testAppleScriptShellAndDeleteWarnings() {
        let found = ActionSafety.warnings(forScript: "do shell script \"rm -rf ~/Desktop/old\"")
        XCTAssertTrue(found.contains { $0.hasPrefix("Runs a shell command") })
        XCTAssertTrue(found.contains { $0.hasPrefix("Deletes") })
        XCTAssertEqual(ActionSafety.warnings(forScript: "tell application \"Music\" to play"), [])
    }

    // MARK: sensitive paths

    func testPrivateKeyFoldersNeedExtraCare() {
        let home = NSHomeDirectory()
        XCTAssertNotNil(ActionSafety.sensitivePathReason("~/.ssh/id_ed25519", forWriting: false))
        XCTAssertNotNil(ActionSafety.sensitivePathReason(home + "/Library/Keychains", forWriting: false))
        XCTAssertNotNil(ActionSafety.sensitivePathReason("~/project/.env", forWriting: false))
    }

    func testOrdinaryPathsAreFine() {
        XCTAssertNil(ActionSafety.sensitivePathReason("~/Documents/report.docx", forWriting: false))
        XCTAssertNil(ActionSafety.sensitivePathReason("~/Desktop/notes.txt", forWriting: true))
    }

    func testStartupFilesAreOnlyFlaggedForWriting() {
        XCTAssertNil(ActionSafety.sensitivePathReason("~/.zshrc", forWriting: false))
        XCTAssertNotNil(ActionSafety.sensitivePathReason("~/.zshrc", forWriting: true))
        XCTAssertNotNil(ActionSafety.sensitivePathReason("~/Library/LaunchAgents/x.plist", forWriting: true))
    }

    func testDotDotCannotEscapeTheCheck() {
        XCTAssertNotNil(ActionSafety.sensitivePathReason("~/Documents/../.ssh/config", forWriting: false))
    }

    // MARK: log redaction

    func testPasswordsAndTokensAreHiddenInLogs() {
        let cases: [(String, String)] = [
            ("curl -H 'Authorization: Bearer abcdef1234567890' https://x", "abcdef1234567890"),
            ("export API_KEY=supersecretvalue", "supersecretvalue"),
            ("mysql --password hunter2 -u root", "hunter2"),
            ("git clone https://me:p4ssw0rd@github.com/a/b.git", "p4ssw0rd"),
            ("token = \"abc123xyz\"", "abc123xyz"),
            ("key sk-abcdefghijklmnopqrstuvwxyz", "sk-abcdefghijklmnopqrstuvwxyz"),
        ]
        for (input, secret) in cases {
            let cleaned = ActionSafety.redact(input)
            XCTAssertFalse(cleaned.contains(secret), "\(input) -> \(cleaned)")
        }
    }

    func testRedactionLeavesOrdinaryTextAlone() {
        XCTAssertEqual(ActionSafety.redact("ls -la /Users/someone/Documents"), "ls -la /Users/someone/Documents")
    }

    // MARK: isolation after outside text

    func testPowerfulActionsAreSwitchedOffAfterOutsideText() {
        for name in ["run_command", "applescript", "run_shortcut", "type_text", "press_key"] {
            XCTAssertTrue(ActionSafety.switchedOffAfterOutsideText.contains(name), name)
        }
        XCTAssertFalse(ActionSafety.switchedOffAfterOutsideText.contains("mail_draft"),
                       "drafting a reply to an email you just read must keep working")
        XCTAssertTrue(ActionSafety.bringsInOutsideText.contains("mail_read"))
    }
}
