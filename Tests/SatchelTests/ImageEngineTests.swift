import XCTest
@testable import Satchel

final class ImageMemoryModeTests: XCTestCase {
    private let gib: UInt64 = 1_073_741_824

    func testEightGigabyteMacGetsTheLowMode() {
        XCTAssertEqual(ImageMemoryMode.mode(forMemoryBytes: 8 * gib), .low)
        XCTAssertEqual(ImageMemoryMode.low.largestSide, 768)
    }

    func testSixteenGigabyteAndUpGetsTheHighMode() {
        XCTAssertEqual(ImageMemoryMode.mode(forMemoryBytes: 16 * gib), .high)
        XCTAssertEqual(ImageMemoryMode.mode(forMemoryBytes: 64 * gib), .high)
        XCTAssertEqual(ImageMemoryMode.high.largestSide, 1024)
    }

    func testTheLineIsJustUnderSixteen() {
        XCTAssertEqual(ImageMemoryMode.mode(forMemoryBytes: 15 * gib + 1), .high)
        XCTAssertEqual(ImageMemoryMode.mode(forMemoryBytes: 12 * gib), .low)
    }
}

final class BonsaiModelTests: XCTestCase {
    private func listing() -> Data {
        """
        [
          {"type":"directory","path":"assets"},
          {"type":"file","path":".gitattributes","size":1653},
          {"type":"file","path":"README.md","size":12424},
          {"type":"file","path":"assets/example.png","size":5000},
          {"type":"file","path":"model_index.json","size":81},
          {"type":"file","path":"transformer-packed-mflux/diffusion_pytorch_model.safetensors","size":1000,
           "lfs":{"oid":"abc123","size":1425271472}},
          {"type":"file","path":"vae/config.json","size":700}
        ]
        """.data(using: .utf8)!
    }

    func testListingSkipsTheModelPageAndGallery() {
        let files = BonsaiModel.parseTree(listing())
        XCTAssertEqual(files?.map { $0.path }, ["model_index.json", "transformer-packed-mflux/diffusion_pytorch_model.safetensors", "vae/config.json"])
    }

    func testLargeFilesUseTheirRealSizeAndChecksum() {
        let big = BonsaiModel.parseTree(listing())?.first { $0.path.hasSuffix(".safetensors") }
        XCTAssertEqual(big?.size, 1_425_271_472)
        XCTAssertEqual(big?.sha256, "abc123")
    }

    func testGarbageListingIsRefused() {
        XCTAssertNil(BonsaiModel.parseTree(Data("nope".utf8)))
        XCTAssertNil(BonsaiModel.parseTree(Data("[]".utf8)))
    }

    func testPathsThatEscapeTheFolderAreNotAccepted() {
        XCTAssertFalse(BonsaiModel.isNeeded("../x"))
        XCTAssertFalse(BonsaiModel.isNeeded("/etc/passwd"))
        XCTAssertTrue(BonsaiModel.isNeeded("vae/config.json"))
    }

    func testDownloadAddressIsOnHuggingFace() {
        let url = BonsaiModel.fileURL("text_encoder-mlx-4bit/model.safetensors")
        XCTAssertEqual(url?.host, "huggingface.co")
        XCTAssertTrue(url?.path.hasSuffix("/resolve/main/text_encoder-mlx-4bit/model.safetensors") ?? false)
    }

    func testFolderIsInsideTheSatchelDataFolder() {
        let root = URL(fileURLWithPath: "/tmp/SatchelData")
        XCTAssertEqual(BonsaiModel.folder(in: root).path, "/tmp/SatchelData/Models/bonsai-image-4b")
    }

    func testIncompleteFolderIsNotReady() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("bonsai-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertFalse(BonsaiModel.isComplete(folder: folder))
    }

    func testFolderWithAllFilesAndTheMarkerIsReady() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("bonsai-test-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        var listed: [String: Int] = [:]
        for path in BonsaiModel.requiredPaths {
            let url = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 1, count: 10).write(to: url)
            listed[path] = 10
        }
        let marker = try JSONSerialization.data(withJSONObject: ["files": listed])
        try marker.write(to: folder.appendingPathComponent(BonsaiModel.markerName))
        XCTAssertTrue(BonsaiModel.isComplete(folder: folder))
        // a file that changed size afterwards makes the folder not ready
        try Data(repeating: 1, count: 11).write(to: folder.appendingPathComponent(BonsaiModel.requiredPaths[0]))
        XCTAssertFalse(BonsaiModel.isComplete(folder: folder))
    }
}

final class DownloadPlanTests: XCTestCase {
    func testNothingOnDiskStartsFromTheBeginning() {
        guard case .restart = DownloadPlan.decide(expected: 100, existing: nil) else { return XCTFail("expected restart") }
        guard case .restart = DownloadPlan.decide(expected: 100, existing: 0) else { return XCTFail("expected restart") }
    }

    func testPartialFileResumesWhereItStopped() {
        guard case .resume(let from) = DownloadPlan.decide(expected: 100, existing: 40) else { return XCTFail("expected resume") }
        XCTAssertEqual(from, 40)
    }

    func testCompleteFileIsSkipped() {
        guard case .skip = DownloadPlan.decide(expected: 100, existing: 100) else { return XCTFail("expected skip") }
    }

    func testTooLargeFileStartsAgain() {
        guard case .restart = DownloadPlan.decide(expected: 100, existing: 150) else { return XCTFail("expected restart") }
    }
}

final class ImageHelperEventTests: XCTestCase {
    func testStepEventIsRead() {
        XCTAssertEqual(ImageHelperEvent.parse(#"{"event":"step","id":"1","step":2,"total":4}"#), .step(2, 4))
    }

    func testDoneAndErrorEventsAreRead() {
        XCTAssertEqual(ImageHelperEvent.parse(#"{"event":"done","id":"1","path":"/tmp/a.png"}"#), .done("/tmp/a.png"))
        XCTAssertEqual(ImageHelperEvent.parse(#"{"event":"error","text":"boom"}"#), .failed("boom"))
        XCTAssertEqual(ImageHelperEvent.parse(#"{"event":"ready"}"#), .ready)
    }

    func testUnknownOrBrokenLinesAreIgnored() {
        XCTAssertNil(ImageHelperEvent.parse("hello"))
        XCTAssertNil(ImageHelperEvent.parse(#"{"event":"mystery"}"#))
        XCTAssertNil(ImageHelperEvent.parse(#"{"event":"step"}"#))
    }

    func testLinesSplitAcrossReadsAreJoined() {
        var splitter = ImageHelperEvent.LineSplitter()
        XCTAssertEqual(splitter.add(Data(#"{"event":"re"#.utf8)), [])
        XCTAssertEqual(splitter.add(Data("ady\"}\n{\"event\":\"loading\",\"text\":\"x\"}\n".utf8)), [#"{"event":"ready"}"#, #"{"event":"loading","text":"x"}"#])
    }
}
