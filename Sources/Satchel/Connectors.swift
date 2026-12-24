// Satchel · Connectors.swift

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

/// More connections (Satchel 1.6): Apple Reminders, Contacts and Notes, a folder of Markdown notes (for example an
/// Obsidian vault), Notion, Todoist, and connectors you describe yourself.
/// Like the GitHub and Google connections, every one is built into Satchel and is off until you switch it on. Nothing is
/// downloaded or installed, and no one else's code runs. Anything that reads is shown in the action list, and anything that
/// changes something is shown to you and needs your approval every single time.

// MARK: settings

/// A web service the person describes themselves, for example Home Assistant on their own network.
struct CustomConnector: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String = ""
    var baseURL: String = ""
    /// "bearer", "header" or "none"
    var auth: String = "bearer"
    var headerName: String = ""
    var token: String = ""
    var allowChanges: Bool = false

    private enum CodingKeys: String, CodingKey { case id, name, baseURL, auth, headerName, token, allowChanges }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        auth = try c.decodeIfPresent(String.self, forKey: .auth) ?? "bearer"
        headerName = try c.decodeIfPresent(String.self, forKey: .headerName) ?? ""
        token = try c.decodeIfPresent(String.self, forKey: .token) ?? ""
        allowChanges = try c.decodeIfPresent(Bool.self, forKey: .allowChanges) ?? false
    }

    /// The name the model uses to pick this connector. Letters, digits and spaces only.
    var label: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Why this connector cannot be used yet, or nil when it is ready.
    var problem: String? {
        if label.isEmpty { return "Give it a name." }
        if let reason = ConnectorURL.problem(withBase: baseURL) { return reason }
        if auth == "header" && !ConnectorURL.validHeaderName(headerName) { return "The header name may only use letters, digits, hyphens and underscores." }
        if auth != "none" && token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Add the token." }
        if token.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) }) { return "The token may not contain line breaks." }
        return nil
    }
}

struct ConnectorConfig: Codable, Equatable {
    var reminders = false
    var contacts = false
    var notes = false
    var vault = false
    var vaultPath = ""
    var notion = false
    var notionToken = ""
    var todoist = false
    var todoistToken = ""
    var custom: [CustomConnector] = []

    private enum CodingKeys: String, CodingKey { case reminders, contacts, notes, vault, vaultPath, notion, notionToken, todoist, todoistToken, custom }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reminders = try c.decodeIfPresent(Bool.self, forKey: .reminders) ?? false
        contacts = try c.decodeIfPresent(Bool.self, forKey: .contacts) ?? false
        notes = try c.decodeIfPresent(Bool.self, forKey: .notes) ?? false
        vault = try c.decodeIfPresent(Bool.self, forKey: .vault) ?? false
        vaultPath = try c.decodeIfPresent(String.self, forKey: .vaultPath) ?? ""
        notion = try c.decodeIfPresent(Bool.self, forKey: .notion) ?? false
        notionToken = try c.decodeIfPresent(String.self, forKey: .notionToken) ?? ""
        todoist = try c.decodeIfPresent(Bool.self, forKey: .todoist) ?? false
        todoistToken = try c.decodeIfPresent(String.self, forKey: .todoistToken) ?? ""
        custom = try c.decodeIfPresent([CustomConnector].self, forKey: .custom) ?? []
    }

    var vaultReady: Bool { vault && !vaultPath.trimmingCharacters(in: .whitespaces).isEmpty }
    var notionReady: Bool { notion && !notionToken.trimmingCharacters(in: .whitespaces).isEmpty }
    var todoistReady: Bool { todoist && !todoistToken.trimmingCharacters(in: .whitespaces).isEmpty }
    var readyCustom: [CustomConnector] { custom.filter { $0.problem == nil } }
}

/// A copy of the settings that any thread can read safely while a tool is running.
final class ConnectorStore: @unchecked Sendable {
    static let shared = ConnectorStore()
    private let lock = NSLock()
    private var value = ConnectorConfig()
    var config: ConnectorConfig {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set { lock.lock(); value = newValue; lock.unlock() }
    }
}

/// The settings screen's copy. It saves itself to Configuration/connectors.json, readable only by your Mac account.
/// The file holds the tokens, so it is never part of a backup.
final class ConnectorSettings: ObservableObject {
    static let shared = ConnectorSettings()
    private var fileURL: URL?
    private var loading = false

    @Published var config = ConnectorConfig() {
        didSet {
            ConnectorStore.shared.config = config
            if !loading && config != oldValue { save() }
        }
    }
    @Published var status = ""

    func load(from url: URL) {
        fileURL = url
        loading = true
        defer { loading = false }
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(ConnectorConfig.self, from: data) {
            config = saved
        } else {
            config = ConnectorConfig()
        }
    }

    private func save() {
        guard let url = fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(config).write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            status = "Could not save these settings: \(error.localizedDescription)"
        }
    }
}

// MARK: addresses for connectors you describe yourself

enum ConnectorURL {
    /// Plain http is only allowed for services on your own computer or network.
    static func isLocalHost(_ host: String) -> Bool {
        let h = host.lowercased()
        if h == "localhost" || h == "::1" || h.hasSuffix(".local") { return true }
        let parts = h.split(separator: ".").map { Int($0) }
        guard parts.count == 4, parts.allSatisfy({ $0 != nil && $0! >= 0 && $0! <= 255 }) else { return false }
        let a = parts[0]!, b = parts[1]!
        if a == 127 || a == 10 { return true }
        if a == 192 && b == 168 { return true }
        if a == 172 && b >= 16 && b <= 31 { return true }
        return false
    }

    static func problem(withBase text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Add the address." }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), let host = url.host, !host.isEmpty else {
            return "The address must look like https://example.com/api."
        }
        if url.user != nil || url.password != nil { return "Do not put a name or password inside the address. Use the token field." }
        if scheme == "https" { return nil }
        if scheme == "http" { return isLocalHost(host) ? nil : "Plain http is only allowed for services on your own computer or network. Use https." }
        return "The address must start with https://."
    }

    static func validHeaderName(_ text: String) -> Bool {
        let name = text.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= 60 else { return false }
        return name.unicodeScalars.allSatisfy { ($0.value >= 48 && $0.value <= 57) || ($0.value >= 65 && $0.value <= 90) || ($0.value >= 97 && $0.value <= 122) || $0 == "-" || $0 == "_" }
    }

    /// Builds the address for a request. The path is joined onto the connector's own address, and can never point at another website.
    static func endpoint(_ connector: CustomConnector, path: String, query: String) -> (url: URL?, problem: String?) {
        if let reason = problem(withBase: connector.baseURL) { return (nil, reason) }
        var path = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if path.contains("://") || path.hasPrefix("//") || path.contains("\\") { return (nil, "The path must be inside the connector, for example /states. It cannot be another website.") }
        if path.contains("?") || path.contains("#") { return (nil, "Put search options in the query field, not in the path.") }
        let pieces = path.split(separator: "/", omittingEmptySubsequences: true)
        if pieces.contains("..") || pieces.contains(".") { return (nil, "The path may not contain . or ..") }
        if !path.hasPrefix("/") { path = "/" + path }
        guard var parts = URLComponents(string: connector.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)) else { return (nil, "The connector's address is not valid.") }
        var base = parts.percentEncodedPath
        while base.hasSuffix("/") { base.removeLast() }
        let encodedPath = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        parts.percentEncodedPath = base + (encodedPath == "/" && !base.isEmpty ? "" : encodedPath)
        let cleanQuery = query.trimmingCharacters(in: CharacterSet(charactersIn: "?& \n"))
        parts.percentEncodedQuery = cleanQuery.isEmpty ? nil : cleanQuery.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "%").union(.urlQueryAllowed))
        let wantedHost = URL(string: connector.baseURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased()
        guard let url = parts.url, url.host?.lowercased() == wantedHost else {
            return (nil, "The path must be inside the connector.")
        }
        return (url, nil)
    }

    static func request(_ connector: CustomConnector, method: String, url: URL, body: String?) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let token = connector.token.trimmingCharacters(in: .whitespacesAndNewlines)
        switch connector.auth {
        case "bearer": request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        case "header": request.setValue(token, forHTTPHeaderField: connector.headerName.trimmingCharacters(in: .whitespaces))
        default: break
        }
        if let body = body, !body.isEmpty {
            request.httpBody = body.data(using: .utf8)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }
}

// MARK: a folder of Markdown notes

enum NotesVault {
    static let allowedExtensions: Set<String> = ["md", "markdown", "txt"]
    static let maxFileBytes = 2_000_000

    /// The real location of a path, following links. Works for a path that does not exist yet by resolving the part that does.
    private static func realURL(_ url: URL) -> URL {
        var existing = url.standardizedFileURL
        var tail: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path) && existing.path != "/" {
            tail.insert(existing.lastPathComponent, at: 0)
            existing = existing.deletingLastPathComponent()
        }
        var result = existing.resolvingSymlinksInPath()
        for part in tail { result.appendPathComponent(part) }
        return result
    }

    private static func rootURL(_ root: String) -> URL {
        realURL(URL(fileURLWithPath: (root.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath))
    }

    /// The real location of a path inside the notes folder, or nil if it would leave the folder (by .., a link, or a hidden folder).
    static func resolve(root: String, path: String) -> URL? {
        let base = rootURL(root)
        let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("/") || clean.hasPrefix("~") || clean.contains("\\") { return nil }
        let parts = clean.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if parts.contains(where: { $0 == ".." || $0 == "." || $0.hasPrefix(".") }) { return nil }
        let candidate = realURL(parts.reduce(base) { $0.appendingPathComponent($1) })
        if candidate.path == base.path || candidate.path.hasPrefix(base.path + "/") { return candidate }
        return nil
    }

    static func isNote(_ url: URL) -> Bool { allowedExtensions.contains(url.pathExtension.lowercased()) }

    private static func relative(_ url: URL, to root: String) -> String {
        let base = rootURL(root).path
        let path = realURL(url).path
        return path.hasPrefix(base + "/") ? String(path.dropFirst(base.count + 1)) : url.lastPathComponent
    }

    static func list(root: String, path: String) -> String {
        guard let folder = resolve(root: root, path: path) else { return "ERROR: that path is outside the notes folder." }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return "ERROR: there is no folder at that path."
        }
        let entries = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var lines: [String] = []
        for entry in entries {
            let directory = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if directory == true { lines.append(entry.lastPathComponent + "/") } else if isNote(entry) { lines.append(entry.lastPathComponent) }
        }
        if lines.isEmpty { return "Nothing to list here." }
        let shown = lines.prefix(80)
        return shown.joined(separator: "\n") + (lines.count > 80 ? "\n…and \(lines.count - 80) more." : "")
    }

    static func search(root: String, query: String) -> String {
        let words = query.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return "ERROR: no search words were given." }
        let base = rootURL(root)
        guard let walker = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return "ERROR: the notes folder could not be opened."
        }
        var hits: [String] = []
        var scanned = 0
        while let item = walker.nextObject() as? URL {
            guard isNote(item), realURL(item).path.hasPrefix(base.path + "/") else { continue }
            scanned += 1
            if scanned > 5000 || hits.count >= 15 { break }
            let size = (try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > maxFileBytes { continue }
            guard let data = try? Data(contentsOf: item), let text = String(data: data, encoding: .utf8) else { continue }
            let haystack = (item.lastPathComponent + "\n" + text).lowercased()
            guard words.allSatisfy({ haystack.contains($0) }) else { continue }
            var snippet = ""
            for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
                let lower = line.lowercased()
                if words.contains(where: { lower.contains($0) }) { snippet = String(line.trimmingCharacters(in: .whitespaces).prefix(160)); break }
            }
            hits.append("• " + relative(item, to: root) + (snippet.isEmpty ? "" : "\n    " + snippet))
        }
        if hits.isEmpty { return "No notes matched." }
        return hits.joined(separator: "\n") + (hits.count >= 15 ? "\n[showing the first 15]" : "")
    }

    static func read(root: String, path: String) -> String {
        guard let file = resolve(root: root, path: path), isNote(file) else { return "ERROR: give the path of a .md, .markdown or .txt note inside the notes folder." }
        guard FileManager.default.fileExists(atPath: file.path) else { return "ERROR: that note does not exist. Use vault_search or vault_list to find it." }
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size > maxFileBytes { return "ERROR: that note is too large to read." }
        guard let data = try? Data(contentsOf: file), let text = String(data: data, encoding: .utf8) else { return "ERROR: that note could not be read as text." }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty { return "The note is empty." }
        return body.count > 8000 ? String(body.prefix(8000)) + "\n[note shortened]" : body
    }

    /// mode "create" makes a new note and never replaces one. mode "append" adds to the end of a note, or makes it if it is new.
    static func add(root: String, path: String, text: String, mode: String) -> String {
        var path = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty, !path.hasSuffix("/") else { return "ERROR: give the note's path, for example Ideas/Trip.md." }
        if (path as NSString).pathExtension.isEmpty { path += ".md" }
        guard let file = resolve(root: root, path: path), isNote(file) else { return "ERROR: the note must be a .md, .markdown or .txt file inside the notes folder." }
        let exists = FileManager.default.fileExists(atPath: file.path)
        let append = mode.lowercased() == "append"
        if exists && !append { return "ERROR: that note already exists. Satchel never replaces a note. Use mode append to add to the end of it." }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if exists {
                let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
                let joiner = old.isEmpty || old.hasSuffix("\n") ? "" : "\n"
                try (old + joiner + "\n" + text + "\n").write(to: file, atomically: true, encoding: .utf8)
                return "Added to \(relative(file, to: root))."
            }
            try (text + "\n").write(to: file, atomically: true, encoding: .utf8)
            return "Created \(relative(file, to: root))."
        } catch {
            return "ERROR: " + error.localizedDescription
        }
    }
}

// MARK: Apple Notes (through AppleScript, with your permission)

enum AppleNotes {
    /// An AppleScript text value. Quotes and backslashes are escaped and line breaks become linefeeds.
    static func quote(_ text: String) -> String {
        let unified = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let lines = unified.components(separatedBy: "\n").map { line -> String in
            "\"" + line.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        return lines.joined(separator: " & linefeed & ")
    }

    static func html(title: String, text: String) -> String {
        func escape(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").map { "<div>" + (escape($0).isEmpty ? "<br>" : escape($0)) + "</div>" }
        return "<h1>" + escape(title) + "</h1>" + lines.joined()
    }

    static func searchScript(_ query: String) -> String {
        """
        tell application "Notes"
            set q to \(quote(query))
            set hits to (notes whose name contains q or plaintext contains q)
            set total to count of hits
            if total is 0 then return "No notes matched."
            set upper to total
            if upper > 15 then set upper to 15
            set out to ""
            repeat with i from 1 to upper
                set n to item i of hits
                set out to out & (name of n) & " | " & (name of container of n) & linefeed
            end repeat
            if total > 15 then set out to out & "[showing the first 15 of " & total & "]"
            return out
        end tell
        """
    }

    static func readScript(_ title: String) -> String {
        """
        tell application "Notes"
            set t to \(quote(title))
            set matches to (notes whose name is t)
            if (count of matches) is 0 then set matches to (notes whose name contains t)
            if (count of matches) is 0 then return "ERROR: no note has that title."
            set n to item 1 of matches
            return (name of n) & linefeed & linefeed & (plaintext of n)
        end tell
        """
    }

    static func addScript(title: String, text: String, folder: String) -> String {
        let body = quote(html(title: title, text: text))
        let make = folder.trimmingCharacters(in: .whitespaces).isEmpty
            ? "make new note with properties {name:\(quote(title)), body:\(body)}"
            : "make new note at folder \(quote(folder.trimmingCharacters(in: .whitespaces))) with properties {name:\(quote(title)), body:\(body)}"
        return """
        tell application "Notes"
            \(make)
            return "Added the note."
        end tell
        """
    }
}

// MARK: Apple Reminders and Contacts (through the macOS permission prompts)

enum AppleReminders {
    private static func access(_ store: EKEventStore) async -> String? {
        guard Bundle.main.infoDictionary?["NSRemindersFullAccessUsageDescription"] != nil else {
            return "ERROR: this app was installed without Reminders permission text. Run the installer script again, then reopen the app."
        }
        do {
            let granted = try await store.requestFullAccessToReminders()
            return granted ? nil : "ERROR: Reminders access was not allowed. The user can allow it under System Settings, Privacy & Security, Reminders."
        } catch {
            return "ERROR: Reminders access failed: \(error.localizedDescription)"
        }
    }

    private static func fetch(_ store: EKEventStore, lists: [EKCalendar]?) async -> [EKReminder] {
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: lists)
        return await withCheckedContinuation { (continuation: CheckedContinuation<[EKReminder], Never>) in
            store.fetchReminders(matching: predicate) { continuation.resume(returning: $0 ?? []) }
        }
    }

    private static func line(_ reminder: EKReminder) -> String {
        var text = "• " + (reminder.title ?? "Untitled")
        if let list = reminder.calendar?.title { text += " (" + list + ")" }
        if let parts = reminder.dueDateComponents, let date = Calendar.current.date(from: parts) {
            let formatter = DateFormatter()
            formatter.dateFormat = parts.hour != nil ? "EEE d MMM HH:mm" : "EEE d MMM"
            text += " — due " + formatter.string(from: date)
        }
        return text
    }

    static func list(listName: String) async -> String {
        let store = EKEventStore()
        if let problem = await access(store) { return problem }
        var lists: [EKCalendar]? = nil
        let wanted = listName.trimmingCharacters(in: .whitespaces)
        if !wanted.isEmpty {
            let found = store.calendars(for: .reminder).filter { $0.title.caseInsensitiveCompare(wanted) == .orderedSame }
            if found.isEmpty { return "ERROR: there is no Reminders list called “\(wanted)”. The lists are: " + store.calendars(for: .reminder).map { $0.title }.joined(separator: ", ") + "." }
            lists = found
        }
        let reminders = await fetch(store, lists: lists)
        if reminders.isEmpty { return "No open reminders." }
        let sorted = reminders.sorted { (a, b) in
            let da = a.dueDateComponents.flatMap { Calendar.current.date(from: $0) } ?? .distantFuture
            let db = b.dueDateComponents.flatMap { Calendar.current.date(from: $0) } ?? .distantFuture
            return da < db
        }
        var lines = sorted.prefix(40).map(line)
        if sorted.count > 40 { lines.append("…and \(sorted.count - 40) more.") }
        return lines.joined(separator: "\n")
    }

    static func add(title: String, listName: String, due: String, notes: String) async -> String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return "ERROR: a reminder needs a title." }
        let store = EKEventStore()
        if let problem = await access(store) { return problem }
        let reminder = EKReminder(eventStore: store)
        reminder.title = name
        if !notes.isEmpty { reminder.notes = notes }
        let wanted = listName.trimmingCharacters(in: .whitespaces)
        if wanted.isEmpty {
            guard let fallback = store.defaultCalendarForNewReminders() else { return "ERROR: Reminders has no list to add to." }
            reminder.calendar = fallback
        } else {
            guard let found = store.calendars(for: .reminder).first(where: { $0.title.caseInsensitiveCompare(wanted) == .orderedSame }) else {
                return "ERROR: there is no Reminders list called “\(wanted)”. The lists are: " + store.calendars(for: .reminder).map { $0.title }.joined(separator: ", ") + "."
            }
            reminder.calendar = found
        }
        let dueText = due.trimmingCharacters(in: .whitespaces)
        if !dueText.isEmpty {
            guard let date = ActionTools.parseDate(dueText) else { return "ERROR: the due date must look like 2026-12-24 or 2026-12-24T09:00." }
            let timeGiven = dueText.count > 10
            reminder.dueDateComponents = Calendar.current.dateComponents(timeGiven ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day], from: date)
        }
        do {
            try store.save(reminder, commit: true)
            return "Added the reminder “\(name)” to \(reminder.calendar.title)."
        } catch {
            return "ERROR: the reminder could not be saved: \(error.localizedDescription)"
        }
    }

    static func complete(title: String) async -> String {
        let wanted = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return "ERROR: say which reminder to tick off." }
        let store = EKEventStore()
        if let problem = await access(store) { return problem }
        let all = await fetch(store, lists: nil)
        var matches = all.filter { ($0.title ?? "").caseInsensitiveCompare(wanted) == .orderedSame }
        if matches.isEmpty { matches = all.filter { ($0.title ?? "").localizedCaseInsensitiveContains(wanted) } }
        if matches.isEmpty { return "ERROR: no open reminder matches “\(wanted)”." }
        if matches.count > 1 { return "ERROR: \(matches.count) reminders match. Use the full title of one of these:\n" + matches.prefix(10).map(line).joined(separator: "\n") }
        let reminder = matches[0]
        reminder.isCompleted = true
        do {
            try store.save(reminder, commit: true)
            return "Marked “\(reminder.title ?? wanted)” as done."
        } catch {
            return "ERROR: the reminder could not be saved: \(error.localizedDescription)"
        }
    }
}

enum AppleContacts {
    static func find(query: String) async -> String {
        let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return "ERROR: say whose details to look up." }
        guard Bundle.main.infoDictionary?["NSContactsUsageDescription"] != nil else {
            return "ERROR: this app was installed without Contacts permission text. Run the installer script again, then reopen the app."
        }
        let store = CNContactStore()
        do {
            let granted = try await store.requestAccess(for: .contacts)
            if !granted { return "ERROR: Contacts access was not allowed. The user can allow it under System Settings, Privacy & Security, Contacts." }
            let keys: [CNKeyDescriptor] = [
                CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
                CNContactOrganizationNameKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor
            ]
            let found = try store.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: wanted), keysToFetch: keys)
            if found.isEmpty { return "No contact matched “\(wanted)”." }
            var blocks: [String] = []
            for contact in found.prefix(8) {
                var lines = [CNContactFormatter.string(from: contact, style: .fullName) ?? "Unnamed contact"]
                if !contact.organizationName.isEmpty { lines.append("  " + contact.organizationName) }
                for phone in contact.phoneNumbers.prefix(3) { lines.append("  Phone: " + phone.value.stringValue) }
                for email in contact.emailAddresses.prefix(3) { lines.append("  Email: " + (email.value as String)) }
                blocks.append(lines.joined(separator: "\n"))
            }
            if found.count > 8 { blocks.append("…and \(found.count - 8) more.") }
            return blocks.joined(separator: "\n\n")
        } catch {
            return "ERROR: Contacts could not be read: \(error.localizedDescription)"
        }
    }
}

// MARK: Notion

enum NotionAPI {
    static let base = "https://api.notion.com/v1"
    static let version = "2022-06-28"

    /// The id inside a Notion address or a pasted id, written the way Notion's API wants it.
    static func pageID(from input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let withoutQuery = String(text.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        let hex = Set("0123456789abcdefABCDEF")
        var run = ""
        var best: String? = nil
        for character in withoutQuery.replacingOccurrences(of: "-", with: "") {
            if hex.contains(character) {
                run.append(character)
            } else {
                if run.count >= 32 { best = String(run.suffix(32)) }
                run = ""
            }
        }
        if run.count >= 32 { best = String(run.suffix(32)) }
        guard let id = best?.lowercased(), id.count == 32 else { return nil }
        let a = id.prefix(8), b = id.dropFirst(8).prefix(4), c = id.dropFirst(12).prefix(4), d = id.dropFirst(16).prefix(4), e = id.dropFirst(20)
        return "\(a)-\(b)-\(c)-\(d)-\(e)"
    }

    static func plainText(_ richText: Any?) -> String {
        guard let parts = richText as? [[String: Any]] else { return "" }
        return parts.compactMap { $0["plain_text"] as? String }.joined()
    }

    static func title(ofObject object: [String: Any]) -> String {
        if let direct = object["title"] as? [[String: Any]] { return plainText(direct) }
        if let properties = object["properties"] as? [String: Any] {
            for value in properties.values {
                if let property = value as? [String: Any], property["type"] as? String == "title" { return plainText(property["title"]) }
            }
        }
        return ""
    }

    static func summarise(search json: [String: Any]) -> String {
        guard let results = json["results"] as? [[String: Any]], !results.isEmpty else {
            return "No pages matched. Notion only shows pages that were shared with the Satchel integration (in Notion, open the page, press the three dots, then Connections)."
        }
        return results.prefix(10).map { item -> String in
            let kind = (item["object"] as? String) ?? "page"
            let name = title(ofObject: item)
            return "• " + (name.isEmpty ? "Untitled" : name) + " (" + kind + ") — id " + ((item["id"] as? String) ?? "?")
        }.joined(separator: "\n")
    }

    static func render(blocks: [[String: Any]]) -> String {
        var lines: [String] = []
        var number = 0
        for block in blocks {
            let type = (block["type"] as? String) ?? ""
            let content = block[type] as? [String: Any]
            let text = plainText(content?["rich_text"])
            if type != "numbered_list_item" { number = 0 }
            switch type {
            case "heading_1": lines.append("# " + text)
            case "heading_2": lines.append("## " + text)
            case "heading_3": lines.append("### " + text)
            case "bulleted_list_item": lines.append("- " + text)
            case "numbered_list_item": number += 1; lines.append("\(number). " + text)
            case "to_do": lines.append(((content?["checked"] as? Bool) == true ? "[x] " : "[ ] ") + text)
            case "quote": lines.append("> " + text)
            case "code": lines.append("```\n" + text + "\n```")
            case "callout", "toggle", "paragraph": lines.append(text)
            case "divider": lines.append("---")
            case "child_page": lines.append("[sub-page] " + ((content?["title"] as? String) ?? ""))
            case "child_database": lines.append("[database] " + ((content?["title"] as? String) ?? ""))
            default: if !text.isEmpty { lines.append(text) }
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Paragraph blocks for the text: split on blank lines, each kept under Notion's 2,000 character limit.
    static func blocks(from text: String) -> [[String: Any]] {
        let paragraphs = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var result: [[String: Any]] = []
        for paragraph in paragraphs {
            var rest = Substring(paragraph)
            while !rest.isEmpty && result.count < 90 {
                let chunk = String(rest.prefix(1900))
                rest = rest.dropFirst(chunk.count)
                let content: [String: Any] = ["rich_text": [["type": "text", "text": ["content": chunk]]]]
                result.append(["object": "block", "type": "paragraph", "paragraph": content])
            }
        }
        return result
    }

    static func request(_ method: String, _ path: String, token: String, body: [String: Any]? = nil) -> URLRequest? {
        guard let url = URL(string: base + path) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = method
        request.setValue("Bearer " + token.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "Authorization")
        request.setValue(version, forHTTPHeaderField: "Notion-Version")
        if let body = body {
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    static func problem(status: Int) -> String {
        switch status {
        case 401: return "Notion did not accept the token. Check it in Settings > Connections."
        case 403: return "The Notion integration is not allowed to do that. Check its capabilities at notion.so/my-integrations."
        case 404: return "Not found. In Notion, open the page, press the three dots, choose Connections and add the Satchel integration, so it can see the page."
        case 429: return "Notion says too many requests were made. Try again in a moment."
        default: return "Notion answered with an error (\(status))."
        }
    }
}

// MARK: Todoist

enum TodoistAPI {
    static let base = "https://api.todoist.com/api/v1"

    static func request(_ method: String, _ path: String, token: String, body: [String: Any]? = nil) -> URLRequest? {
        guard let url = URL(string: base + path) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = method
        request.setValue("Bearer " + token.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    /// Todoist's list answers look like {"results": [...], "next_cursor": ...}. An older plain list also works.
    static func items(from data: Data) -> [[String: Any]] {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return [] }
        if let list = object as? [[String: Any]] { return list }
        return ((object as? [String: Any])?["results"] as? [[String: Any]]) ?? []
    }

    static func format(tasks: [[String: Any]]) -> String {
        if tasks.isEmpty { return "No tasks." }
        var lines: [String] = []
        for task in tasks.prefix(40) {
            var line = "• " + ((task["content"] as? String) ?? "Untitled")
            if let priority = task["priority"] as? Int, priority > 1 { line += " [priority \(5 - priority)]" }
            if let due = task["due"] as? [String: Any], let when = (due["string"] as? String) ?? (due["date"] as? String) { line += " — due " + when }
            lines.append(line)
        }
        if tasks.count > 40 { lines.append("…and \(tasks.count - 40) more.") }
        return lines.joined(separator: "\n")
    }

    static func problem(status: Int) -> String {
        switch status {
        case 401, 403: return "Todoist did not accept the token. Check it in Settings > Connections."
        case 404: return "Todoist could not find that."
        case 429: return "Todoist says too many requests were made. Try again in a moment."
        default: return "Todoist answered with an error (\(status))."
        }
    }
}

// MARK: the tools

enum Connectors {
    static let readNames: Set<String> = ["reminders_list", "contacts_find", "notes_search", "notes_read", "vault_list", "vault_search", "vault_read",
                                         "notion_search", "notion_read", "todoist_tasks", "connector_get"]
    static let writeNames: Set<String> = ["reminders_add", "reminders_complete", "notes_add", "vault_add", "notion_add", "notion_append",
                                          "todoist_add", "todoist_complete", "connector_send"]
    static var allNames: Set<String> { readNames.union(writeNames) }
    static func handles(_ name: String) -> Bool { allNames.contains(name) }

    private static func tool(_ name: String, _ description: String, _ props: [(String, String, String)] = [], required: [String] = []) -> [String: Any] {
        var properties: [String: Any] = [:]
        for (key, type, text) in props { properties[key] = ["type": type, "description": text] as [String: Any] }
        let parameters: [String: Any] = ["type": "object", "properties": properties, "required": required]
        let function: [String: Any] = ["name": name, "description": description, "parameters": parameters]
        return ["type": "function", "function": function]
    }

    /// Only the tools whose connector is switched on (and set up) are offered.
    static func schemas(_ config: ConnectorConfig) -> [[String: Any]] {
        var list: [[String: Any]] = []
        if config.reminders {
            list.append(tool("reminders_list", "List the user's open reminders from the Reminders app, soonest first.",
                             [("list", "string", "Optional: only this Reminders list")]))
            list.append(tool("reminders_add", "Add a reminder in the Reminders app. The user is always asked first.",
                             [("title", "string", "What to be reminded of"), ("list", "string", "Optional list name"),
                              ("due", "string", "Optional due date like 2026-12-24 or 2026-12-24T09:00"), ("notes", "string", "Optional notes")],
                             required: ["title"]))
            list.append(tool("reminders_complete", "Tick off an open reminder by its title. The user is always asked first.",
                             [("title", "string", "The reminder's title")], required: ["title"]))
        }
        if config.contacts {
            list.append(tool("contacts_find", "Look up a person in the user's Contacts by name. Returns their phone numbers and email addresses.",
                             [("query", "string", "Part of the person's name")], required: ["query"]))
        }
        if config.notes {
            list.append(tool("notes_search", "Search the user's Apple Notes by words in the title or text.",
                             [("query", "string", "Search words")], required: ["query"]))
            list.append(tool("notes_read", "Read one Apple Note by its title.",
                             [("title", "string", "The note's title")], required: ["title"]))
            list.append(tool("notes_add", "Create a new Apple Note. It never changes existing notes. The user is always asked first.",
                             [("title", "string", "Note title"), ("text", "string", "Note text"), ("folder", "string", "Optional Notes folder name")],
                             required: ["title", "text"]))
        }
        if config.vaultReady {
            list.append(tool("vault_search", "Search the user's folder of Markdown notes for words in file names and text.",
                             [("query", "string", "Search words. A note must contain all of them")], required: ["query"]))
            list.append(tool("vault_list", "List the folders and notes in the user's notes folder.",
                             [("path", "string", "Optional folder inside the notes folder. Leave empty for the top")]))
            list.append(tool("vault_read", "Read one note from the user's notes folder.",
                             [("path", "string", "The note's path inside the notes folder, for example Ideas/Trip.md")], required: ["path"]))
            list.append(tool("vault_add", "Create a note in the user's notes folder, or add to the end of one. It never replaces a note. The user is always asked first.",
                             [("path", "string", "Path inside the notes folder, for example Ideas/Trip.md"), ("text", "string", "The text to write"),
                              ("mode", "string", "create (default, fails if the note exists) or append")],
                             required: ["path", "text"]))
        }
        if config.notionReady {
            list.append(tool("notion_search", "Search the user's Notion pages that were shared with Satchel.",
                             [("query", "string", "Search words. Leave empty to list recent pages")]))
            list.append(tool("notion_read", "Read the text of a Notion page.",
                             [("page", "string", "The page's address or id from notion_search")], required: ["page"]))
            list.append(tool("notion_add", "Create a new Notion page under an existing page. The user is always asked first.",
                             [("parent", "string", "Address or id of the page to create it under"), ("title", "string", "Page title"), ("text", "string", "Page text")],
                             required: ["parent", "title"]))
            list.append(tool("notion_append", "Add text to the end of a Notion page. The user is always asked first.",
                             [("page", "string", "The page's address or id"), ("text", "string", "Text to add")], required: ["page", "text"]))
        }
        if config.todoistReady {
            list.append(tool("todoist_tasks", "List the user's open Todoist tasks.",
                             [("filter", "string", "Optional Todoist filter such as today, overdue or p1, or words from the task")]))
            list.append(tool("todoist_add", "Add a Todoist task. The user is always asked first.",
                             [("content", "string", "The task"), ("due", "string", "Optional due date in plain words such as tomorrow 9am"),
                              ("project", "string", "Optional project name"), ("description", "string", "Optional details")],
                             required: ["content"]))
            list.append(tool("todoist_complete", "Mark an open Todoist task as done, by its text. The user is always asked first.",
                             [("task", "string", "The task's text")], required: ["task"]))
        }
        let custom = config.readyCustom
        if !custom.isEmpty {
            let names = custom.map { $0.label }.joined(separator: ", ")
            list.append(tool("connector_get", "Read from a web service the user connected (\(names)). Sends a GET request.",
                             [("connector", "string", "Which connector. One of: \(names)"), ("path", "string", "Path inside the service, for example /states"),
                              ("query", "string", "Optional search options such as limit=5&sort=name")],
                             required: ["path"]))
            if custom.contains(where: { $0.allowChanges }) {
                let changing = custom.filter { $0.allowChanges }.map { $0.label }.joined(separator: ", ")
                list.append(tool("connector_send", "Send a change to a web service the user connected and allowed changes for (\(changing)). The user is always asked first.",
                                 [("connector", "string", "Which connector. One of: \(changing)"), ("method", "string", "POST, PUT, PATCH or DELETE"),
                                  ("path", "string", "Path inside the service"), ("body", "string", "Optional JSON text to send")],
                                 required: ["method", "path"]))
            }
        }
        return list
    }

    // MARK: describing an action to the user

    private static func text(_ value: Any?) -> String {
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    static func describe(_ name: String, _ args: [String: Any]) -> String {
        func s(_ key: String) -> String { text(args[key]) }
        switch name {
        case "reminders_list": return "Reading your reminders"
        case "reminders_add": return "Adding the reminder “\(s("title"))”"
        case "reminders_complete": return "Ticking off the reminder “\(s("title"))”"
        case "contacts_find": return "Looking up “\(s("query"))” in your Contacts"
        case "notes_search": return "Searching your Apple Notes for “\(s("query"))”"
        case "notes_read": return "Reading the Apple Note “\(s("title"))”"
        case "notes_add": return "Creating the Apple Note “\(s("title"))”"
        case "vault_search": return "Searching your notes folder for “\(s("query"))”"
        case "vault_list": return "Listing \(s("path").isEmpty ? "your notes folder" : s("path"))"
        case "vault_read": return "Reading the note \(s("path"))"
        case "vault_add": return "\(s("mode").lowercased() == "append" ? "Adding to" : "Creating") the note \(s("path"))"
        case "notion_search": return "Searching Notion for “\(s("query"))”"
        case "notion_read": return "Reading a Notion page"
        case "notion_add": return "Creating the Notion page “\(s("title"))”"
        case "notion_append": return "Adding text to a Notion page"
        case "todoist_tasks": return "Reading your Todoist tasks"
        case "todoist_add": return "Adding the Todoist task “\(s("content"))”"
        case "todoist_complete": return "Ticking off the Todoist task “\(s("task"))”"
        case "connector_get": return "Reading \(s("path")) from \(s("connector").isEmpty ? "your connector" : s("connector"))"
        case "connector_send": return "Sending a \(s("method").uppercased()) request to \(s("path")) on \(s("connector").isEmpty ? "your connector" : s("connector"))"
        default: return "Using \(name)"
        }
    }

    /// The full detail shown in the approval window.
    static func detail(_ name: String, _ args: [String: Any]) -> String {
        func s(_ key: String) -> String { text(args[key]) }
        switch name {
        case "reminders_add": return "Reminder: \(s("title"))" + (s("list").isEmpty ? "" : "\nList: \(s("list"))") + (s("due").isEmpty ? "" : "\nDue: \(s("due"))") + (s("notes").isEmpty ? "" : "\n\n\(s("notes"))")
        case "reminders_complete": return "Reminder to tick off: \(s("title"))"
        case "notes_add": return "Title: \(s("title"))" + (s("folder").isEmpty ? "" : "\nFolder: \(s("folder"))") + "\n\n\(s("text"))"
        case "vault_add": return "Note: \(s("path"))\nMode: \(s("mode").lowercased() == "append" ? "add to the end" : "create a new note")\n\n\(s("text"))"
        case "notion_add": return "Under: \(s("parent"))\nTitle: \(s("title"))\n\n\(s("text"))"
        case "notion_append": return "Page: \(s("page"))\n\n\(s("text"))"
        case "todoist_add": return "Task: \(s("content"))" + (s("due").isEmpty ? "" : "\nDue: \(s("due"))") + (s("project").isEmpty ? "" : "\nProject: \(s("project"))") + (s("description").isEmpty ? "" : "\n\n\(s("description"))")
        case "todoist_complete": return "Task to tick off: \(s("task"))"
        case "connector_send": return "Service: \(s("connector"))\nRequest: \(s("method").uppercased()) \(s("path"))" + (s("body").isEmpty ? "" : "\n\n\(s("body"))")
        default: return describe(name, args)
        }
    }

    static func warnings(_ name: String, _ args: [String: Any]) -> [String] {
        switch name {
        case "notion_add", "notion_append": return ["This writes to your Notion workspace under your account. Notion keeps page history, but check the text first."]
        case "todoist_add", "todoist_complete": return ["This changes your Todoist account."]
        case "notes_add": return ["This adds a note to the Notes app. Satchel never edits or deletes existing notes."]
        case "connector_send":
            let method = text(args["method"]).uppercased()
            return method == "DELETE"
                ? ["This asks the service to delete something. Satchel cannot undo it."]
                : ["This sends a change to the service. Satchel cannot undo it, and what it does depends on that service."]
        default: return []
        }
    }

    // MARK: running

    private static func send(_ request: URLRequest) async -> (status: Int, data: Data)? {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        do {
            let (data, response) = try await URLSession(configuration: configuration).data(for: request)
            return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
        } catch {
            return nil
        }
    }

    private static func json(_ data: Data) -> [String: Any] { (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:] }

    static func run(_ name: String, args: [String: Any]) async -> String {
        func s(_ key: String) -> String { text(args[key]).trimmingCharacters(in: .whitespacesAndNewlines) }
        let config = ConnectorStore.shared.config
        switch name {
        case "reminders_list", "reminders_add", "reminders_complete":
            guard config.reminders else { return "ERROR: Reminders is switched off in Settings > Connections." }
            switch name {
            case "reminders_list": return await AppleReminders.list(listName: s("list"))
            case "reminders_add": return await AppleReminders.add(title: s("title"), listName: s("list"), due: s("due"), notes: s("notes"))
            default: return await AppleReminders.complete(title: s("title"))
            }
        case "contacts_find":
            guard config.contacts else { return "ERROR: Contacts is switched off in Settings > Connections." }
            return await AppleContacts.find(query: s("query"))
        case "notes_search", "notes_read", "notes_add":
            guard config.notes else { return "ERROR: Apple Notes is switched off in Settings > Connections." }
            let script: String
            switch name {
            case "notes_search":
                guard !s("query").isEmpty else { return "ERROR: no search words were given." }
                script = AppleNotes.searchScript(s("query"))
            case "notes_read":
                guard !s("title").isEmpty else { return "ERROR: no title was given." }
                script = AppleNotes.readScript(s("title"))
            default:
                guard !s("title").isEmpty, !s("text").isEmpty else { return "ERROR: a note needs a title and text." }
                script = AppleNotes.addScript(title: s("title"), text: text(args["text"]), folder: s("folder"))
            }
            let result = await ActionTools.runAppleScript(script, holder: ProcessHolder())
            return ActionTools.clip(result)
        case "vault_search", "vault_list", "vault_read", "vault_add":
            guard config.vaultReady else { return "ERROR: choose the notes folder in Settings > Connections first." }
            switch name {
            case "vault_search": return NotesVault.search(root: config.vaultPath, query: s("query"))
            case "vault_list": return NotesVault.list(root: config.vaultPath, path: s("path"))
            case "vault_read": return NotesVault.read(root: config.vaultPath, path: s("path"))
            default:
                guard !s("text").isEmpty else { return "ERROR: there is no text to write." }
                return NotesVault.add(root: config.vaultPath, path: s("path"), text: text(args["text"]), mode: s("mode"))
            }
        case "notion_search", "notion_read", "notion_add", "notion_append":
            guard config.notionReady else { return "ERROR: add the Notion token in Settings > Connections first." }
            return await runNotion(name, args: args, token: config.notionToken)
        case "todoist_tasks", "todoist_add", "todoist_complete":
            guard config.todoistReady else { return "ERROR: add the Todoist token in Settings > Connections first." }
            return await runTodoist(name, args: args, token: config.todoistToken)
        case "connector_get", "connector_send":
            return await runCustom(name, args: args, connectors: config.readyCustom)
        default:
            return "ERROR: unknown tool \(name)."
        }
    }

    private static func runNotion(_ name: String, args: [String: Any], token: String) async -> String {
        func s(_ key: String) -> String { text(args[key]).trimmingCharacters(in: .whitespacesAndNewlines) }
        func unreachable() -> String { "ERROR: could not reach Notion. Check the connection." }
        switch name {
        case "notion_search":
            var body: [String: Any] = ["page_size": 10]
            if !s("query").isEmpty { body["query"] = s("query") }
            guard let request = NotionAPI.request("POST", "/search", token: token, body: body), let reply = await send(request) else { return unreachable() }
            guard reply.status == 200 else { return "ERROR: " + NotionAPI.problem(status: reply.status) }
            return NotionAPI.summarise(search: json(reply.data))
        case "notion_read":
            guard let id = NotionAPI.pageID(from: s("page")) else { return "ERROR: that is not a Notion page address or id." }
            var heading = ""
            if let request = NotionAPI.request("GET", "/pages/\(id)", token: token), let reply = await send(request), reply.status == 200 {
                heading = NotionAPI.title(ofObject: json(reply.data))
            }
            var blocks: [[String: Any]] = []
            var cursor: String? = nil
            for _ in 0..<3 {
                let path = "/blocks/\(id)/children?page_size=100" + (cursor.map { "&start_cursor=\($0)" } ?? "")
                guard let request = NotionAPI.request("GET", path, token: token), let reply = await send(request) else { return unreachable() }
                guard reply.status == 200 else { return "ERROR: " + NotionAPI.problem(status: reply.status) }
                let object = json(reply.data)
                blocks += (object["results"] as? [[String: Any]]) ?? []
                guard (object["has_more"] as? Bool) == true, let next = object["next_cursor"] as? String else { break }
                cursor = next
            }
            let body = NotionAPI.render(blocks: blocks)
            if body.isEmpty && heading.isEmpty { return "The page is empty." }
            return ActionTools.clip((heading.isEmpty ? "" : heading + "\n\n") + body)
        case "notion_add":
            guard let parent = NotionAPI.pageID(from: s("parent")) else { return "ERROR: the parent must be a Notion page address or id. Pages in databases are not supported." }
            guard !s("title").isEmpty else { return "ERROR: a page needs a title." }
            var body: [String: Any] = [
                "parent": ["page_id": parent],
                "properties": ["title": ["title": [["type": "text", "text": ["content": s("title")]]]]]
            ]
            let children = NotionAPI.blocks(from: text(args["text"]))
            if !children.isEmpty { body["children"] = children }
            guard let request = NotionAPI.request("POST", "/pages", token: token, body: body), let reply = await send(request) else { return unreachable() }
            guard reply.status == 200 else { return "ERROR: " + NotionAPI.problem(status: reply.status) }
            return "Created the Notion page “\(s("title"))”."
        default:
            guard let id = NotionAPI.pageID(from: s("page")) else { return "ERROR: that is not a Notion page address or id." }
            let children = NotionAPI.blocks(from: text(args["text"]))
            guard !children.isEmpty else { return "ERROR: there is no text to add." }
            guard let request = NotionAPI.request("PATCH", "/blocks/\(id)/children", token: token, body: ["children": children]), let reply = await send(request) else { return unreachable() }
            guard reply.status == 200 else { return "ERROR: " + NotionAPI.problem(status: reply.status) }
            return "Added the text to the Notion page."
        }
    }

    private static func runTodoist(_ name: String, args: [String: Any], token: String) async -> String {
        func s(_ key: String) -> String { text(args[key]).trimmingCharacters(in: .whitespacesAndNewlines) }
        func unreachable() -> String { "ERROR: could not reach Todoist. Check the connection." }
        func openTasks(filter: String) async -> (tasks: [[String: Any]], problem: String?) {
            if !filter.isEmpty {
                let encoded = filter.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? filter
                if let request = TodoistAPI.request("GET", "/tasks/filter?query=\(encoded)&limit=100", token: token), let reply = await send(request), reply.status == 200 {
                    return (TodoistAPI.items(from: reply.data), nil)
                }
            }
            guard let request = TodoistAPI.request("GET", "/tasks?limit=200", token: token), let reply = await send(request) else { return ([], unreachable()) }
            guard reply.status == 200 else { return ([], "ERROR: " + TodoistAPI.problem(status: reply.status)) }
            var tasks = TodoistAPI.items(from: reply.data)
            if !filter.isEmpty {
                let lower = filter.lowercased()
                tasks = tasks.filter { (($0["content"] as? String) ?? "").lowercased().contains(lower) }
            }
            return (tasks, nil)
        }
        switch name {
        case "todoist_tasks":
            let result = await openTasks(filter: s("filter"))
            if let problem = result.problem { return problem }
            return TodoistAPI.format(tasks: result.tasks)
        case "todoist_add":
            guard !s("content").isEmpty else { return "ERROR: a task needs some text." }
            var body: [String: Any] = ["content": s("content")]
            if !s("due").isEmpty { body["due_string"] = s("due") }
            if !s("description").isEmpty { body["description"] = s("description") }
            if !s("project").isEmpty {
                guard let request = TodoistAPI.request("GET", "/projects?limit=200", token: token), let reply = await send(request) else { return unreachable() }
                guard reply.status == 200 else { return "ERROR: " + TodoistAPI.problem(status: reply.status) }
                let projects = TodoistAPI.items(from: reply.data)
                guard let match = projects.first(where: { (($0["name"] as? String) ?? "").caseInsensitiveCompare(s("project")) == .orderedSame }), let id = match["id"] as? String else {
                    return "ERROR: there is no Todoist project called “\(s("project"))”. The projects are: " + projects.compactMap { $0["name"] as? String }.joined(separator: ", ") + "."
                }
                body["project_id"] = id
            }
            guard let request = TodoistAPI.request("POST", "/tasks", token: token, body: body), let reply = await send(request) else { return unreachable() }
            guard (200..<300).contains(reply.status) else { return "ERROR: " + TodoistAPI.problem(status: reply.status) }
            return "Added the Todoist task “\(s("content"))”."
        default:
            guard !s("task").isEmpty else { return "ERROR: say which task to tick off." }
            let result = await openTasks(filter: "")
            if let problem = result.problem { return problem }
            var matches = result.tasks.filter { (($0["content"] as? String) ?? "").caseInsensitiveCompare(s("task")) == .orderedSame }
            if matches.isEmpty { matches = result.tasks.filter { (($0["content"] as? String) ?? "").localizedCaseInsensitiveContains(s("task")) } }
            if matches.isEmpty { return "ERROR: no open task matches “\(s("task"))”." }
            if matches.count > 1 { return "ERROR: \(matches.count) tasks match. Use the full text of one of these:\n" + TodoistAPI.format(tasks: Array(matches.prefix(10))) }
            guard let id = matches[0]["id"] as? String else { return "ERROR: Todoist did not give that task an id." }
            guard let request = TodoistAPI.request("POST", "/tasks/\(id)/close", token: token), let reply = await send(request) else { return unreachable() }
            guard (200..<300).contains(reply.status) else { return "ERROR: " + TodoistAPI.problem(status: reply.status) }
            return "Marked “\((matches[0]["content"] as? String) ?? s("task"))” as done."
        }
    }

    static func pick(_ name: String, from connectors: [CustomConnector]) -> (CustomConnector?, String?) {
        if connectors.isEmpty { return (nil, "ERROR: no connector is set up. Add one in Settings > Connections.") }
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if wanted.isEmpty {
            return connectors.count == 1 ? (connectors[0], nil) : (nil, "ERROR: say which connector. The choices are: " + connectors.map { $0.label }.joined(separator: ", ") + ".")
        }
        if let found = connectors.first(where: { $0.label.caseInsensitiveCompare(wanted) == .orderedSame }) { return (found, nil) }
        return (nil, "ERROR: there is no connector called “\(wanted)”. The choices are: " + connectors.map { $0.label }.joined(separator: ", ") + ".")
    }

    private static func runCustom(_ name: String, args: [String: Any], connectors: [CustomConnector]) async -> String {
        func s(_ key: String) -> String { text(args[key]).trimmingCharacters(in: .whitespacesAndNewlines) }
        let (chosen, problem) = pick(s("connector"), from: connectors)
        guard let connector = chosen else { return problem ?? "ERROR: no connector." }
        var method = "GET"
        var body: String? = nil
        if name == "connector_send" {
            method = s("method").uppercased()
            guard ["POST", "PUT", "PATCH", "DELETE"].contains(method) else { return "ERROR: the method must be POST, PUT, PATCH or DELETE." }
            guard connector.allowChanges else { return "ERROR: changes are not allowed for \(connector.label). The user can allow them in Settings > Connections." }
            body = text(args["body"])
        }
        let target = ConnectorURL.endpoint(connector, path: s("path"), query: name == "connector_get" ? s("query") : "")
        guard let url = target.url else { return "ERROR: " + (target.problem ?? "the address is not valid.") }
        guard let reply = await send(ConnectorURL.request(connector, method: method, url: url, body: body)) else {
            return "ERROR: could not reach \(connector.label). Check that it is running and the address is right."
        }
        return format(status: reply.status, data: reply.data)
    }

    static func format(status: Int, data: Data) -> String {
        var text = "Status \(status)."
        if data.isEmpty { return text + " (no content)" }
        if let object = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
           let shown = String(data: pretty, encoding: .utf8) {
            text += "\n" + shown
        } else if let plain = String(data: data, encoding: .utf8) {
            text += "\n" + plain
        } else {
            return text + " (the answer was not text, so it was skipped)"
        }
        return text.count > 6000 ? String(text.prefix(6000)) + "\n[answer shortened]" : text
    }

    /// Used by the Test button.
    static func test(_ connector: CustomConnector) async -> String {
        if let reason = connector.problem { return reason }
        let target = ConnectorURL.endpoint(connector, path: "/", query: "")
        guard let url = target.url else { return target.problem ?? "The address is not valid." }
        guard let reply = await send(ConnectorURL.request(connector, method: "GET", url: url, body: nil)) else { return "Could not reach it. Check that it is running and the address is right." }
        switch reply.status {
        case 200..<300: return "It answered (status \(reply.status))."
        case 401, 403: return "It answered, but did not accept the token (status \(reply.status))."
        default: return "It answered with status \(reply.status). That may still be fine if the service has no page at its top address."
        }
    }
}

// MARK: settings screen

struct ConnectorsSettingsBlock: View {
    @ObservedObject private var settings = ConnectorSettings.shared
    @State private var testResults: [String: String] = [:]

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Brand.muted)
    }

    private func toggle(_ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) { Text(title).font(.system(size: 12, weight: .semibold)) }.toggleStyle(.switch)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose the folder that holds your notes, for example your Obsidian vault."
        if panel.runModal() == .OK, let url = panel.url { settings.config.vaultPath = url.path }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("More connections")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.text)
            note("All of these are built in and off until you switch them on. Anything that reads shows in the action list. Anything that adds or changes something is shown to you and needs your approval every time. Satchel never deletes your notes, reminders or tasks.")

            toggle("Apple Reminders", $settings.config.reminders)
            if settings.config.reminders { note("Read your open reminders, add new ones and tick them off. macOS asks for permission the first time.") }
            toggle("Apple Contacts", $settings.config.contacts)
            if settings.config.contacts { note("Look up phone numbers and email addresses by name. Read only. macOS asks for permission the first time.") }
            toggle("Apple Notes", $settings.config.notes)
            if settings.config.notes { note("Search and read your notes, and create new ones. Existing notes are never changed. macOS asks you to allow Satchel to control Notes the first time. Searching a very large library can take a while.") }

            Divider()

            toggle("Notes folder (Obsidian or any Markdown notes)", $settings.config.vault)
            if settings.config.vault {
                HStack(spacing: 10) {
                    Button("Choose folder…") { chooseFolder() }.buttonStyle(.bordered)
                    Text(L(settings.config.vaultPath.isEmpty ? "No folder chosen." : settings.config.vaultPath))
                        .font(.system(size: 11)).foregroundStyle(Brand.muted).lineLimit(1).truncationMode(.middle)
                }
                note("Satchel can search, list and read .md, .markdown and .txt files in this folder and its sub-folders, and add new notes or add to the end of one. It cannot go outside the folder, open hidden folders such as .obsidian, or replace a note.")
            }

            Divider()

            toggle("Notion", $settings.config.notion)
            if settings.config.notion {
                SecureField("Notion integration token", text: $settings.config.notionToken).textFieldStyle(.roundedBorder).font(.system(size: 12))
                note("Create an internal integration at notion.so/my-integrations and paste its secret here. Then, in Notion, open each page you want Satchel to use, press the three dots, choose Connections and add the integration. Satchel can search and read those pages, add a page under one, and add text to one.")
            }

            toggle("Todoist", $settings.config.todoist)
            if settings.config.todoist {
                SecureField("Todoist API token", text: $settings.config.todoistToken).textFieldStyle(.roundedBorder).font(.system(size: 12))
                note("In Todoist, open Settings, then Integrations, then Developer, and copy your API token. Satchel can list your open tasks, add tasks and tick tasks off.")
            }

            Divider()

            Text("Your own connectors").font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.text)
            note("Connect any web service that has an address and a token, such as Home Assistant at home. Satchel reads from it freely, but only sends a change if you allow changes for that connector, and then asks you every time. Only add services you trust: what they answer is shown to the model.")
            ForEach($settings.config.custom) { $connector in
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Name, for example Home", text: $connector.name).textFieldStyle(.roundedBorder).font(.system(size: 12))
                    TextField("Address, for example https://homeassistant.local:8123/api", text: $connector.baseURL).textFieldStyle(.roundedBorder).font(.system(size: 12))
                    Picker("Sign in with", selection: $connector.auth) {
                        Text("Bearer token").tag("bearer")
                        Text("A header").tag("header")
                        Text("Nothing").tag("none")
                    }.pickerStyle(.segmented)
                    if connector.auth == "header" {
                        TextField("Header name, for example X-Api-Key", text: $connector.headerName).textFieldStyle(.roundedBorder).font(.system(size: 12))
                    }
                    if connector.auth != "none" {
                        SecureField("Token", text: $connector.token).textFieldStyle(.roundedBorder).font(.system(size: 12))
                    }
                    Toggle(isOn: $connector.allowChanges) { Text("Allow changes (POST, PUT, PATCH, DELETE), asking me every time").font(.system(size: 11)) }.toggleStyle(.switch)
                    HStack(spacing: 10) {
                        Button("Test") {
                            let copy = connector
                            Task { testResults[copy.id] = await Connectors.test(copy) }
                        }.buttonStyle(.bordered).disabled(connector.problem != nil)
                        Button("Remove") { settings.config.custom.removeAll { $0.id == connector.id } }.buttonStyle(.bordered)
                    }
                    if let result = testResults[connector.id] {
                        Text(result).font(.system(size: 11)).foregroundStyle(Brand.accent)
                    } else if let reason = connector.problem {
                        note(reason)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Brand.surface))
            }
            if settings.config.custom.count < 5 {
                Button("Add a connector") { settings.config.custom.append(CustomConnector()) }.buttonStyle(.bordered)
            }

            note("Tokens are kept in your Satchel folder, in Configuration, readable only by your Mac account. They are never shown again, never written to the action log, and never included in a backup.")
            if !settings.status.isEmpty { Text(settings.status).font(.system(size: 11)).foregroundStyle(Brand.accent) }
        }
    }
}
