// Satchel · ImageEngine.swift

import SwiftUI
import AppKit
import Foundation
import AVFoundation
import Speech
import PDFKit
import Vision
import ImageIO
import UserNotifications
import EventKit
import Contacts
import ApplicationServices
import CryptoKit
import Network
import UniformTypeIdentifiers

// ---------------------------------------------------------------------------------------------------------------
// Built-in picture maker (Bonsai). The model is downloaded only when you press Download, into your Satchel Data
// folder. Pictures are made by a small helper program (satchel-draw) that is part of the app and runs on this Mac.
// ---------------------------------------------------------------------------------------------------------------

/// How much memory the picture maker may use, decided by the Mac it runs on.
enum ImageMemoryMode: String {
    /// Macs with less than 16 GB: the text part is freed before drawing, pictures are at most 768 x 768 and
    /// everything is unloaded afterwards.
    case low
    /// 16 GB and more: the model stays loaded between pictures and pictures can be 1024 x 1024.
    case high

    static func mode(forMemoryBytes bytes: UInt64) -> ImageMemoryMode {
        // a "16 GB" Mac reports a little under 16 GiB of usable memory in some cases, so the line is drawn at 15 GiB
        bytes >= 15 * 1_073_741_824 ? .high : .low
    }

    static var current: ImageMemoryMode { mode(forMemoryBytes: ProcessInfo.processInfo.physicalMemory) }

    var largestSide: Int { self == .high ? 1024 : 768 }
    var label: String { self == .high ? "pictures up to 1024 x 1024, kept ready between pictures" : "pictures up to 768 x 768, memory freed after each picture" }
}

/// One file of the model, as listed by the model's page.
struct RemoteModelFile: Equatable {
    let path: String
    let size: Int64
    let sha256: String?
}

enum BonsaiModel {
    static let repository = "prism-ml/bonsai-image-ternary-4B-mlx-2bit"
    static let folderName = "bonsai-image-4b"
    static let markerName = "satchel-complete.json"
    static let approximateBytes: Int64 = 3_888_274_639
    static var treeURL: URL { URL(string: "https://huggingface.co/api/models/\(repository)/tree/main?recursive=true")! }

    static func fileURL(_ path: String) -> URL? {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "?#")
        guard let encoded = path.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "https://huggingface.co/\(repository)/resolve/main/\(encoded)")
    }

    static func folder(in root: URL) -> URL { root.appendingPathComponent("Models").appendingPathComponent(folderName) }

    /// Files that are not needed to draw (the picture gallery of the model page, the page text).
    static func isNeeded(_ path: String) -> Bool {
        if path.hasPrefix("assets/") || path == ".gitattributes" || path == "README.md" { return false }
        return !path.contains("..") && !path.hasPrefix("/")
    }

    /// Reads the model page's file listing.
    static func parseTree(_ data: Data) -> [RemoteModelFile]? {
        guard let items = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        var files: [RemoteModelFile] = []
        for item in items {
            guard (item["type"] as? String) == "file", let path = item["path"] as? String, isNeeded(path) else { continue }
            let lfs = item["lfs"] as? [String: Any]
            let size = (lfs?["size"] as? NSNumber)?.int64Value ?? (item["size"] as? NSNumber)?.int64Value ?? 0
            let oid = lfs?["oid"] as? String
            files.append(RemoteModelFile(path: path, size: size, sha256: oid))
        }
        return files.isEmpty ? nil : files.sorted { $0.path < $1.path }
    }

    /// The files that must exist for drawing to work.
    static let requiredPaths = [
        "transformer-packed-mflux/diffusion_pytorch_model.safetensors",
        "transformer-packed-mflux/quantization_config.json",
        "transformer-packed-mflux/config.json",
        "vae/diffusion_pytorch_model.safetensors",
        "vae/config.json",
        "text_encoder-mlx-4bit/model.safetensors",
        "text_encoder-mlx-4bit/config.json",
    ]

    /// True when a finished download left its marker and every file listed in it is still there at the right size.
    static func isComplete(folder: URL) -> Bool {
        let markerURL = folder.appendingPathComponent(markerName)
        guard let data = try? Data(contentsOf: markerURL),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let listed = object["files"] as? [String: NSNumber] else { return false }
        for required in requiredPaths where listed[required] == nil { return false }
        for (path, size) in listed {
            let attributes = try? FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(path).path)
            guard let actual = (attributes?[.size] as? NSNumber)?.int64Value, actual == size.int64Value else { return false }
        }
        return true
    }

    static func bytesOnDisk(folder: URL) -> Int64 {
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in walker {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }
}

/// What to do with a file that may be partly downloaded.
enum DownloadPlan {
    case skip
    case resume(from: Int64)
    case restart

    static func decide(expected: Int64, existing: Int64?) -> DownloadPlan {
        guard let existing = existing, existing > 0 else { return .restart }
        if expected > 0 && existing == expected { return .skip }
        if expected > 0 && existing > expected { return .restart }
        return .resume(from: existing)
    }
}

/// Downloads one file to disk, carrying on from a partly downloaded copy when the server allows it.
final class ResumableFileDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var session: URLSession?
    private var handle: FileHandle?
    private var written: Int64 = 0
    private var startOffset: Int64 = 0
    private var failure: Error?
    private let onBytes: @Sendable (Int64) -> Void

    /// `onBytes` receives the number of bytes added to disk each time more arrive.
    init(onBytes: @escaping @Sendable (Int64) -> Void) { self.onBytes = onBytes }

    func download(from url: URL, to part: URL, resumeFrom offset: Int64) async throws {
        try await withCheckedThrowingContinuation { (next: CheckedContinuation<Void, Error>) in
            lock.lock()
            continuation = next
            startOffset = offset
            written = 0
            lock.unlock()
            var request = URLRequest(url: url, timeoutInterval: 60)
            if offset > 0 { request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range") }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 60
            let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
            lock.lock(); self.session = session; self.partURL = part; lock.unlock()
            session.dataTask(with: request).resume()
        }
    }

    private var partURL = URL(fileURLWithPath: "/dev/null")

    func cancel() {
        lock.lock(); let active = session; lock.unlock()
        active?.invalidateAndCancel()
        finish(.failure(CancellationError()))
    }

    private func finish(_ result: Result<Void, Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        let fileHandle = handle
        handle = nil
        let active = session
        session = nil
        lock.unlock()
        try? fileHandle?.close()
        active?.finishTasksAndInvalidate()
        guard let pending = pending else { return }
        switch result {
        case .success: pending.resume()
        case .failure(let error): pending.resume(throwing: error)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 || code == 206 else {
            finish(.failure(NSError(domain: "Satchel", code: code, userInfo: [NSLocalizedDescriptionKey: "The download server answered with code \(code)."])))
            completionHandler(.cancel)
            return
        }
        do {
            let manager = FileManager.default
            lock.lock(); let part = partURL; let offset = startOffset; lock.unlock()
            if code == 200 || offset == 0 {
                // the server sent the whole file, so start the partial file again
                manager.createFile(atPath: part.path, contents: nil)
                lock.lock(); startOffset = 0; lock.unlock()
            } else if !manager.fileExists(atPath: part.path) {
                manager.createFile(atPath: part.path, contents: nil)
            }
            let opened = try FileHandle(forWritingTo: part)
            try opened.seekToEnd()
            lock.lock(); handle = opened; lock.unlock()
            completionHandler(.allow)
        } catch {
            finish(.failure(error))
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock(); let opened = handle; lock.unlock()
        do {
            try opened?.write(contentsOf: data)
            onBytes(Int64(data.count))
        } catch {
            session.invalidateAndCancel()
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error { finish(.failure(error)) } else { finish(.success(())) }
    }
}

/// Downloads the whole model, file by file, and writes a marker when everything is there and checked.
final class BonsaiDownloader: @unchecked Sendable {
    private let lock = NSLock()
    private var current: ResumableFileDownload?
    private var cancelled = false

    func cancel() {
        lock.lock(); cancelled = true; let active = current; lock.unlock()
        active?.cancel()
    }

    private var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }

    /// `progress` gets (bytes finished, bytes in total, name of the file in progress).
    func run(into folder: URL, progress: @escaping @Sendable (Int64, Int64, String) -> Void) async throws {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try? manager.removeItem(at: folder.appendingPathComponent(BonsaiModel.markerName))

        var request = URLRequest(url: BonsaiModel.treeURL, timeoutInterval: 30)
        request.setValue("Satchel/\(AppVersion.current)", forHTTPHeaderField: "User-Agent")
        let (listing, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let files = BonsaiModel.parseTree(listing) else {
            throw NSError(domain: "Satchel", code: 1, userInfo: [NSLocalizedDescriptionKey: "The model's file list could not be read from Hugging Face. Try again later."])
        }
        for required in BonsaiModel.requiredPaths where !files.contains(where: { $0.path == required }) {
            throw NSError(domain: "Satchel", code: 2, userInfo: [NSLocalizedDescriptionKey: "The model on Hugging Face has changed (\(required) is missing), so Satchel cannot use it yet."])
        }
        let total = files.reduce(Int64(0)) { $0 + $1.size }
        let free = (try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? Int64.max
        let alreadyThere = BonsaiModel.bytesOnDisk(folder: folder)
        if free < total - alreadyThere + 500_000_000 {
            throw NSError(domain: "Satchel", code: 3, userInfo: [NSLocalizedDescriptionKey: "Not enough free space. The picture model needs about \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)) in your Satchel Data folder."])
        }

        var finished: Int64 = 0
        var listed: [String: Int64] = [:]
        for file in files {
            if isCancelled { throw CancellationError() }
            guard let url = BonsaiModel.fileURL(file.path) else { continue }
            let target = folder.appendingPathComponent(file.path)
            let part = target.appendingPathExtension("part")
            try manager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)

            func size(of url: URL) -> Int64? {
                (try? manager.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
            }
            // a finished file from an earlier try
            if let have = size(of: target), file.size > 0, have == file.size {
                if let wanted = file.sha256, try EngineSetup.sha256(of: target) != wanted {
                    try? manager.removeItem(at: target)
                } else {
                    finished += file.size
                    listed[file.path] = file.size
                    progress(finished, total, file.path)
                    continue
                }
            }
            try? manager.removeItem(at: target)

            var attempt = 0
            while true {
                attempt += 1
                let plan = DownloadPlan.decide(expected: file.size, existing: size(of: part))
                var offset: Int64 = 0
                switch plan {
                case .skip: offset = file.size
                case .resume(let from): offset = from
                case .restart: try? manager.removeItem(at: part)
                }
                let base = finished
                if offset < file.size || file.size == 0 {
                    let counter = ByteCounter(start: offset)
                    let job = ResumableFileDownload(onBytes: { added in
                        let now = counter.add(added)
                        progress(base + now, total, file.path)
                    })
                    lock.lock(); current = job; lock.unlock()
                    do {
                        try await job.download(from: url, to: part, resumeFrom: offset)
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        if isCancelled { throw CancellationError() }
                        if attempt >= 6 { throw error }
                        try await Task.sleep(nanoseconds: UInt64(min(attempt, 5)) * 2_000_000_000)
                        continue
                    }
                }
                guard let have = size(of: part), file.size == 0 || have == file.size else {
                    if attempt >= 6 { throw NSError(domain: "Satchel", code: 4, userInfo: [NSLocalizedDescriptionKey: "\(file.path) did not download completely. Press Download again to carry on."]) }
                    continue
                }
                if let wanted = file.sha256, try EngineSetup.sha256(of: part) != wanted {
                    try? manager.removeItem(at: part)
                    if attempt >= 3 { throw NSError(domain: "Satchel", code: 5, userInfo: [NSLocalizedDescriptionKey: "\(file.path) is damaged (its checksum does not match). Press Download to fetch it again."]) }
                    continue
                }
                try manager.moveItem(at: part, to: target)
                listed[file.path] = have
                finished += have
                progress(finished, total, file.path)
                break
            }
        }
        let marker: [String: Any] = ["model": BonsaiModel.repository, "files": listed]
        let data = try JSONSerialization.data(withJSONObject: marker, options: [.sortedKeys])
        try data.write(to: folder.appendingPathComponent(BonsaiModel.markerName), options: .atomic)
    }
}

/// A counter that can be updated from the download's background thread.
final class ByteCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Int64
    init(start: Int64) { value = start }
    func add(_ amount: Int64) -> Int64 { lock.lock(); defer { lock.unlock() }; value += amount; return value }
}

/// One line the helper program printed.
enum ImageHelperEvent: Equatable {
    case ready
    case loading(String)
    case step(Int, Int)
    case done(String)
    case failed(String)

    static func parse(_ line: String) -> ImageHelperEvent? {
        guard let data = line.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let kind = object["event"] as? String else { return nil }
        switch kind {
        case "ready": return .ready
        case "loading": return .loading((object["text"] as? String) ?? "")
        case "step":
            guard let step = (object["step"] as? NSNumber)?.intValue, let total = (object["total"] as? NSNumber)?.intValue else { return nil }
            return .step(step, total)
        case "done": return .done((object["path"] as? String) ?? "")
        case "error": return .failed((object["text"] as? String) ?? "The picture helper stopped.")
        default: return nil
        }
    }

    /// Cuts bytes from the helper into whole lines.
    struct LineSplitter {
        private var buffer = Data()
        mutating func add(_ data: Data) -> [String] {
            buffer.append(data)
            var lines: [String] = []
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = buffer[buffer.startIndex..<newline]
                buffer = Data(buffer[buffer.index(after: newline)...])
                if let text = String(data: line, encoding: .utf8), !text.trimmingCharacters(in: .whitespaces).isEmpty { lines.append(text) }
            }
            return lines
        }
    }
}

enum ImageHelperLocator {
    /// The helper lives inside the app, in Contents/Helpers.
    static var helperURL: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/satchel-draw")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }
}

/// A running helper program. In "high" mode it is kept between pictures; in "low" mode it ends after one picture.
final class ImageHelperSession: @unchecked Sendable {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let lock = NSLock()
    private var splitter = ImageHelperEvent.LineSplitter()
    private var listener: (@Sendable (ImageHelperEvent) -> Void)?
    private(set) var isRunning = false
    let mode: ImageMemoryMode

    init(executable: URL, modelFolder: URL, mode: ImageMemoryMode, cacheFolder: URL) throws {
        self.mode = mode
        process.executableURL = executable
        process.currentDirectoryURL = executable.deletingLastPathComponent()
        process.arguments = ["--model", modelFolder.path, "--mode", mode.rawValue] + (mode == .low ? ["--once"] : [])
        var environment = ProcessInfo.processInfo.environment
        try? FileManager.default.createDirectory(at: cacheFolder, withIntermediateDirectories: true)
        environment["HF_HOME"] = cacheFolder.path
        environment["HF_HUB_OFFLINE"] = "1"
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self = self else { return }
            if data.isEmpty { handle.readabilityHandler = nil; self.ended(); return }
            self.lock.lock()
            let lines = self.splitter.add(data)
            let target = self.listener
            self.lock.unlock()
            for line in lines { if let event = ImageHelperEvent.parse(line) { target?(event) } }
        }
        process.terminationHandler = { [weak self] _ in self?.ended() }
        try process.run()
        isRunning = true
    }

    private func ended() {
        lock.lock()
        let wasRunning = isRunning
        isRunning = false
        let target = listener
        lock.unlock()
        if wasRunning { target?(.failed("The picture helper stopped before it finished.")) }
    }

    /// Sends one request and returns when the helper reports the picture or an error.
    func render(prompt: String, width: Int, height: Int, steps: Int, seed: UInt64?, outputPath: String, careful: Bool = false,
                onEvent: @escaping @Sendable (ImageHelperEvent) -> Void) async -> ImageHelperEvent {
        await withCheckedContinuation { (next: CheckedContinuation<ImageHelperEvent, Never>) in
            let resumed = ByteCounter(start: 0)
            let finish: @Sendable (ImageHelperEvent) -> Void = { event in
                if resumed.add(1) == 1 { next.resume(returning: event) }
            }
            lock.lock()
            listener = { event in
                onEvent(event)
                switch event {
                case .done, .failed: finish(event)
                default: break
                }
            }
            lock.unlock()
            var request: [String: Any] = ["id": UUID().uuidString, "prompt": prompt, "width": width, "height": height, "steps": steps, "out": outputPath, "tiling": careful ? "careful" : "off"]
            if let seed = seed { request["seed"] = NSNumber(value: seed) }
            guard var data = try? JSONSerialization.data(withJSONObject: request, options: [.sortedKeys]) else {
                finish(.failed("The picture request could not be prepared."))
                return
            }
            data.append(0x0A)
            do { try input.fileHandleForWriting.write(contentsOf: data) } catch {
                finish(.failed("The picture helper is not running."))
            }
        }
    }

    func stop() {
        lock.lock(); isRunning = false; listener = nil; lock.unlock()
        output.fileHandleForReading.readabilityHandler = nil
        if process.isRunning { process.terminate() }
    }
}

/// State shown in Settings.
struct BonsaiStatus: Equatable {
    enum Phase: Equatable { case notDownloaded, downloading, ready, failed(String) }
    var phase: Phase = .notDownloaded
    var fraction: Double = 0
    var detail = ""
}

/// Lets progress callbacks that arrive many times a second update the screen only a few times a second.
final class ProgressGate: @unchecked Sendable {
    private let lock = NSLock()
    private var last = Date.distantPast
    func shouldFire() -> Bool {
        lock.lock(); defer { lock.unlock() }
        let now = Date()
        if now.timeIntervalSince(last) < 0.3 { return false }
        last = now
        return true
    }
}

struct BonsaiSettingsBlock: View {
    @EnvironmentObject var app: AppModel
    @State private var confirmDelete = false

    private var memory: ImageMemoryMode { ImageMemoryMode.current }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LF("Bonsai is a small picture model that runs inside Satchel. No other app is needed. It is a one-time download of about %@ from Hugging Face, kept in your Satchel Data folder. This Mac has %lld GB of memory, so Satchel makes %@.", ByteCountFormatter.string(fromByteCount: BonsaiModel.approximateBytes, countStyle: .file), app.physicalMemoryGB, memory.label))
                .font(.system(size: 10)).foregroundStyle(Brand.muted)
            switch app.bonsai.phase {
            case .notDownloaded:
                Button("Download the picture model") { app.startBonsaiDownload() }
                    .buttonStyle(.borderedProminent).tint(Brand.accent).foregroundStyle(Brand.buttonText)
            case .downloading:
                ProgressView(value: app.bonsai.fraction).tint(Brand.accent)
                HStack {
                    Text(app.bonsai.detail).font(.system(size: 10)).foregroundStyle(Brand.muted)
                    Spacer()
                    Button("Pause") { app.cancelBonsaiDownload() }.buttonStyle(.bordered)
                }
            case .ready:
                HStack(spacing: 10) {
                    Label("Ready", systemImage: "checkmark.circle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.accent)
                    Spacer()
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([app.bonsaiFolder]) }.buttonStyle(.bordered)
                    Button("Delete the picture model") { confirmDelete = true }.buttonStyle(.bordered)
                }
            case .failed(let text):
                Text(text).font(.system(size: 11)).foregroundStyle(Color.orange)
                Button("Try again") { app.startBonsaiDownload() }.buttonStyle(.bordered)
            }
            if ImageHelperLocator.helperURL == nil {
                Text("This copy of Satchel does not include the picture helper, so it cannot draw yet. Download the app from the releases page.")
                    .font(.system(size: 10)).foregroundStyle(Color.orange)
            }
            Text("A paused or interrupted download carries on from where it stopped. Pictures are saved in the Generated folder.")
                .font(.system(size: 10)).foregroundStyle(Brand.muted)
        }
        .onAppear { app.refreshBonsaiStatus() }
        .confirmationDialog("Delete the picture model?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { app.deleteBonsaiModel() }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("This removes the downloaded model from your Satchel Data folder. Your pictures in the Generated folder stay. You can download it again later.")
        }
    }
}
