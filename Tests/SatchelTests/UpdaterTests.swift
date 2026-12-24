import XCTest
@testable import Satchel

final class AppVersionTests: XCTestCase {
    func testNewerAndOlderVersionsAreOrderedByNumber() {
        XCTAssertEqual(AppVersion.compare("1.1.0", "1.0.0"), 1)
        XCTAssertEqual(AppVersion.compare("1.0.0", "1.1.0"), -1)
        XCTAssertEqual(AppVersion.compare("1.0.0", "1.0.0"), 0)
    }

    func testTenIsBiggerThanNineAndNotCompareAsText() {
        XCTAssertEqual(AppVersion.compare("1.10.0", "1.9.0"), 1)
        XCTAssertEqual(AppVersion.compare("2.0.0", "1.99.99"), 1)
    }

    func testMissingPartsCountAsZeroAndLeadingVIsIgnored() {
        XCTAssertEqual(AppVersion.compare("v1.2", "1.2.0"), 0)
        XCTAssertEqual(AppVersion.compare("V1.2.1", "1.2"), 1)
    }

    func testPreReleaseSuffixIsIgnored() {
        XCTAssertEqual(AppVersion.compare("1.2.0-beta", "1.2.0"), 0)
    }
}

final class ReleaseNotesTests: XCTestCase {
    private let changelog = """
    # Changelog

    ## 1.1.0

    ### Added
    - Action history
    - Themes

    ### Fixed
    - Dictation no longer repeats text

    ## 1.0.0

    - First release
    """

    func testReturnsOnlyTheRequestedVersion() {
        let notes = ReleaseNotes.section(for: "1.1.0", in: changelog)
        XCTAssertNotNil(notes)
        XCTAssertTrue(notes!.contains("Action history"))
        XCTAssertTrue(notes!.contains("Dictation no longer repeats text"))
        XCTAssertFalse(notes!.contains("First release"))
    }

    func testOlderVersionIsFoundToo() {
        XCTAssertEqual(ReleaseNotes.section(for: "1.0.0", in: changelog), "- First release")
    }

    func testUnknownVersionGivesNothing() {
        XCTAssertNil(ReleaseNotes.section(for: "9.9.9", in: changelog))
    }

    func testBracketedHeadingsWithDatesAreRecognised() {
        let text = "## [1.2.0] - 2027-01-01\n- Something\n\n## [1.1.0]\n- Older"
        XCTAssertEqual(ReleaseNotes.section(for: "1.2.0", in: text), "- Something")
    }
}

final class UpdateFeedTests: XCTestCase {
    private func json(tag: String = "v1.2.0", zip: String = "https://github.com/art-ship-it/satchel/releases/download/v1.2.0/Satchel-arm64.zip") -> Data {
        """
        {"tag_name":"\(tag)","body":"Notes here","html_url":"https://github.com/art-ship-it/satchel/releases/tag/\(tag)",
         "assets":[
           {"name":"Satchel-arm64.zip","browser_download_url":"\(zip)"},
           {"name":"Satchel-arm64.zip.sha256","browser_download_url":"https://github.com/art-ship-it/satchel/releases/download/\(tag)/Satchel-arm64.zip.sha256"}
         ]}
        """.data(using: .utf8)!
    }

    func testReadsVersionNotesAndLinks() {
        let info = UpdateFeed.parse(json())
        XCTAssertEqual(info?.version, "1.2.0")
        XCTAssertEqual(info?.notes, "Notes here")
        XCTAssertNotNil(info?.checksumURL)
    }

    func testRefusesDownloadsFromOtherHosts() {
        XCTAssertNil(UpdateFeed.parse(json(zip: "https://example.com/Satchel-arm64.zip")))
    }

    func testRefusesPlainHttp() {
        XCTAssertNil(UpdateFeed.parse(json(zip: "http://github.com/x/Satchel-arm64.zip")))
    }

    func testReleaseWithoutTheAppIsIgnored() {
        let data = #"{"tag_name":"v2.0.0","assets":[]}"#.data(using: .utf8)!
        XCTAssertNil(UpdateFeed.parse(data))
    }

    func testGarbageIsIgnored() {
        XCTAssertNil(UpdateFeed.parse(Data("not json".utf8)))
    }
}
