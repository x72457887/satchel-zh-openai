// Satchel · Updater.swift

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

enum AppVersion {
    static var current: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
    }

    static func parts(_ version: String) -> [Int] {
        var text = version.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        if let cut = text.firstIndex(where: { $0 == "-" || $0 == "+" }) { text = String(text[..<cut]) }
        return text.split(separator: ".").map { Int($0) ?? 0 }
    }

    /// -1 when `a` is older than `b`, 1 when newer, 0 when the same.
    static func compare(_ a: String, _ b: String) -> Int {
        let left = parts(a), right = parts(b)
        for index in 0..<max(left.count, right.count) {
            let x = index < left.count ? left[index] : 0
            let y = index < right.count ? right[index] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }
}

enum ReleaseNotes {
    /// The part of a changelog that belongs to one version: the lines under "## 1.2.0" up to the next "## " heading.
    static func section(for version: String, in changelog: String) -> String? {
        var collected: [String] = []
        var inside = false
        for line in changelog.components(separatedBy: "\n") {
            if line.hasPrefix("## ") {
                if inside { break }
                let title = line.dropFirst(3).trimmingCharacters(in: CharacterSet(charactersIn: "[] vV"))
                let first = title.split(separator: " ").first.map(String.init) ?? title
                if !first.isEmpty && AppVersion.compare(first, version) == 0 { inside = true }
                continue
            }
            if inside { collected.append(line) }
        }
        let text = collected.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return inside && !text.isEmpty ? text : nil
    }

    /// The notes for this version, read from the changelog packed inside the app.
    static func bundled(for version: String = AppVersion.current) -> String? {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return section(for: version, in: text)
    }
}

struct ReleaseInfo: Equatable {
    let version: String
    let notes: String
    let zipURL: URL
    let checksumURL: URL?
    let pageURL: URL?
}

enum UpdateFeed {
    /// Reads GitHub's "latest release" answer. Only https links on github.com are accepted.
    static func parse(_ data: Data) -> ReleaseInfo? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let tag = object["tag_name"] as? String else { return nil }
        let assets = (object["assets"] as? [[String: Any]]) ?? []
        func link(_ name: String) -> URL? {
            guard let asset = assets.first(where: { ($0["name"] as? String) == name }),
                  let text = asset["browser_download_url"] as? String,
                  let url = URL(string: text), url.scheme == "https", url.host == "github.com" else { return nil }
            return url
        }
        guard let zip = link("Satchel-arm64.zip") else { return nil }
        var version = tag
        if version.hasPrefix("v") || version.hasPrefix("V") { version.removeFirst() }
        let page = (object["html_url"] as? String).flatMap(URL.init(string:))
        return ReleaseInfo(version: version, notes: (object["body"] as? String) ?? "",
                           zipURL: zip, checksumURL: link("Satchel-arm64.zip.sha256"), pageURL: page)
    }
}

@MainActor
final class UpdateModel: ObservableObject {
    static let shared = UpdateModel()
    /// The GitHub repository releases are read from.
    static let repository = "art-ship-it/satchel"

    enum Phase: Equatable {
        case idle
        case checking
        case upToDate
        case available(ReleaseInfo)
        case working(String)
        case failed(String)
    }

    @Published var phase: Phase = .idle
    /// A sheet is shown for this: either what is new in the version just installed, or an update that is ready.
    @Published var showWhatsNew: String?
    @Published var showAvailable: ReleaseInfo?

    func check(announce: Bool = false) async {
        if case .working = phase { return }
        phase = .checking
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest") else { phase = .idle; return }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Satchel/\(AppVersion.current)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                phase = .failed("GitHub could not give the latest version right now. Try again later.")
                return
            }
            guard let info = UpdateFeed.parse(data) else {
                phase = .failed("The latest release has no app to download yet.")
                return
            }
            if AppVersion.compare(info.version, AppVersion.current) > 0 {
                phase = .available(info)
                if announce { showAvailable = info }
            } else {
                phase = .upToDate
            }
        } catch {
            phase = .failed("Could not reach GitHub. Check your internet connection. (\(error.localizedDescription))")
        }
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func run(_ path: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run(); process.waitUntilExit(); return process.terminationStatus == 0 } catch { return false }
    }

    /// Downloads the new version, checks it, then quits Satchel. A small script swaps the app and opens the new one.
    /// The old app is kept in the Satchel Data folder under Backups, so it can be put back by hand.
    func install(_ info: ReleaseInfo, backupFolder: URL) async {
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension == "app" else {
            phase = .failed("This copy of Satchel is not running as an app, so it cannot update itself.")
            return
        }
        guard FileManager.default.isWritableFile(atPath: appURL.deletingLastPathComponent().path) else {
            phase = .failed("Satchel cannot replace itself in this folder because it is read-only. Download the new version from the releases page instead.")
            return
        }
        guard let checksumURL = info.checksumURL else {
            phase = .failed("This release has no checksum file, so it cannot be checked. Download it from the releases page instead.")
            return
        }
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("satchel-update-" + UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            phase = .working("Downloading Satchel \(info.version)…")
            let (downloaded, response) = try await URLSession.shared.download(from: info.zipURL)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.message("The download failed. Try again later.") }
            let zip = work.appendingPathComponent("Satchel.zip")
            try FileManager.default.moveItem(at: downloaded, to: zip)

            phase = .working("Checking the download…")
            let (sumData, _) = try await URLSession.shared.data(from: checksumURL)
            let wanted = String(decoding: sumData, as: UTF8.self).split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).first.map(String.init)?.lowercased() ?? ""
            let actual = try Self.sha256(of: zip)
            guard !wanted.isEmpty, wanted == actual else { throw UpdateError.message("The download is damaged (the checksum does not match). Nothing was changed. Try again.") }

            phase = .working("Unpacking…")
            let unpacked = work.appendingPathComponent("unpacked")
            guard Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, unpacked.path]) else { throw UpdateError.message("The download could not be unpacked.") }
            let newApp = unpacked.appendingPathComponent("Satchel.app")
            guard let bundle = Bundle(url: newApp),
                  bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
                  let newVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                  AppVersion.compare(newVersion, AppVersion.current) > 0 else {
                throw UpdateError.message("The download is not a newer Satchel, so nothing was changed.")
            }
            _ = Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", newApp.path])

            let backup = backupFolder.appendingPathComponent("Satchel-\(AppVersion.current).app")
            let script = work.appendingPathComponent("swap.sh")
            let text = """
            #!/bin/bash
            PID="$1"; NEW="$2"; DEST="$3"; BACKUP="$4"
            while kill -0 "$PID" 2>/dev/null; do sleep 0.5; done
            mkdir -p "$(dirname "$BACKUP")"
            rm -rf "$BACKUP"
            if ditto "$DEST" "$BACKUP" 2>/dev/null; then
              rm -rf "$DEST"
              if ditto "$NEW" "$DEST"; then
                open "$DEST"
                rm -rf "$(dirname "$(dirname "$NEW")")"
                exit 0
              fi
              rm -rf "$DEST"; ditto "$BACKUP" "$DEST"
            fi
            open "$DEST"
            exit 1
            """
            try text.write(to: script, atomically: true, encoding: .utf8)
            phase = .working("Restarting Satchel…")
            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
            launcher.arguments = ["-c", "nohup /bin/bash \"$0\" \"$@\" >/dev/null 2>&1 &", script.path,
                                  String(ProcessInfo.processInfo.processIdentifier), newApp.path, appURL.path, backup.path]
            try launcher.run()
            try? await Task.sleep(nanoseconds: 600_000_000)
            NSApplication.shared.terminate(nil)
        } catch let error as UpdateError {
            if case .message(let text) = error { phase = .failed(text) }
            try? FileManager.default.removeItem(at: work)
        } catch {
            phase = .failed("The update did not finish: \(error.localizedDescription). Nothing was changed.")
            try? FileManager.default.removeItem(at: work)
        }
    }

    private enum UpdateError: Error { case message(String) }
}

/// Small sheet listing what changed.
struct ReleaseNotesCard: View {
    let title: String
    let notes: String
    var primary: (label: String, action: () -> Void)?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(Brand.text)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(ReleaseNotesParser.blocks(notes).enumerated()), id: \.offset) { _, block in
                        switch block.kind {
                        case .heading:
                            Text(ReleaseNotesParser.inline(block.text))
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Brand.text)
                                .padding(.top, 8)
                        case .bullet:
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•").foregroundStyle(Brand.accent)
                                Text(ReleaseNotesParser.inline(block.text))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.system(size: 13)).foregroundStyle(Brand.text)
                        case .text:
                            Text(ReleaseNotesParser.inline(block.text))
                                .font(.system(size: 13)).foregroundStyle(Brand.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
            .frame(minHeight: 220, maxHeight: 460)
            HStack {
                Spacer()
                if let primary = primary {
                    Button(primary.label) { primary.action() }
                        .buttonStyle(.borderedProminent).tint(Brand.accent)
                }
                Button(L(primary == nil ? "Done" : "Later")) { close() }.buttonStyle(.bordered)
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(Brand.background)
    }
}

/// Turns the changelog text into headings, bullets and paragraphs so the sheet does not show raw markdown.
enum ReleaseNotesParser {
    enum Kind: Equatable { case heading, bullet, text }
    struct Block: Equatable { let kind: Kind; let text: String }

    static func blocks(_ notes: String) -> [Block] {
        var result: [Block] = []
        for raw in notes.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#") {
                let text = line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty { result.append(Block(kind: .heading, text: text)) }
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                result.append(Block(kind: .bullet, text: String(line.dropFirst(2))))
            } else {
                result.append(Block(kind: .text, text: line))
            }
        }
        return result
    }

    /// Bold, italics, `code` and links inside one line.
    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnly)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

/// Attached to the window: shows What's new after an update, and an optional update notice.
struct UpdateHost: ViewModifier {
    @EnvironmentObject var app: AppModel
    @ObservedObject private var updates = UpdateModel.shared

    func body(content: Content) -> some View {
        content
            .onChange(of: app.needsSetup) { _, needs in if !needs { app.markVersionSeen() } }
            .task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if app.needsSetup { return }
                if app.lastSeenVersion != AppVersion.current {
                    // A first-ever launch has nothing to compare with, so notes are only shown after a real update.
                    if !app.lastSeenVersion.isEmpty || app.settingsWereLoaded, let notes = ReleaseNotes.bundled() {
                        updates.showWhatsNew = notes
                    }
                    app.markVersionSeen()
                }
                if app.checkForUpdates && updates.showWhatsNew == nil { await updates.check(announce: true) }
            }
            .sheet(item: Binding(get: { updates.showWhatsNew.map { Note(text: $0) } },
                                 set: { if $0 == nil { updates.showWhatsNew = nil } })) { note in
                ReleaseNotesCard(title: "What's new in Satchel \(AppVersion.current)", notes: note.text, primary: nil) { updates.showWhatsNew = nil }
            }
            .sheet(item: Binding(get: { updates.showAvailable }, set: { updates.showAvailable = $0 })) { info in
                ReleaseNotesCard(title: "Satchel \(info.version) is ready",
                                 notes: info.notes.isEmpty ? "A new version is available." : info.notes,
                                 primary: ("Update now", {
                                     updates.showAvailable = nil
                                     Task { await updates.install(info, backupFolder: app.appBackupFolder) }
                                 }),
                                 close: { updates.showAvailable = nil })
            }
    }

    private struct Note: Identifiable { let text: String; var id: String { text } }
}

extension ReleaseInfo: Identifiable { var id: String { version } }

/// The "Updates" block in Settings.
struct UpdateSettingsBlock: View {
    @EnvironmentObject var app: AppModel
    @ObservedObject private var updates = UpdateModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("You are using Satchel \(AppVersion.current).").font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.text)
            Text("Satchel never looks for updates by itself unless you switch that on below. Checking contacts github.com only and sends nothing about you.")
                .font(.system(size: 11)).foregroundStyle(Brand.muted)
            HStack(spacing: 10) {
                Button("Check for updates") { Task { await updates.check() } }.buttonStyle(.bordered)
                    .disabled(updates.phase == .checking)
                if case .available(let info) = updates.phase {
                    Button("Update to \(info.version)") { updates.showAvailable = info }
                        .buttonStyle(.borderedProminent).tint(Brand.accent)
                }
                Button("What's new in this version") { updates.showWhatsNew = ReleaseNotes.bundled() ?? "No notes were found for this version." }
                    .buttonStyle(.bordered)
            }
            switch updates.phase {
            case .checking: Text("Checking…").font(.system(size: 11)).foregroundStyle(Brand.muted)
            case .upToDate: Text("You have the newest version.").font(.system(size: 11)).foregroundStyle(Brand.muted)
            case .available(let info): Text("Satchel \(info.version) is available.").font(.system(size: 11)).foregroundStyle(Brand.accent)
            case .working(let text): Text(text).font(.system(size: 11)).foregroundStyle(Brand.muted)
            case .failed(let text): Text(text).font(.system(size: 11)).foregroundStyle(Color.orange)
            case .idle: EmptyView()
            }
            Toggle(isOn: Binding(get: { app.checkForUpdates }, set: { app.checkForUpdates = $0; app.saveSettings() })) {
                Text("Check for updates when Satchel opens").font(.system(size: 12))
            }.toggleStyle(.switch)
            Text("Updating keeps a copy of the old app in your Satchel Data folder, under Backups. Your chats, memory and settings are not touched.")
                .font(.system(size: 11)).foregroundStyle(Brand.muted)
        }
    }
}
