// Satchel · Setup.swift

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

// Storage location, downloads and the voice installer used by the first-run setup.

/// Where Satchel keeps everything: chats, memory, models, settings and the engine.
enum WorkspaceLocation {
    static let folderName = "Satchel Data"
    static let defaultsKey = "satchel.workspacePath"
    static let placeholder = URL(fileURLWithPath: "/var/empty/satchel-not-set-up")

    /// When Satchel itself is running from an external drive, its data lives on that same drive.
    /// Nothing about the location then needs to be remembered on this Mac.
    static func fromAppLocation() -> URL? {
        let parts = Bundle.main.bundleURL.standardizedFileURL.pathComponents
        guard parts.count > 3, parts[1] == "Volumes" else { return nil }
        let volume = "/Volumes/" + parts[2]
        // A disk image or any read-only volume cannot hold the data.
        guard FileManager.default.isWritableFile(atPath: volume) else { return nil }
        return URL(fileURLWithPath: volume).appendingPathComponent(folderName)
    }

    /// The location chosen in setup, remembered as one small preference on this Mac.
    static func saved() -> URL? {
        guard let path = UserDefaults.standard.string(forKey: defaultsKey), !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path)
    }

    static func save(_ url: URL) {
        UserDefaults.standard.set(url.path, forKey: defaultsKey)
    }

    static func forgetSaved() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    /// Plain folder inside the user's Library. It needs no permission prompts.
    static var macDefault: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Satchel")
    }
}

/// A volume the user could keep Satchel on.
struct DriveInfo: Identifiable, Hashable {
    let url: URL
    let name: String
    let freeBytes: Int64
    let isInternal: Bool
    var id: String { url.path }
    var freeText: String {
        ByteCountFormatter.string(fromByteCount: freeBytes, countStyle: .file) + " free"
    }
}

struct SetupModelChoice: Identifiable {
    let id: String
    let title: String
    let note: String
    let size: String
}

/// Downloads one file and reports progress. Used for the engine.
final class DownloadWithProgress: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var session: URLSession?
    private var destination = URL(fileURLWithPath: "/dev/null")
    private let onProgress: @Sendable (Double) -> Void

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func download(from url: URL, to destination: URL) async throws {
        try await withCheckedThrowingContinuation { (next: CheckedContinuation<Void, Error>) in
            lock.lock()
            self.continuation = next
            self.destination = destination
            let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
            self.session = session
            lock.unlock()
            session.downloadTask(with: url).resume()
        }
    }

    func cancel() {
        session?.invalidateAndCancel()
        finish(.failure(CancellationError()))
    }

    private func finish(_ result: Result<Void, Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        let activeSession = session
        session = nil
        lock.unlock()
        activeSession?.finishTasksAndInvalidate()
        guard let pending = pending else { return }
        switch result {
        case .success: pending.resume()
        case .failure(let error): pending.resume(throwing: error)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress(min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            finish(.failure(NSError(domain: "Satchel", code: status, userInfo: [NSLocalizedDescriptionKey: "The download server answered with code \(status)."])))
            return
        }
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
            finish(.success(()))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error { finish(.failure(error)) }
    }
}

/// The engine is Ollama, downloaded from its official GitHub release and checked against the published checksum.
enum EngineSetup {
    static let downloadURL = URL(string: "https://github.com/ollama/ollama/releases/latest/download/ollama-darwin.tgz")!
    static let checksumURL = URL(string: "https://github.com/ollama/ollama/releases/latest/download/sha256sum.txt")!
    static let archiveName = "ollama-darwin.tgz"

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// The published checksum for the macOS archive, or nil if it could not be fetched.
    static func expectedChecksum() async -> String? {
        var request = URLRequest(url: checksumURL)
        request.timeoutInterval = 30
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.split(whereSeparator: { $0.isNewline }) {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "*" })
            if parts.count >= 2, parts[1] == Substring(archiveName) { return String(parts[0]).lowercased() }
        }
        return nil
    }

    /// Finds the engine program inside an unpacked archive.
    static func findProgram(in folder: URL) -> URL? {
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else { return nil }
        var best: URL?
        for case let item as URL in walker where item.lastPathComponent == "ollama" {
            let isFile = (try? item.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            guard isFile else { continue }
            if best == nil || item.pathComponents.count < best!.pathComponents.count { best = item }
        }
        return best
    }
}
