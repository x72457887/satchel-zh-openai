import XCTest
@testable import Satchel

final class ConnectionsTests: XCTestCase {
    func testRepositoryNamesAreUnderstood() {
        XCTAssertEqual(Connections.normalizeRepo("art-ship-it/satchel"), "art-ship-it/satchel")
        XCTAssertEqual(Connections.normalizeRepo("https://github.com/art-ship-it/satchel"), "art-ship-it/satchel")
        XCTAssertEqual(Connections.normalizeRepo("https://github.com/art-ship-it/satchel.git"), "art-ship-it/satchel")
        XCTAssertEqual(Connections.normalizeRepo("github.com/a/b/issues/3"), "a/b")
    }

    func testBadRepositoryNamesAreRefused() {
        XCTAssertNil(Connections.normalizeRepo("satchel"))
        XCTAssertNil(Connections.normalizeRepo(""))
        XCTAssertNil(Connections.normalizeRepo("../etc/passwd"))
        XCTAssertNil(Connections.normalizeRepo("a/b c"))
        XCTAssertNil(Connections.normalizeRepo("a/b?x=1"))
    }

    func testGoogleLinksAreRecognised() {
        let id = "1AbCdEfGhIjKlMnOpQrStUvWxYz0123456789"
        XCTAssertEqual(Connections.googleTarget(from: "https://docs.google.com/document/d/\(id)/edit"),
                       Connections.GoogleTarget(kind: .doc, id: id, gid: nil))
        XCTAssertEqual(Connections.googleTarget(from: "https://docs.google.com/presentation/d/\(id)/edit#slide=id.p")?.kind, .slides)
        let sheet = Connections.googleTarget(from: "https://docs.google.com/spreadsheets/d/\(id)/edit#gid=1234")
        XCTAssertEqual(sheet?.kind, .sheet)
        XCTAssertEqual(sheet?.gid, "1234")
    }

    func testOtherAddressesAreNotGoogleFiles() {
        XCTAssertNil(Connections.googleTarget(from: "https://example.com/document/d/1AbCdEfGhIjKlMnOp/edit"))
        XCTAssertNil(Connections.googleTarget(from: "https://docs.google.com/forms/d/1AbCdEfGhIjKlMnOp/edit"))
        XCTAssertNil(Connections.googleTarget(from: "https://docs.google.com/document/d/short/edit"))
        XCTAssertNil(Connections.googleTarget(from: "not a link"))
    }

    func testExportAddressesAskForPlainText() {
        let id = "1AbCdEfGhIjKlMnOpQrStUvWxYz0123456789"
        XCTAssertEqual(Connections.googleExportURL(.init(kind: .doc, id: id, gid: nil))?.absoluteString,
                       "https://docs.google.com/document/d/\(id)/export?format=txt")
        XCTAssertEqual(Connections.googleExportURL(.init(kind: .sheet, id: id, gid: "7"))?.absoluteString,
                       "https://docs.google.com/spreadsheets/d/\(id)/export?format=csv&gid=7")
        XCTAssertEqual(Connections.googleExportURL(.init(kind: .slides, id: id, gid: nil))?.absoluteString,
                       "https://docs.google.com/presentation/d/\(id)/export?format=txt")
    }

    func testDrivePointerFilesAreRead() {
        let id = "1AbCdEfGhIjKlMnOpQrStUvWxYz0123456789"
        let withURL = Data("{\"url\": \"https://docs.google.com/document/d/\(id)/edit\"}".utf8)
        XCTAssertEqual(Connections.googleTarget(fromPointerFile: withURL, fileExtension: "gdoc")?.id, id)
        let withID = Data("{\"doc_id\": \"\(id)\"}".utf8)
        XCTAssertEqual(Connections.googleTarget(fromPointerFile: withID, fileExtension: "gsheet")?.kind, .sheet)
        XCTAssertNil(Connections.googleTarget(fromPointerFile: Data("nonsense".utf8), fileExtension: "gdoc"))
        XCTAssertNil(Connections.googleTarget(fromPointerFile: withID, fileExtension: "txt"))
    }

    func testOnlySwitchedOnToolsAreOffered() {
        func names(_ list: [[String: Any]]) -> Set<String> {
            Set(list.compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
        }
        XCTAssertTrue(Connections.schemas(github: false, google: false, canWrite: true).isEmpty)
        XCTAssertEqual(names(Connections.schemas(github: false, google: true, canWrite: true)), ["google_read"])
        let readOnly = names(Connections.schemas(github: true, google: false, canWrite: false))
        XCTAssertTrue(readOnly.contains("github_read"))
        XCTAssertFalse(readOnly.contains("github_create_issue"))
        XCTAssertFalse(readOnly.contains("github_comment"))
        let withToken = names(Connections.schemas(github: true, google: false, canWrite: true))
        XCTAssertTrue(withToken.contains("github_create_issue"))
        XCTAssertEqual(withToken.count, 6)
    }

    func testPostingAlwaysAsksAndIsSwitchedOffAfterOutsideText() {
        for name in Connections.githubWriteNames {
            XCTAssertTrue(ActionTools.alwaysAsk.contains(name))
            XCTAssertFalse(ActionTools.readOnly.contains(name))
            XCTAssertTrue(ActionSafety.switchedOffAfterOutsideText.contains(name))
            XCTAssertFalse(Connections.warnings(name, [:]).isEmpty)
        }
        for name in Connections.readOnlyNames {
            XCTAssertTrue(ActionTools.readOnly.contains(name))
            XCTAssertTrue(ActionSafety.bringsInOutsideText.contains(name))
        }
    }

    func testApprovalShowsTheWholeIssue() {
        let args: [String: Any] = ["repo": "a/b", "title": "Crash on start", "body": "It crashes when I open it."]
        let text = Connections.detail("github_create_issue", args)
        XCTAssertTrue(text.contains("a/b"))
        XCTAssertTrue(text.contains("Crash on start"))
        XCTAssertTrue(text.contains("It crashes when I open it."))
    }

    func testFailureMessagesTellThePersonWhatToDo() {
        XCTAssertTrue(Connections.failureText(status: 401, rateLimited: false, hasToken: true, message: nil).contains("token"))
        XCTAssertTrue(Connections.failureText(status: 404, rateLimited: false, hasToken: false, message: nil).contains("private"))
        XCTAssertTrue(Connections.failureText(status: 403, rateLimited: true, hasToken: false, message: nil).contains("token"))
    }

    func testTokenIsStoredPrivatelyAndCanBeRemoved() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("connections-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("Configuration/connections.json")
        XCTAssertEqual(Connections.readToken(from: file), "")
        try Connections.writeToken("  ghp_exampleexampleexample  ", to: file)
        XCTAssertEqual(Connections.readToken(from: file), "ghp_exampleexampleexample")
        let permissions = (try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber)?.intValue
        XCTAssertEqual(permissions, 0o600)
        try Connections.writeToken("", to: file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testTokensAreHiddenInTheActionLog() {
        let token = "ghp_" + String(repeating: "a1B2c3", count: 6)
        XCTAssertFalse(ActionSafety.redact("used \(token) to read").contains(token))
    }

    // MARK: Google full access

    func testScriptHoldsTheKeyAndCannotDeleteOrShare() {
        let key = Connections.makeScriptKey()
        XCTAssertEqual(key.count, 40)
        let script = Connections.googleScript(key: key)
        XCTAssertTrue(script.contains("const KEY = '\(key)';"))
        XCTAssertTrue(script.contains("request.key !== KEY"))
        for forbidden in ["setTrashed", "removeFile", "addEditor", "addViewer", "setSharing", "moveTo", "makeCopy", "UrlFetchApp", "MailApp", "GmailApp"] {
            XCTAssertFalse(script.contains(forbidden), forbidden)
        }
        XCTAssertNotEqual(Connections.makeScriptKey(), Connections.makeScriptKey())
    }

    func testOnlyRealScriptAddressesAreAccepted() {
        XCTAssertNotNil(Connections.validScriptURL("https://script.google.com/macros/s/AKfycbxExample/exec"))
        XCTAssertNotNil(Connections.validScriptURL("  https://script.google.com/a/macros/school.org/s/AKfycbxExample/exec "))
        XCTAssertNil(Connections.validScriptURL("http://script.google.com/macros/s/AKfycbxExample/exec"))
        XCTAssertNil(Connections.validScriptURL("https://example.com/macros/s/AKfycbxExample/exec"))
        XCTAssertNil(Connections.validScriptURL("https://script.google.com/macros/s/AKfycbxExample/dev"))
        XCTAssertNil(Connections.validScriptURL("https://script.google.com.evil.com/macros/s/x/exec"))
        XCTAssertNil(Connections.validScriptURL("not a link"))
    }

    func testFileIDsComeFromLinksOrPlainIDs() {
        let id = "1AbCdEfGhIjKlMnOpQrStUvWxYz0123456789"
        XCTAssertEqual(Connections.googleID(from: "https://docs.google.com/document/d/\(id)/edit"), id)
        XCTAssertEqual(Connections.googleID(from: "https://drive.google.com/file/d/\(id)/view"), id)
        XCTAssertEqual(Connections.googleID(from: id), id)
        XCTAssertNil(Connections.googleID(from: "my notes"))
        XCTAssertNil(Connections.googleID(from: "https://example.com/d/\(id)"))
    }

    func testRowsAreUnderstoodInSeveralShapes() {
        let grid = Connections.parseRows("[[\"Name\",\"Score\"],[\"Ann\",5]]")
        XCTAssertEqual(grid?.count, 2)
        XCTAssertEqual(grid?[1].count, 2)
        XCTAssertEqual(Connections.parseRows("[\"a\",\"b\",\"c\"]")?.count, 1)
        let text = Connections.parseRows("a\tb\nc\td")
        XCTAssertEqual(text?.count, 2)
        XCTAssertEqual(text?[0].count, 2)
        XCTAssertEqual(Connections.parseRows("x | y")?[0].count, 2)
        XCTAssertNil(Connections.parseRows(""))
        XCTAssertNil(Connections.parseRows(nil))
    }

    func testEditingToolsAppearOnlyWithTheScript() {
        func names(_ list: [[String: Any]]) -> Set<String> {
            Set(list.compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
        }
        XCTAssertEqual(names(Connections.schemas(github: false, google: true, canWrite: false, googleEdit: false)), ["google_read"])
        XCTAssertEqual(names(Connections.schemas(github: false, google: true, canWrite: false, googleEdit: true)),
                       ["google_read", "google_find", "google_create", "google_edit"])
        XCTAssertTrue(names(Connections.schemas(github: false, google: false, canWrite: false, googleEdit: true)).isEmpty)
    }

    func testGoogleChangesAreOnlyForApprovalAndReadsAreNot() {
        for name in Connections.googleWriteNames {
            XCTAssertFalse(ActionTools.readOnly.contains(name))
            XCTAssertTrue(Connections.handles(name))
        }
        for name in Connections.googleReadNames { XCTAssertTrue(ActionTools.readOnly.contains(name)) }
    }

    func testApprovalShowsTheWholeGoogleChange() {
        let args: [String: Any] = ["op": "doc_replace", "link": "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOpQrSt/edit",
                                   "find": "colour", "replace": "color"]
        let text = Connections.detail("google_edit", args)
        XCTAssertTrue(text.contains("colour"))
        XCTAssertTrue(text.contains("color"))
        XCTAssertTrue(text.contains("Version history"))
    }

    func testEditsAreCheckedBeforeAnythingIsSent() async {
        let bridge = GoogleBridge(url: URL(string: "https://script.google.com/macros/s/AKfycbxExample/exec")!, key: "k")
        let link = "1AbCdEfGhIjKlMnOpQrStUvWxYz0123456789"
        let noOp = await Connections.googleRun("google_edit", args: ["op": "delete_everything", "link": link], bridge: bridge)
        XCTAssertTrue(noOp.hasPrefix("ERROR"))
        let noLink = await Connections.googleRun("google_edit", args: ["op": "doc_append", "text": "hi", "link": "my notes"], bridge: bridge)
        XCTAssertTrue(noLink.hasPrefix("ERROR"))
        let noRows = await Connections.googleRun("google_edit", args: ["op": "sheet_write", "link": link, "range": "A1"], bridge: bridge)
        XCTAssertTrue(noRows.hasPrefix("ERROR"))
        let tooMany = await Connections.googleRun("google_edit", args: ["op": "sheet_append", "link": link,
                                                                       "values": Array(repeating: ["x"], count: 300)], bridge: bridge)
        XCTAssertTrue(tooMany.contains("too many"))
        let noScript = await Connections.googleRun("google_find", args: ["query": "x"], bridge: nil)
        XCTAssertTrue(noScript.contains("Settings"))
    }
}
