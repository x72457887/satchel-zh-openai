import XCTest
@testable import Satchel

final class ConnectorTests: XCTestCase {
    // MARK: notes folder

    private func makeVault() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("vault-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Ideas"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
        try "# Trip\nPack the blue tent and a flask.\n".write(to: root.appendingPathComponent("Ideas/Trip.md"), atomically: true, encoding: .utf8)
        try "Shopping: tea, oats\n".write(to: root.appendingPathComponent("Shopping.txt"), atomically: true, encoding: .utf8)
        try "secret setting tent".write(to: root.appendingPathComponent(".obsidian/app.md"), atomically: true, encoding: .utf8)
        try "not a note".write(to: root.appendingPathComponent("photo.png"), atomically: true, encoding: .utf8)
        return root
    }

    func testVaultNeverLeavesItsFolder() throws {
        let root = try makeVault()
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertNotNil(NotesVault.resolve(root: root.path, path: "Ideas/Trip.md"))
        XCTAssertNotNil(NotesVault.resolve(root: root.path, path: ""))
        for bad in ["../outside.md", "Ideas/../../outside.md", "/etc/passwd", "~/secret.md", ".obsidian/app.md", "a\\b.md"] {
            XCTAssertNil(NotesVault.resolve(root: root.path, path: bad), bad)
        }
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("outside-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outside) }
        try "private".write(to: outside.appendingPathComponent("leak.md"), atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("Link"), withDestinationURL: outside)
        XCTAssertNil(NotesVault.resolve(root: root.path, path: "Link/leak.md"))
        XCTAssertTrue(NotesVault.read(root: root.path, path: "Link/leak.md").hasPrefix("ERROR"))
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("leak-link.md"), withDestinationURL: outside.appendingPathComponent("leak.md"))
        XCTAssertFalse(NotesVault.search(root: root.path, query: "private").contains("leak-link"))
    }

    func testVaultSearchListAndRead() throws {
        let root = try makeVault()
        defer { try? FileManager.default.removeItem(at: root) }
        let found = NotesVault.search(root: root.path, query: "blue TENT")
        XCTAssertTrue(found.contains("Ideas/Trip.md"))
        XCTAssertTrue(found.contains("Pack the blue tent"))
        XCTAssertFalse(found.contains(".obsidian"))
        XCTAssertEqual(NotesVault.search(root: root.path, query: "zebra"), "No notes matched.")
        XCTAssertTrue(NotesVault.search(root: root.path, query: "  ").hasPrefix("ERROR"))
        let listing = NotesVault.list(root: root.path, path: "")
        XCTAssertTrue(listing.contains("Ideas/"))
        XCTAssertTrue(listing.contains("Shopping.txt"))
        XCTAssertFalse(listing.contains("photo.png"))
        XCTAssertFalse(listing.contains(".obsidian"))
        XCTAssertTrue(NotesVault.read(root: root.path, path: "Ideas/Trip.md").contains("flask"))
        XCTAssertTrue(NotesVault.read(root: root.path, path: "photo.png").hasPrefix("ERROR"))
        XCTAssertTrue(NotesVault.read(root: root.path, path: "Nope.md").hasPrefix("ERROR"))
    }

    func testVaultAddCreatesAppendsAndNeverReplaces() throws {
        let root = try makeVault()
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertTrue(NotesVault.add(root: root.path, path: "Ideas/New", text: "First", mode: "create").hasPrefix("Created"))
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("Ideas/New.md"), encoding: .utf8), "First\n")
        let refused = NotesVault.add(root: root.path, path: "Ideas/New.md", text: "Other", mode: "create")
        XCTAssertTrue(refused.hasPrefix("ERROR"))
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("Ideas/New.md"), encoding: .utf8), "First\n")
        XCTAssertTrue(NotesVault.add(root: root.path, path: "Ideas/New.md", text: "Second", mode: "append").hasPrefix("Added"))
        let text = try String(contentsOf: root.appendingPathComponent("Ideas/New.md"), encoding: .utf8)
        XCTAssertTrue(text.hasPrefix("First\n"))
        XCTAssertTrue(text.contains("Second"))
        XCTAssertTrue(NotesVault.add(root: root.path, path: "../evil.md", text: "x", mode: "create").hasPrefix("ERROR"))
        XCTAssertTrue(NotesVault.add(root: root.path, path: "script.sh", text: "x", mode: "create").hasPrefix("ERROR"))
        XCTAssertTrue(NotesVault.add(root: root.path, path: "Folder/", text: "x", mode: "create").hasPrefix("ERROR"))
        XCTAssertTrue(NotesVault.add(root: root.path, path: "Brand/New/Deep.md", text: "x", mode: "create").hasPrefix("Created"))
    }

    // MARK: Apple Notes script text

    func testAppleScriptTextIsEscaped() {
        XCTAssertEqual(AppleNotes.quote("plain"), "\"plain\"")
        XCTAssertEqual(AppleNotes.quote("say \"hi\" \\ there"), "\"say \\\"hi\\\" \\\\ there\"")
        XCTAssertEqual(AppleNotes.quote("a\nb"), "\"a\" & linefeed & \"b\"")
        XCTAssertEqual(AppleNotes.quote("a\r\nb"), "\"a\" & linefeed & \"b\"")
        let attack = "x\" & (do shell script \"rm -rf ~\") & \""
        let script = AppleNotes.searchScript(attack)
        XCTAssertTrue(script.contains("set q to \"x\\\" & (do shell script"))
        XCTAssertFalse(script.contains("set q to \"x\" & (do shell"))
    }

    func testNoteHTMLEscapesMarkup() {
        let html = AppleNotes.html(title: "A <b> & C", text: "line one\n\n<script>x</script>")
        XCTAssertTrue(html.hasPrefix("<h1>A &lt;b&gt; &amp; C</h1>"))
        XCTAssertFalse(html.contains("<script>"))
        XCTAssertTrue(html.contains("<div><br></div>"))
    }

    // MARK: Notion

    func testNotionPageIDs() {
        let dashed = "0123456789abcdef0123456789abcdef"
        let expected = "01234567-89ab-cdef-0123-456789abcdef"
        XCTAssertEqual(NotionAPI.pageID(from: dashed), expected)
        XCTAssertEqual(NotionAPI.pageID(from: expected), expected)
        XCTAssertEqual(NotionAPI.pageID(from: "https://www.notion.so/workspace/Trip-Plan-" + dashed), expected)
        XCTAssertEqual(NotionAPI.pageID(from: "https://www.notion.so/Trip-" + dashed + "?pvs=4"), expected)
        XCTAssertEqual(NotionAPI.pageID(from: dashed.uppercased()), expected)
        XCTAssertNil(NotionAPI.pageID(from: "https://www.notion.so/just-a-title"))
        XCTAssertNil(NotionAPI.pageID(from: ""))
    }

    func testNotionTextAndBlocks() {
        let blocks: [[String: Any]] = [
            ["type": "heading_1", "heading_1": ["rich_text": [["plain_text": "Plan"]]]],
            ["type": "paragraph", "paragraph": ["rich_text": [["plain_text": "Hello "], ["plain_text": "world"]]]],
            ["type": "numbered_list_item", "numbered_list_item": ["rich_text": [["plain_text": "one"]]]],
            ["type": "numbered_list_item", "numbered_list_item": ["rich_text": [["plain_text": "two"]]]],
            ["type": "to_do", "to_do": ["rich_text": [["plain_text": "pack"]], "checked": true]],
            ["type": "child_page", "child_page": ["title": "Sub"]]
        ]
        XCTAssertEqual(NotionAPI.render(blocks: blocks), "# Plan\nHello world\n1. one\n2. two\n[x] pack\n[sub-page] Sub")
        let page: [String: Any] = ["properties": ["Name": ["type": "title", "title": [["plain_text": "My page"]]], "Tags": ["type": "multi_select"]]]
        XCTAssertEqual(NotionAPI.title(ofObject: page), "My page")
        XCTAssertEqual(NotionAPI.title(ofObject: ["title": [["plain_text": "A database"]]]), "A database")
        let search: [String: Any] = ["results": [["object": "page", "id": "abc", "properties": ["title": ["type": "title", "title": [["plain_text": "Notes"]]]]]]]
        XCTAssertEqual(NotionAPI.summarise(search: search), "• Notes (page) — id abc")
        XCTAssertTrue(NotionAPI.summarise(search: ["results": []]).contains("shared"))
    }

    func testNotionBlocksFromTextAreSplit() {
        XCTAssertEqual(NotionAPI.blocks(from: "One\n\nTwo\n\n\n\nThree").count, 3)
        XCTAssertTrue(NotionAPI.blocks(from: "  \n\n ").isEmpty)
        let long = String(repeating: "x", count: 4000)
        XCTAssertEqual(NotionAPI.blocks(from: long).count, 3)
        let request = NotionAPI.request("POST", "/search", token: " secret ", body: ["query": "a"])
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Notion-Version"), NotionAPI.version)
        XCTAssertEqual(request?.url?.absoluteString, "https://api.notion.com/v1/search")
    }

    // MARK: Todoist

    func testTodoistParsingAndFormatting() throws {
        let newStyle = try XCTUnwrap("{\"results\":[{\"id\":\"1\",\"content\":\"Buy milk\",\"priority\":4,\"due\":{\"string\":\"tomorrow\",\"date\":\"2026-12-12\"}},{\"id\":\"2\",\"content\":\"Call Ana\",\"priority\":1}],\"next_cursor\":null}".data(using: .utf8))
        let tasks = TodoistAPI.items(from: newStyle)
        XCTAssertEqual(tasks.count, 2)
        XCTAssertEqual(TodoistAPI.format(tasks: tasks), "• Buy milk [priority 1] — due tomorrow\n• Call Ana")
        let oldStyle = try XCTUnwrap("[{\"id\":\"9\",\"content\":\"X\"}]".data(using: .utf8))
        XCTAssertEqual(TodoistAPI.items(from: oldStyle).count, 1)
        XCTAssertTrue(TodoistAPI.items(from: Data("nonsense".utf8)).isEmpty)
        XCTAssertEqual(TodoistAPI.format(tasks: []), "No tasks.")
        let request = TodoistAPI.request("POST", "/tasks", token: "t", body: ["content": "x"])
        XCTAssertEqual(request?.url?.absoluteString, "https://api.todoist.com/api/v1/tasks")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Authorization"), "Bearer t")
    }

    // MARK: connectors you describe yourself

    func testAddressRules() {
        XCTAssertNil(ConnectorURL.problem(withBase: "https://api.example.com/v1"))
        XCTAssertNil(ConnectorURL.problem(withBase: "http://localhost:8123/api"))
        XCTAssertNil(ConnectorURL.problem(withBase: "http://192.168.1.20:8123"))
        XCTAssertNil(ConnectorURL.problem(withBase: "http://10.0.0.5"))
        XCTAssertNil(ConnectorURL.problem(withBase: "http://172.20.1.1"))
        XCTAssertNil(ConnectorURL.problem(withBase: "http://homeassistant.local:8123"))
        XCTAssertNotNil(ConnectorURL.problem(withBase: "http://example.com"))
        XCTAssertNotNil(ConnectorURL.problem(withBase: "http://172.32.0.1"))
        XCTAssertNotNil(ConnectorURL.problem(withBase: "ftp://example.com"))
        XCTAssertNotNil(ConnectorURL.problem(withBase: "https://user:pass@example.com"))
        XCTAssertNotNil(ConnectorURL.problem(withBase: ""))
        XCTAssertNotNil(ConnectorURL.problem(withBase: "not a url"))
        XCTAssertTrue(ConnectorURL.validHeaderName("X-Api-Key"))
        XCTAssertFalse(ConnectorURL.validHeaderName("Bad Header"))
        XCTAssertFalse(ConnectorURL.validHeaderName("a:b"))
        XCTAssertFalse(ConnectorURL.validHeaderName(""))
    }

    private func sample() -> CustomConnector {
        var connector = CustomConnector()
        connector.name = "Home"
        connector.baseURL = "https://home.example.com/api"
        connector.token = "tok"
        return connector
    }

    func testPathsStayInsideTheConnector() {
        let connector = sample()
        XCTAssertEqual(ConnectorURL.endpoint(connector, path: "/states", query: "").url?.absoluteString, "https://home.example.com/api/states")
        XCTAssertEqual(ConnectorURL.endpoint(connector, path: "states/light one", query: "").url?.absoluteString, "https://home.example.com/api/states/light%20one")
        XCTAssertEqual(ConnectorURL.endpoint(connector, path: "/", query: "").url?.absoluteString, "https://home.example.com/api")
        XCTAssertEqual(ConnectorURL.endpoint(connector, path: "/list", query: "limit=5&sort=name").url?.absoluteString, "https://home.example.com/api/list?limit=5&sort=name")
        for bad in ["https://evil.com/x", "//evil.com/x", "/../admin", "/a/./b", "/x?y=1", "/x#frag", "\\evil"] {
            XCTAssertNil(ConnectorURL.endpoint(connector, path: bad, query: "").url, bad)
            XCTAssertNotNil(ConnectorURL.endpoint(connector, path: bad, query: "").problem, bad)
        }
    }

    func testRequestsCarryTheRightHeaders() throws {
        var connector = sample()
        let url = try XCTUnwrap(ConnectorURL.endpoint(connector, path: "/states", query: "").url)
        XCTAssertEqual(ConnectorURL.request(connector, method: "GET", url: url, body: nil).value(forHTTPHeaderField: "Authorization"), "Bearer tok")
        connector.auth = "header"
        connector.headerName = "X-Api-Key"
        let keyed = ConnectorURL.request(connector, method: "POST", url: url, body: "{\"a\":1}")
        XCTAssertEqual(keyed.value(forHTTPHeaderField: "X-Api-Key"), "tok")
        XCTAssertNil(keyed.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(keyed.httpMethod, "POST")
        XCTAssertEqual(keyed.value(forHTTPHeaderField: "Content-Type"), "application/json")
        connector.auth = "none"
        XCTAssertNil(ConnectorURL.request(connector, method: "GET", url: url, body: nil).value(forHTTPHeaderField: "Authorization"))
    }

    func testConnectorProblemsAndPicking() {
        var connector = sample()
        XCTAssertNil(connector.problem)
        connector.token = ""
        XCTAssertNotNil(connector.problem)
        connector.auth = "none"
        XCTAssertNil(connector.problem)
        connector.name = " "
        XCTAssertNotNil(connector.problem)
        var other = sample()
        other.name = "Garage"
        let both = [sample(), other]
        XCTAssertEqual(Connectors.pick("garage", from: both).0?.label, "Garage")
        XCTAssertNil(Connectors.pick("", from: both).0)
        XCTAssertNotNil(Connectors.pick("", from: both).1)
        XCTAssertEqual(Connectors.pick("", from: [sample()]).0?.label, "Home")
        XCTAssertNotNil(Connectors.pick("nope", from: both).1)
        XCTAssertNotNil(Connectors.pick("x", from: []).1)
    }

    func testAnswersAreFormattedAndShortened() {
        let json = Connectors.format(status: 200, data: Data("{\"b\":2,\"a\":\"x/y\"}".utf8))
        XCTAssertTrue(json.hasPrefix("Status 200."))
        XCTAssertTrue(json.contains("\"a\" : \"x/y\""))
        XCTAssertEqual(Connectors.format(status: 204, data: Data()), "Status 204. (no content)")
        XCTAssertTrue(Connectors.format(status: 200, data: Data("plain text".utf8)).contains("plain text"))
        XCTAssertTrue(Connectors.format(status: 200, data: Data([0xff, 0xfe, 0x00, 0x80])).contains("skipped"))
        XCTAssertTrue(Connectors.format(status: 200, data: Data(String(repeating: "z", count: 9000).utf8)).hasSuffix("[answer shortened]"))
    }

    // MARK: settings and the tool list

    func testSettingsRoundTripAndOldFiles() throws {
        var config = ConnectorConfig()
        config.reminders = true
        config.vault = true
        config.vaultPath = "/tmp/notes"
        config.notionToken = "n"
        config.custom = [sample()]
        let data = try JSONEncoder().encode(config)
        XCTAssertEqual(try JSONDecoder().decode(ConnectorConfig.self, from: data), config)
        XCTAssertEqual(try JSONDecoder().decode(ConnectorConfig.self, from: Data("{}".utf8)), ConnectorConfig())
        let partial = try JSONDecoder().decode(ConnectorConfig.self, from: Data("{\"contacts\":true,\"custom\":[{\"name\":\"A\"}]}".utf8))
        XCTAssertTrue(partial.contacts)
        XCTAssertEqual(partial.custom.first?.auth, "bearer")
        XCTAssertFalse(partial.custom.first?.allowChanges ?? true)
    }

    @MainActor
    func testSettingsSaveToAPrivateFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("conn-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("Configuration/connectors.json")
        let settings = ConnectorSettings()
        settings.load(from: file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        settings.config.todoist = true
        settings.config.todoistToken = "secret"
        let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)
        let again = ConnectorSettings()
        again.load(from: file)
        XCTAssertEqual(again.config.todoistToken, "secret")
        XCTAssertTrue(again.config.todoist)
        ConnectorStore.shared.config = ConnectorConfig()
    }

    func testOnlySwitchedOnToolsAreOffered() {
        func names(_ config: ConnectorConfig) -> Set<String> {
            Set(Connectors.schemas(config).compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
        }
        XCTAssertTrue(names(ConnectorConfig()).isEmpty)
        var config = ConnectorConfig()
        config.reminders = true
        XCTAssertEqual(names(config), ["reminders_list", "reminders_add", "reminders_complete"])
        config.vault = true
        XCTAssertFalse(names(config).contains("vault_read"), "a notes folder with no folder chosen offers nothing")
        config.vaultPath = "/tmp"
        XCTAssertTrue(names(config).isSuperset(of: ["vault_search", "vault_list", "vault_read", "vault_add"]))
        config.notion = true
        XCTAssertFalse(names(config).contains("notion_search"), "no token, no Notion tools")
        config.notionToken = "t"
        XCTAssertTrue(names(config).contains("notion_append"))
        var custom = sample()
        config.custom = [custom]
        XCTAssertTrue(names(config).contains("connector_get"))
        XCTAssertFalse(names(config).contains("connector_send"), "changes stay off until allowed")
        custom.allowChanges = true
        config.custom = [custom]
        XCTAssertTrue(names(config).contains("connector_send"))
        config.custom = [CustomConnector()]
        XCTAssertFalse(names(config).contains("connector_get"), "an unfinished connector is not offered")
    }

    func testEveryToolIsClassifiedAndDescribed() {
        XCTAssertTrue(Connectors.readNames.isDisjoint(with: Connectors.writeNames))
        var everything = ConnectorConfig()
        everything.reminders = true; everything.contacts = true; everything.notes = true; everything.vault = true; everything.vaultPath = "/tmp"
        everything.notion = true; everything.notionToken = "t"; everything.todoist = true; everything.todoistToken = "t"
        var custom = sample()
        custom.allowChanges = true
        everything.custom = [custom]
        let offered = Set(Connectors.schemas(everything).compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
        XCTAssertEqual(offered, Connectors.allNames)
        for name in Connectors.allNames {
            XCTAssertTrue(Connections.handles(name), name)
            XCTAssertFalse(Connectors.describe(name, [:]).hasPrefix("Using "), name)
            if Connectors.writeNames.contains(name) {
                XCTAssertTrue(Connections.alwaysAskNames.contains(name), "\(name) must always ask")
                XCTAssertFalse(Connections.readOnlyNames.contains(name), name)
            } else {
                XCTAssertTrue(Connections.readOnlyNames.contains(name), name)
            }
        }
        XCTAssertTrue(ActionTools.alwaysAsk.isSuperset(of: Connectors.writeNames))
        XCTAssertTrue(ActionSafety.switchedOffAfterOutsideText.isSuperset(of: Connectors.writeNames))
        XCTAssertTrue(ActionSafety.bringsInOutsideText.isSuperset(of: Connectors.readNames))
        XCTAssertTrue(Connectors.warnings("connector_send", ["method": "delete"]).first?.contains("delete") ?? false)
        XCTAssertTrue(Connectors.detail("vault_add", ["path": "A.md", "text": "hello", "mode": "append"]).contains("hello"))
    }

    func testDisabledConnectorsRefuseToRun() async {
        ConnectorStore.shared.config = ConnectorConfig()
        for name in ["reminders_list", "contacts_find", "notes_search", "vault_read", "notion_search", "todoist_tasks", "connector_get"] {
            let result = await Connectors.run(name, args: ["query": "x", "path": "/x"])
            XCTAssertTrue(result.hasPrefix("ERROR"), name)
        }
    }
}
