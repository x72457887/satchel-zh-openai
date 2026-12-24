import XCTest
@testable import Satchel

final class StorageSafetyTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("satchel-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testWriteCreatesANewFile() throws {
        let file = folder.appendingPathComponent("a.json")
        try StorageSafety.write(Data("one".utf8), to: file)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "one")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.appendingPathExtension("previous").path),
                       "nothing existed before, so there is nothing to keep")
    }

    func testWriteKeepsThePreviousVersion() throws {
        let file = folder.appendingPathComponent("a.json")
        try StorageSafety.write(Data("one".utf8), to: file)
        try StorageSafety.write(Data("two".utf8), to: file)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "two")
        XCTAssertEqual(try String(contentsOf: file.appendingPathExtension("previous"), encoding: .utf8), "one")
    }

    func testPreviousCopyIsNotRefreshedOnEverySave() throws {
        let file = folder.appendingPathComponent("a.json")
        try StorageSafety.write(Data("one".utf8), to: file)
        try StorageSafety.write(Data("two".utf8), to: file)
        try StorageSafety.write(Data("three".utf8), to: file)   // within the interval, so the copy stays at "one"
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "three")
        XCTAssertEqual(try String(contentsOf: file.appendingPathExtension("previous"), encoding: .utf8), "one")
    }

    func testPreviousCopyCanBeSwitchedOff() throws {
        let file = folder.appendingPathComponent("a.json")
        try StorageSafety.write(Data("one".utf8), to: file, keepPreviousEvery: -1)
        try StorageSafety.write(Data("two".utf8), to: file, keepPreviousEvery: -1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.appendingPathExtension("previous").path))
    }

    func testWriteLeavesNoTemporaryFilesBehind() throws {
        let file = folder.appendingPathComponent("a.json")
        try StorageSafety.write(Data("one".utf8), to: file)
        try StorageSafety.write(Data("two".utf8), to: file)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
        XCTAssertEqual(names, ["a.json", "a.json.previous"])
    }

    func testWriteFailsCleanlyWhenTheFolderIsGone() {
        let file = folder.appendingPathComponent("missing-folder/a.json")
        XCTAssertThrowsError(try StorageSafety.write(Data("x".utf8), to: file))
    }

    func testRotateLogLeavesASmallLogAlone() throws {
        let log = folder.appendingPathComponent("actions.log")
        try Data("short".utf8).write(to: log)
        StorageSafety.rotateLog(at: log, maxBytes: 100)
        XCTAssertTrue(FileManager.default.fileExists(atPath: log.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("actions.1.log").path))
    }

    func testRotateLogMovesABigLogAside() throws {
        let log = folder.appendingPathComponent("actions.log")
        try Data(repeating: 65, count: 500).write(to: log)
        StorageSafety.rotateLog(at: log, maxBytes: 100)
        XCTAssertFalse(FileManager.default.fileExists(atPath: log.path))
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("actions.1.log")).count, 500)
    }

    func testVolumeIDExistsAndIsStable() {
        let first = StorageSafety.volumeID(of: folder)
        XCTAssertNotNil(first)
        XCTAssertEqual(first, StorageSafety.volumeID(of: folder.appendingPathComponent("not-created-yet/file.json")),
                       "a path that does not exist yet reports the disk it would be created on")
    }
}
