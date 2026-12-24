// Satchel · Connections.swift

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

/// Connections: optional, built-in links to GitHub and to Google Docs, Sheets and Slides.
/// Both are off until the person switches them on in Settings. There is no plugin system and no downloaded code:
/// every connection is part of Satchel itself, so there is nothing that can read chats or memory behind your back.
enum Connections {
    static let githubReadNames: Set<String> = ["github_search", "github_list", "github_read", "github_issue"]
    static let githubWriteNames: Set<String> = ["github_create_issue", "github_comment"]
    static let googleReadNames: Set<String> = ["google_read", "google_find"]
    /// Changes to Google files happen at once, so each one is shown and approved first. "Allow for this chat" is available
    /// because Google keeps a version history that can undo a change.
    static let googleWriteNames: Set<String> = ["google_edit", "google_create"]

    static var readOnlyNames: Set<String> { githubReadNames.union(googleReadNames).union(Connectors.readNames) }
    static var alwaysAskNames: Set<String> { githubWriteNames.union(Connectors.writeNames) }
    static var allNames: Set<String> { readOnlyNames.union(githubWriteNames).union(googleWriteNames).union(Connectors.writeNames) }
    static func handles(_ name: String) -> Bool { allNames.contains(name) }

    // MARK: what the model is told it can do

    private static func tool(_ name: String, _ description: String, _ props: [(String, String, String)] = [], required: [String] = []) -> [String: Any] {
        var properties: [String: Any] = [:]
        for (key, type, text) in props { properties[key] = ["type": type, "description": text] as [String: Any] }
        let parameters: [String: Any] = ["type": "object", "properties": properties, "required": required]
        let function: [String: Any] = ["name": name, "description": description, "parameters": parameters]
        return ["type": "function", "function": function]
    }

    /// Only the tools that are switched on are offered, so a small model is not distracted by tools it cannot use.
    static func schemas(github: Bool, google: Bool, canWrite: Bool, googleEdit: Bool = false) -> [[String: Any]] {
        var list: [[String: Any]] = []
        if github {
            list.append(tool("github_search", "Search GitHub for repositories, issues and pull requests, or code.",
                             [("query", "string", "The search words"),
                              ("kind", "string", "repositories, issues or code. Default repositories. Code search needs the user's token")],
                             required: ["query"]))
            list.append(tool("github_list", "List open issues or pull requests in a GitHub repository, or the user's own repositories when no repo is given.",
                             [("repo", "string", "owner/name, for example art-ship-it/satchel. Leave empty for the user's own repositories"),
                              ("kind", "string", "issues or pulls. Default issues"),
                              ("state", "string", "open, closed or all. Default open")]))
            list.append(tool("github_read", "Read a file from a GitHub repository, or list a folder in it. Leave the path empty to list the top folder.",
                             [("repo", "string", "owner/name"),
                              ("path", "string", "File or folder path inside the repository"),
                              ("ref", "string", "Optional branch, tag or commit")],
                             required: ["repo"]))
            list.append(tool("github_issue", "Read one issue or pull request with its first comments.",
                             [("repo", "string", "owner/name"), ("number", "integer", "The issue or pull request number")],
                             required: ["repo", "number"]))
            if canWrite {
                list.append(tool("github_create_issue", "Create a new issue in a GitHub repository. The user is always asked first.",
                                 [("repo", "string", "owner/name"), ("title", "string", "Issue title"), ("body", "string", "Issue text")],
                                 required: ["repo", "title"]))
                list.append(tool("github_comment", "Add a comment to an issue or pull request. The user is always asked first.",
                                 [("repo", "string", "owner/name"), ("number", "integer", "Issue or pull request number"), ("body", "string", "Comment text")],
                                 required: ["repo", "number", "body"]))
            }
        }
        if google {
            list.append(tool("google_read", "Read the text of a Google Doc, Google Sheet or Google Slides file from its web address. Without the full-access script this works only for files shared by link. A path to a .gdoc, .gsheet or .gslides file in the user's synced Google Drive folder also works.",
                             [("link", "string", "The docs.google.com address, the file id, or the path of a .gdoc, .gsheet or .gslides file"),
                              ("sheet", "string", "Sheets only, with full access: the tab name. Default the first tab"),
                              ("range", "string", "Sheets only, with full access: a range such as A1:D20. Default all the data")],
                             required: ["link"]))
        }
        if google && googleEdit {
            list.append(tool("google_find", "Find the user's Google Docs, Sheets and Slides by words in the file name. Returns the name, kind and id.",
                             [("query", "string", "Words from the file name. Leave empty for a few files")]))
            list.append(tool("google_create", "Create a new Google Doc, Sheet or Slides file in the user's Google Drive.",
                             [("kind", "string", "doc, sheet or slides"),
                              ("title", "string", "The file name"),
                              ("text", "string", "Optional starting text for a doc, or starting rows for a sheet (one row per line, cells separated by a tab)")],
                             required: ["kind", "title"]))
            list.append(tool("google_edit", "Change a Google Doc, Sheet or Slides file the moment it is approved. The user sees the change live if the file is open. Operations: doc_append (add text at the end of a doc, needs text), doc_replace (needs find and replace), sheet_write (put rows into a sheet starting at a cell, needs range such as B2 and values), sheet_append (add rows under the existing data, needs values), slides_add (add a slide, needs title and body), slides_replace (needs find and replace). Nothing here deletes files.",
                             [("op", "string", "doc_append, doc_replace, sheet_write, sheet_append, slides_add or slides_replace"),
                              ("link", "string", "The file's address or id from google_find"),
                              ("text", "string", "Text to add (doc_append)"),
                              ("find", "string", "Text to find (doc_replace, slides_replace)"),
                              ("replace", "string", "Replacement text (doc_replace, slides_replace)"),
                              ("sheet", "string", "Tab name for sheet operations. Default the first tab"),
                              ("range", "string", "Top-left cell such as B2 (sheet_write)"),
                              ("values", "string", "Rows as a JSON list of lists such as [[\"Name\",\"Score\"],[\"Ann\",5]]"),
                              ("title", "string", "Slide title (slides_add)"),
                              ("body", "string", "Slide body text (slides_add)")],
                             required: ["op", "link"]))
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
        if Connectors.handles(name) { return Connectors.describe(name, args) }
        func s(_ key: String) -> String { text(args[key]) }
        switch name {
        case "github_search": return "Searching GitHub for “\(s("query"))”"
        case "github_list": return s("repo").isEmpty ? "Listing your GitHub repositories" : "Listing \(s("kind").isEmpty ? "issues" : s("kind")) in \(s("repo"))"
        case "github_read": return "Reading \(s("path").isEmpty ? "the top folder" : s("path")) in \(s("repo")) on GitHub"
        case "github_issue": return "Reading #\(s("number")) in \(s("repo")) on GitHub"
        case "github_create_issue": return "Creating the GitHub issue “\(s("title"))” in \(s("repo"))"
        case "github_comment": return "Commenting on #\(s("number")) in \(s("repo")) on GitHub"
        case "google_read": return "Reading the Google file \(s("link"))"
        case "google_find": return "Looking for Google files named “\(s("query"))”"
        case "google_create": return "Creating the Google \(s("kind")) “\(s("title"))”"
        case "google_edit": return "Changing a Google file (\(s("op")))"
        default: return "Using \(name)"
        }
    }

    /// The full detail shown in the approval window.
    static func detail(_ name: String, _ args: [String: Any]) -> String {
        if Connectors.handles(name) { return Connectors.detail(name, args) }
        func s(_ key: String) -> String { text(args[key]) }
        switch name {
        case "github_create_issue": return "Repository: \(s("repo"))\nTitle: \(s("title"))\n\n\(s("body"))"
        case "github_comment": return "Repository: \(s("repo"))\nIssue or pull request: #\(s("number"))\n\n\(s("body"))"
        case "google_create": return "Kind: \(s("kind"))\nName: \(s("title"))\n\n\(s("text"))"
        case "google_edit":
            var lines = ["Change: \(editSummary(s("op")))", "File: \(s("link"))"]
            for (label, key) in [("Tab", "sheet"), ("Starting cell", "range"), ("Find", "find"), ("Replace with", "replace"), ("Slide title", "title"), ("Slide text", "body"), ("Text", "text"), ("Rows", "values")] where !s(key).isEmpty {
                lines.append("\(label): \(s(key))")
            }
            lines.append("\nThe file changes straight away, and you will see it live if it is open. Google keeps a version history (File > Version history) if you want to go back.")
            return lines.joined(separator: "\n")
        default: return describe(name, args)
        }
    }

    static func warnings(_ name: String, _ args: [String: Any]) -> [String] {
        if Connectors.handles(name) { return Connectors.warnings(name, args) }
        return githubWriteNames.contains(name)
            ? ["Posts to GitHub under your account. On a public repository everyone can see it, and you cannot unpost it from here."]
            : []
    }

    // MARK: reading addresses

    /// "owner/name" from the same, or from a github.com address.
    static func normalizeRepo(_ input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://github.com/", "http://github.com/", "https://www.github.com/", "github.com/"] where text.lowercased().hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
            break
        }
        let parts = text.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard parts.count >= 2 else { return nil }
        var name = parts[1]
        if name.hasSuffix(".git") { name = String(name.dropLast(4)) }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-")
        func clean(_ part: String) -> Bool { !part.isEmpty && part.unicodeScalars.allSatisfy { allowed.contains($0) } && part != "." && part != ".." }
        guard clean(parts[0]), clean(name) else { return nil }
        return parts[0] + "/" + name
    }

    enum GoogleKind: String { case doc, sheet, slides }

    struct GoogleTarget: Equatable {
        var kind: GoogleKind
        var id: String
        var gid: String?
    }

    static func googleTarget(from link: String) -> GoogleTarget? {
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), let host = url.host?.lowercased(), host == "docs.google.com" else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        guard let dIndex = parts.firstIndex(of: "d"), dIndex >= 1, dIndex + 1 < parts.count else { return nil }
        let kind: GoogleKind
        switch parts[dIndex - 1] {
        case "document": kind = .doc
        case "spreadsheets": kind = .sheet
        case "presentation": kind = .slides
        default: return nil
        }
        let id = parts[dIndex + 1]
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
        guard id.count >= 10, id.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        var gid: String? = nil
        if let fragment = url.fragment, fragment.hasPrefix("gid="), fragment.count > 4, fragment.dropFirst(4).allSatisfy({ $0.isNumber }) { gid = String(fragment.dropFirst(4)) }
        if gid == nil, let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
           let value = items.first(where: { $0.name == "gid" })?.value, !value.isEmpty, value.allSatisfy({ $0.isNumber }) { gid = value }
        return GoogleTarget(kind: kind, id: id, gid: gid)
    }

    /// Google Drive for desktop keeps small pointer files (.gdoc, .gsheet, .gslides) that hold the web address.
    static func googleTarget(fromPointerFile data: Data, fileExtension: String) -> GoogleTarget? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let link = object["url"] as? String, let target = googleTarget(from: link) { return target }
        guard let id = object["doc_id"] as? String, !id.isEmpty else { return nil }
        let kind: GoogleKind
        switch fileExtension.lowercased() {
        case "gdoc": kind = .doc
        case "gsheet": kind = .sheet
        case "gslides": kind = .slides
        default: return nil
        }
        return googleTarget(from: "https://docs.google.com/\(kind == .doc ? "document" : (kind == .sheet ? "spreadsheets" : "presentation"))/d/\(id)/edit")
    }

    static func googleExportURL(_ target: GoogleTarget) -> URL? {
        switch target.kind {
        case .doc: return URL(string: "https://docs.google.com/document/d/\(target.id)/export?format=txt")
        case .slides: return URL(string: "https://docs.google.com/presentation/d/\(target.id)/export?format=txt")
        case .sheet:
            var text = "https://docs.google.com/spreadsheets/d/\(target.id)/export?format=csv"
            if let gid = target.gid { text += "&gid=\(gid)" }
            return URL(string: text)
        }
    }

    // MARK: doing it

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 40
        return URLSession(configuration: configuration)
    }()

    struct APIResult {
        var status: Int
        var json: Any?
        var error: String?
    }

    static func githubRequest(_ method: String, _ path: String, query: [URLQueryItem] = [], body: [String: Any]? = nil, token: String) async -> APIResult {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.github.com"
        components.path = path
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { return APIResult(status: 0, json: nil, error: "That address is not valid.") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("Satchel", forHTTPHeaderField: "User-Agent")
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanToken.isEmpty { request.setValue("Bearer " + cleanToken, forHTTPHeaderField: "Authorization") }
        if let body = body {
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 0
            let json = try? JSONSerialization.jsonObject(with: data)
            if (200..<300).contains(status) { return APIResult(status: status, json: json, error: nil) }
            let remaining = http?.value(forHTTPHeaderField: "x-ratelimit-remaining") ?? ""
            return APIResult(status: status, json: json, error: failureText(status: status, rateLimited: remaining == "0", hasToken: !cleanToken.isEmpty,
                                                                              message: (json as? [String: Any])?["message"] as? String))
        } catch {
            return APIResult(status: 0, json: nil, error: "Could not reach GitHub: \(error.localizedDescription)")
        }
    }

    static func failureText(status: Int, rateLimited: Bool, hasToken: Bool, message: String?) -> String {
        switch status {
        case 401: return "GitHub did not accept the token. Check it in Settings > Connections."
        case 403 where rateLimited: return hasToken ? "GitHub says too many requests were made. Try again later." : "GitHub limits requests without a token. Add one in Settings > Connections, or try again later."
        case 403: return "GitHub refused this" + (message.map { ": " + $0 } ?? ".") + (hasToken ? " The token may not have permission for it." : " It may need a token.")
        case 404: return hasToken ? "Not found. The name may be wrong, or the token may not have access to it." : "Not found. If it is a private repository, add a token in Settings > Connections."
        case 422: return "GitHub could not use that: " + (message ?? "invalid input") + "."
        default: return "GitHub answered with an error (\(status))" + (message.map { ": " + $0 } ?? ".")
        }
    }

    private static func clipText(_ text: String, _ limit: Int) -> String {
        let flat = text.replacingOccurrences(of: "\r\n", with: "\n")
        return flat.count > limit ? String(flat.prefix(limit)) + "\n[shortened]" : flat
    }

    private static func line(_ item: [String: Any]) -> String {
        let number = (item["number"] as? Int).map { "#\($0) " } ?? ""
        let title = (item["title"] as? String) ?? ""
        let user = ((item["user"] as? [String: Any])?["login"] as? String) ?? ""
        let state = (item["state"] as? String) ?? ""
        let date = String(((item["updated_at"] as? String) ?? "").prefix(10))
        return "\(number)\(title) [\(state)] by \(user), updated \(date)"
    }

    static func run(_ name: String, args: [String: Any], token: String, bridge: GoogleBridge? = nil) async -> String {
        if Connectors.handles(name) { return await Connectors.run(name, args: args) }
        func s(_ key: String) -> String { text(args[key]).trimmingCharacters(in: .whitespacesAndNewlines) }
        if googleReadNames.union(googleWriteNames).contains(name) { return await googleRun(name, args: args, bridge: bridge) }

        func repo() -> String? { normalizeRepo(s("repo")) }
        let badRepo = "ERROR: the repository must be written as owner/name, for example art-ship-it/satchel."
        switch name {
        case "github_search":
            let query = s("query")
            if query.isEmpty { return "ERROR: give some search words." }
            let kind = s("kind").lowercased()
            let endpoint = kind == "issues" ? "issues" : (kind == "code" ? "code" : "repositories")
            let result = await githubRequest("GET", "/search/\(endpoint)", query: [URLQueryItem(name: "q", value: query), URLQueryItem(name: "per_page", value: "8")], token: token)
            if let error = result.error { return "ERROR: " + error }
            let items = ((result.json as? [String: Any])?["items"] as? [[String: Any]]) ?? []
            if items.isEmpty { return "Nothing found." }
            return items.map { item -> String in
                if endpoint == "repositories" {
                    return "\((item["full_name"] as? String) ?? ""): \((item["description"] as? String) ?? "no description") (\((item["stargazers_count"] as? Int) ?? 0) stars)"
                }
                if endpoint == "code" {
                    let r = ((item["repository"] as? [String: Any])?["full_name"] as? String) ?? ""
                    return "\(r): \((item["path"] as? String) ?? "")"
                }
                let r = ((item["repository_url"] as? String) ?? "").replacingOccurrences(of: "https://api.github.com/repos/", with: "")
                return r + " " + line(item)
            }.joined(separator: "\n")

        case "github_list":
            let rawRepo = s("repo")
            if rawRepo.isEmpty {
                if token.trimmingCharacters(in: .whitespaces).isEmpty { return "ERROR: listing your own repositories needs a token. Add one in Settings > Connections, or give a repository." }
                let result = await githubRequest("GET", "/user/repos", query: [URLQueryItem(name: "sort", value: "updated"), URLQueryItem(name: "per_page", value: "20")], token: token)
                if let error = result.error { return "ERROR: " + error }
                let items = (result.json as? [[String: Any]]) ?? []
                if items.isEmpty { return "No repositories found." }
                return items.map { "\(($0["full_name"] as? String) ?? "") \(($0["private"] as? Bool) == true ? "(private)" : "(public)"): \(($0["description"] as? String) ?? "no description")" }.joined(separator: "\n")
            }
            guard let r = normalizeRepo(rawRepo) else { return badRepo }
            let wantsPulls = s("kind").lowercased().hasPrefix("pull")
            let state = ["open", "closed", "all"].contains(s("state").lowercased()) ? s("state").lowercased() : "open"
            let result = await githubRequest("GET", "/repos/\(r)/\(wantsPulls ? "pulls" : "issues")",
                                             query: [URLQueryItem(name: "state", value: state), URLQueryItem(name: "per_page", value: "20")], token: token)
            if let error = result.error { return "ERROR: " + error }
            var items = (result.json as? [[String: Any]]) ?? []
            if !wantsPulls { items = items.filter { $0["pull_request"] == nil } }
            if items.isEmpty { return "No \(state) \(wantsPulls ? "pull requests" : "issues") found in \(r)." }
            return items.map { line($0) }.joined(separator: "\n")

        case "github_read":
            guard let r = repo() else { return badRepo }
            var path = s("path")
            while path.hasPrefix("/") { path.removeFirst() }
            if path.contains("..") { return "ERROR: that path is not allowed." }
            var query: [URLQueryItem] = []
            if !s("ref").isEmpty { query.append(URLQueryItem(name: "ref", value: s("ref"))) }
            let result = await githubRequest("GET", "/repos/\(r)/contents" + (path.isEmpty ? "" : "/" + path), query: query, token: token)
            if let error = result.error { return "ERROR: " + error }
            if let list = result.json as? [[String: Any]] {
                return list.map { "\(($0["type"] as? String) == "dir" ? "folder" : "file")  \(($0["path"] as? String) ?? "")" }.joined(separator: "\n")
            }
            guard let file = result.json as? [String: Any], (file["type"] as? String) == "file" else { return "ERROR: that is not a file or folder GitHub can show." }
            if ((file["size"] as? Int) ?? 0) > 400_000 { return "ERROR: that file is too large to read here." }
            guard let encoded = file["content"] as? String,
                  let data = Data(base64Encoded: encoded.replacingOccurrences(of: "\n", with: "")),
                  let content = String(data: data, encoding: .utf8) else { return "ERROR: that file is not plain text." }
            return content

        case "github_issue":
            guard let r = repo() else { return badRepo }
            guard let number = Int(s("number")), number > 0 else { return "ERROR: give the issue or pull request number." }
            let issue = await githubRequest("GET", "/repos/\(r)/issues/\(number)", token: token)
            if let error = issue.error { return "ERROR: " + error }
            guard let item = issue.json as? [String: Any] else { return "ERROR: GitHub sent something unexpected." }
            var out = (item["pull_request"] != nil ? "Pull request " : "Issue ") + line(item) + "\n\n" + clipText((item["body"] as? String) ?? "(no description)", 3500)
            let comments = await githubRequest("GET", "/repos/\(r)/issues/\(number)/comments", query: [URLQueryItem(name: "per_page", value: "8")], token: token)
            if let list = comments.json as? [[String: Any]], !list.isEmpty {
                out += "\n\nComments:"
                for comment in list {
                    let who = ((comment["user"] as? [String: Any])?["login"] as? String) ?? ""
                    out += "\n- \(who): " + clipText((comment["body"] as? String) ?? "", 700)
                }
            }
            return out

        case "github_create_issue":
            guard let r = repo() else { return badRepo }
            if token.trimmingCharacters(in: .whitespaces).isEmpty { return "ERROR: creating an issue needs a token. Add one in Settings > Connections." }
            if s("title").isEmpty { return "ERROR: an issue needs a title." }
            let result = await githubRequest("POST", "/repos/\(r)/issues", body: ["title": s("title"), "body": text(args["body"])], token: token)
            if let error = result.error { return "ERROR: " + error }
            let created = result.json as? [String: Any]
            return "Created issue #\((created?["number"] as? Int) ?? 0): \((created?["html_url"] as? String) ?? "")"

        case "github_comment":
            guard let r = repo() else { return badRepo }
            if token.trimmingCharacters(in: .whitespaces).isEmpty { return "ERROR: commenting needs a token. Add one in Settings > Connections." }
            guard let number = Int(s("number")), number > 0 else { return "ERROR: give the issue or pull request number." }
            if s("body").isEmpty { return "ERROR: a comment needs some text." }
            let result = await githubRequest("POST", "/repos/\(r)/issues/\(number)/comments", body: ["body": text(args["body"])], token: token)
            if let error = result.error { return "ERROR: " + error }
            return "Comment added: \(((result.json as? [String: Any])?["html_url"] as? String) ?? "")"

        default: return "ERROR: there is no tool called \(name)."
        }
    }

    static func googleRead(_ link: String) async -> String {
        var target = googleTarget(from: link)
        if target == nil, link.hasPrefix("/") || link.hasPrefix("~") {
            let url = URL(fileURLWithPath: (link as NSString).expandingTildeInPath)
            let ext = url.pathExtension.lowercased()
            guard ["gdoc", "gsheet", "gslides"].contains(ext) else { return "ERROR: that is not a Google Docs, Sheets or Slides file." }
            let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
            guard size > 0, size < 50_000, let data = try? Data(contentsOf: url) else { return "ERROR: that file could not be read." }
            target = googleTarget(fromPointerFile: data, fileExtension: ext)
        }
        guard let found = target, let url = googleExportURL(found) else {
            return "ERROR: that is not a Google Docs, Sheets or Slides address. It should start with https://docs.google.com/document, /spreadsheets or /presentation."
        }
        var request = URLRequest(url: url)
        request.setValue("Satchel", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            let type = (http?.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
            if let status = http?.statusCode, status == 404 { return "ERROR: Google could not find that file." }
            if (http?.statusCode ?? 0) >= 400 || type.contains("text/html") || (response.url?.host ?? "").contains("accounts.google") {
                return "ERROR: this file is private, so Google would not give it to Satchel. Set its sharing to “Anyone with the link can view”, or download it as a Word, Excel or PowerPoint file into your Satchel folder, which Satchel can read."
            }
            guard var content = String(data: data, encoding: .utf8) else { return "ERROR: the file could not be read as text." }
            if content.hasPrefix("\u{FEFF}") { content.removeFirst() }
            if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "The file is empty." }
            let note = found.kind == .sheet ? "(Only one sheet is read: " + (found.gid.map { "the tab with gid \($0)" } ?? "the first tab") + ". To read another tab, open it and use that web address.)\n\n" : ""
            return note + content
        } catch {
            return "ERROR: could not reach Google: \(error.localizedDescription)"
        }
    }

    // MARK: the secrets file

    /// The GitHub token and the Google script address and key live in one small file inside the Satchel folder,
    /// readable only by your Mac account.
    static func readSecret(_ name: String, from url: URL) -> String {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return "" }
        return object[name] ?? ""
    }

    static func writeSecret(_ name: String, _ value: String, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var object: [String: String] = [:]
        if let data = try? Data(contentsOf: url), let existing = try? JSONSerialization.jsonObject(with: data) as? [String: String] { object = existing }
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { object.removeValue(forKey: name) } else { object[name] = clean }
        if object.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            return
        }
        let data = try JSONSerialization.data(withJSONObject: object)
        // Create the private temporary file with mode 0600 from the start, then swap it in,
        // so the secrets are never briefly readable by other accounts.
        let fm = FileManager.default
        let temp = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        guard fm.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw NSError(domain: "Satchel.Connections", code: 1, userInfo: [NSLocalizedDescriptionKey: L("The file could not be written.")])
        }
        do {
            if fm.fileExists(atPath: url.path) {
                _ = try fm.replaceItemAt(url, withItemAt: temp, backupItemName: nil, options: .usingNewMetadataOnly)
            } else {
                try fm.moveItem(at: temp, to: url)
            }
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
    }

    static func writeToken(_ token: String, to url: URL) throws { try writeSecret("githubToken", token, to: url) }
    static func readToken(from url: URL) -> String { readSecret("githubToken", from: url) }
}

// MARK: Google full access (a small script in the person's own Google account)

/// Calls the script the person deployed in their own Google account. Satchel never signs in to Google itself.
struct GoogleBridge {
    var url: URL
    var key: String

    /// Apps Script answers a POST with a redirect to the result, which has to be fetched with a plain GET.
    private final class RedirectToGet: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            var next = request
            next.httpMethod = "GET"
            next.httpBody = nil
            next.httpBodyStream = nil
            next.setValue(nil, forHTTPHeaderField: "Content-Type")
            completionHandler(next)
        }
    }

    func call(_ action: String, _ args: [String: Any]) async -> (ok: Bool, text: String) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let body = try? JSONSerialization.data(withJSONObject: ["key": key, "action": action, "args": args] as [String: Any]) else {
            return (false, "That request could not be built.")
        }
        request.httpBody = body
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 90
        let session = URLSession(configuration: configuration)
        do {
            let (data, _) = try await session.data(for: request, delegate: RedirectToGet())
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return (false, "Google did not run the script. Check that it is deployed as a web app that runs as you and that anyone can open it, then press Test again.")
            }
            if (object["ok"] as? Bool) == true { return (true, (object["result"] as? String) ?? "Done.") }
            return (false, (object["error"] as? String) ?? "The script reported an error.")
        } catch {
            return (false, "Could not reach Google: \(error.localizedDescription)")
        }
    }
}

extension Connections {
    private static func argText(_ value: Any?) -> String {
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    static func editSummary(_ op: String) -> String {
        switch op {
        case "doc_append": return "add text to the end of a Google Doc"
        case "doc_replace": return "find and replace text in a Google Doc"
        case "sheet_write": return "write cells in a Google Sheet"
        case "sheet_append": return "add rows to a Google Sheet"
        case "slides_add": return "add a slide to a Google Slides file"
        case "slides_replace": return "find and replace text in Google Slides"
        default: return op
        }
    }

    /// The file id from an address, or from an id that was given on its own.
    static func googleID(from input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let target = googleTarget(from: text) { return target.id }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
        if let url = URL(string: text), let host = url.host?.lowercased(), host == "drive.google.com" || host == "docs.google.com" {
            let parts = url.path.split(separator: "/").map(String.init)
            if let index = parts.firstIndex(of: "d"), index + 1 < parts.count {
                let id = parts[index + 1]
                if id.count >= 20, id.unicodeScalars.allSatisfy({ allowed.contains($0) }) { return id }
            }
            return nil
        }
        if text.count >= 20, text.count <= 120, text.unicodeScalars.allSatisfy({ allowed.contains($0) }) { return text }
        return nil
    }

    /// The address Google gives a deployed script. Only this form is accepted, so the secret key is never sent anywhere else.
    static func validScriptURL(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), url.scheme == "https", url.host?.lowercased() == "script.google.com",
              url.path.contains("/macros/"), url.path.hasSuffix("/exec") else { return nil }
        return url
    }

    /// Rows from a JSON list of lists, a JSON list (one row), or plain text with one row per line and cells split by tabs or " | ".
    static func parseRows(_ input: Any?) -> [[Any]]? {
        func clean(_ value: Any) -> Any {
            if value is NSNull { return "" }
            if let number = value as? NSNumber { return number }
            return (value as? String) ?? String(describing: value)
        }
        var object: Any? = input
        if let string = input as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return nil }
            if trimmed.hasPrefix("["), let data = trimmed.data(using: .utf8), let parsed = try? JSONSerialization.jsonObject(with: data) {
                object = parsed
            } else {
                let rows: [[Any]] = trimmed.components(separatedBy: "\n").map { line in
                    let cells = line.contains("\t") ? line.components(separatedBy: "\t") : line.components(separatedBy: " | ")
                    return cells.map { $0.trimmingCharacters(in: .whitespaces) as Any }
                }
                return rows
            }
        }
        if let grid = object as? [[Any]] { return grid.isEmpty ? nil : grid.map { $0.map(clean) } }
        if let row = object as? [Any] { return row.isEmpty ? nil : [row.map(clean)] }
        return nil
    }

    private static func pointerFileTarget(_ path: String) -> GoogleTarget? {
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        let ext = url.pathExtension.lowercased()
        guard ["gdoc", "gsheet", "gslides"].contains(ext) else { return nil }
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0, size < 50_000, let data = try? Data(contentsOf: url) else { return nil }
        return googleTarget(fromPointerFile: data, fileExtension: ext)
    }

    static func googleRun(_ name: String, args: [String: Any], bridge: GoogleBridge?) async -> String {
        func s(_ key: String) -> String { argText(args[key]).trimmingCharacters(in: .whitespacesAndNewlines) }
        let needsScript = "ERROR: this needs the full-access script. Set it up in Settings > Connections."
        func finish(_ result: (ok: Bool, text: String)) -> String { result.ok ? result.text : "ERROR: " + result.text }

        switch name {
        case "google_read":
            let link = s("link")
            if let bridge = bridge {
                let id = googleID(from: link) ?? ((link.hasPrefix("/") || link.hasPrefix("~")) ? pointerFileTarget(link)?.id : nil)
                if let id = id {
                    var request: [String: Any] = ["id": id]
                    if !s("sheet").isEmpty { request["sheet"] = s("sheet") }
                    if !s("range").isEmpty { request["range"] = s("range") }
                    return finish(await bridge.call("read", request))
                }
            }
            return await googleRead(link)

        case "google_find":
            guard let bridge = bridge else { return needsScript }
            return finish(await bridge.call("find", ["query": s("query")]))

        case "google_create":
            guard let bridge = bridge else { return needsScript }
            var kind = s("kind").lowercased()
            if kind == "document" { kind = "doc" }
            if kind == "spreadsheet" { kind = "sheet" }
            if kind == "presentation" || kind == "slide" || kind == "deck" { kind = "slides" }
            guard ["doc", "sheet", "slides"].contains(kind) else { return "ERROR: kind must be doc, sheet or slides." }
            if s("title").isEmpty { return "ERROR: give the new file a name." }
            var request: [String: Any] = ["kind": kind, "title": s("title")]
            if kind == "sheet", let rows = parseRows(args["text"]) { request["values"] = rows } else if !s("text").isEmpty { request["text"] = argText(args["text"]) }
            return finish(await bridge.call("create", request))

        case "google_edit":
            guard let bridge = bridge else { return needsScript }
            let op = s("op")
            guard let id = googleID(from: s("link")) else { return "ERROR: give the file's address or id. Use google_find to get it." }
            var request: [String: Any] = ["op": op, "id": id]
            switch op {
            case "doc_append":
                if s("text").isEmpty { return "ERROR: give the text to add." }
                request["text"] = argText(args["text"])
            case "doc_replace", "slides_replace":
                if s("find").isEmpty { return "ERROR: give the text to find." }
                request["find"] = argText(args["find"])
                request["replace"] = argText(args["replace"])
            case "sheet_write", "sheet_append":
                guard let rows = parseRows(args["values"]) else { return "ERROR: give the rows as a JSON list of lists, for example [[\"Name\",\"Score\"],[\"Ann\",5]]." }
                if rows.count > 200 || rows.contains(where: { $0.count > 30 }) { return "ERROR: that is too many cells for one change. Use at most 200 rows and 30 columns." }
                request["values"] = rows
                if op == "sheet_write" {
                    if s("range").isEmpty { return "ERROR: give the starting cell, for example B2." }
                    request["range"] = s("range")
                }
                if !s("sheet").isEmpty { request["sheet"] = s("sheet") }
            case "slides_add":
                if s("title").isEmpty && s("body").isEmpty { return "ERROR: give the slide a title or some text." }
                request["title"] = s("title")
                request["body"] = argText(args["body"])
            default:
                return "ERROR: op must be doc_append, doc_replace, sheet_write, sheet_append, slides_add or slides_replace."
            }
            return finish(await bridge.call("edit", request))

        default: return "ERROR: there is no tool called \(name)."
        }
    }

    static func makeScriptKey() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789")
        var generator = SystemRandomNumberGenerator()
        return String((0..<40).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &generator)] })
    }

    /// The script the person pastes into their own Google account. It has no code to delete, share or move files.
    static func googleScript(key: String) -> String {
        #"""
// Satchel connection for Google Docs, Sheets and Slides.
// It runs in your own Google account. A request only does anything if it carries your secret key.
// It can find, read, create and edit Docs, Sheets and Slides. It has no code to delete files,
// share them or change who can see them.
const KEY = '\#(key)';
const MAX_CELLS = 4000;
const TYPES = {
  doc: 'application/vnd.google-apps.document',
  sheet: 'application/vnd.google-apps.spreadsheet',
  slides: 'application/vnd.google-apps.presentation'
};

function doGet() {
  return reply({ ok: true, result: 'The Satchel script is running. Go back to Satchel and press Test.' });
}

function doPost(e) {
  try {
    const request = JSON.parse(e.postData.contents);
    if (!request || request.key !== KEY) {
      return reply({ ok: false, error: 'The key does not match. Make the script again in Satchel and deploy it again.' });
    }
    return reply({ ok: true, result: perform(request.action, request.args || {}) });
  } catch (err) {
    return reply({ ok: false, error: String(err && err.message ? err.message : err) });
  }
}

function reply(object) {
  return ContentService.createTextOutput(JSON.stringify(object)).setMimeType(ContentService.MimeType.JSON);
}

function perform(action, a) {
  switch (action) {
    case 'ping': return 'Connected as ' + Session.getEffectiveUser().getEmail();
    case 'find': return findFiles(a.query);
    case 'read': return readFile(a);
    case 'create': return createFile(a);
    case 'edit': return editFile(a);
    default: throw new Error('Unknown action: ' + action);
  }
}

function kindOf(mime) {
  if (mime === TYPES.doc) return 'Doc';
  if (mime === TYPES.sheet) return 'Sheet';
  if (mime === TYPES.slides) return 'Slides';
  return 'other';
}

function findFiles(query) {
  const clean = String(query || '').replace(/\\/g, '\\\\').replace(/'/g, "\\'");
  const kinds = Object.keys(TYPES).map(function (k) { return "mimeType = '" + TYPES[k] + "'"; }).join(' or ');
  let search = '(' + kinds + ') and trashed = false';
  if (clean) search += " and title contains '" + clean + "'";
  const files = DriveApp.searchFiles(search);
  const lines = [];
  while (files.hasNext() && lines.length < 10) {
    const file = files.next();
    lines.push(file.getName() + ' | ' + kindOf(file.getMimeType()) + ' | id ' + file.getId() + ' | edited ' +
      Utilities.formatDate(file.getLastUpdated(), Session.getScriptTimeZone(), 'yyyy-MM-dd'));
  }
  return lines.length ? lines.join('\n') : 'No matching files.';
}

function pickSheet(a) {
  const book = SpreadsheetApp.openById(a.id);
  const tabs = book.getSheets().map(function (s) { return s.getName(); });
  const sheet = a.sheet ? book.getSheetByName(a.sheet) : book.getSheets()[0];
  if (!sheet) throw new Error('There is no tab called ' + a.sheet + '. Tabs: ' + tabs.join(', '));
  return sheet;
}

function readFile(a) {
  const file = DriveApp.getFileById(a.id);
  const mime = file.getMimeType();
  const head = file.getName() + ' (' + kindOf(mime) + ')\n\n';
  if (mime === TYPES.doc) {
    return head + DocumentApp.openById(a.id).getBody().getText();
  }
  if (mime === TYPES.sheet) {
    const sheet = pickSheet(a);
    const tabs = sheet.getParent().getSheets().map(function (s) { return s.getName(); });
    const range = a.range ? sheet.getRange(a.range) : sheet.getDataRange();
    const rows = range.getDisplayValues();
    const width = rows.length ? rows[0].length : 1;
    const keep = Math.max(1, Math.floor(MAX_CELLS / width));
    const shown = rows.slice(0, keep).map(function (r) { return r.join(' | '); }).join('\n');
    return head + 'Tabs: ' + tabs.join(', ') + '\nReading: ' + sheet.getName() + '!' + range.getA1Notation() +
      (rows.length > keep ? ' (first ' + keep + ' rows)' : '') + '\n\n' + shown;
  }
  if (mime === TYPES.slides) {
    const slides = SlidesApp.openById(a.id).getSlides();
    return head + slides.map(function (slide, i) {
      const texts = slide.getShapes().map(function (shape) { return shape.getText().asString().trim(); })
        .filter(function (t) { return t; });
      return 'Slide ' + (i + 1) + ': ' + texts.join(' / ');
    }).join('\n');
  }
  throw new Error('That file is not a Google Doc, Sheet or Slides file.');
}

function writeRows(sheet, a1, values) {
  const rows = values.map(function (r) { return Array.isArray(r) ? r : [r]; });
  const width = rows.reduce(function (m, r) { return Math.max(m, r.length); }, 1);
  const padded = rows.map(function (r) {
    const copy = r.slice();
    while (copy.length < width) copy.push('');
    return copy;
  });
  const start = sheet.getRange(a1);
  sheet.getRange(start.getRow(), start.getColumn(), padded.length, width).setValues(padded);
  return padded.length;
}

function createFile(a) {
  const title = String(a.title || 'Untitled');
  if (a.kind === 'doc') {
    const doc = DocumentApp.create(title);
    if (a.text) doc.getBody().setText(String(a.text));
    return 'Created the Doc "' + title + '": ' + doc.getUrl() + ' (id ' + doc.getId() + ')';
  }
  if (a.kind === 'sheet') {
    const book = SpreadsheetApp.create(title);
    if (a.values && a.values.length) writeRows(book.getSheets()[0], 'A1', a.values);
    return 'Created the Sheet "' + title + '": ' + book.getUrl() + ' (id ' + book.getId() + ')';
  }
  if (a.kind === 'slides') {
    const deck = SlidesApp.create(title);
    return 'Created the Slides file "' + title + '": ' + deck.getUrl() + ' (id ' + deck.getId() + ')';
  }
  throw new Error('kind must be doc, sheet or slides');
}

function escapeRegex(text) {
  return String(text).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function editFile(a) {
  switch (a.op) {
    case 'doc_append': {
      const body = DocumentApp.openById(a.id).getBody();
      const lines = String(a.text).split('\n');
      lines.forEach(function (line) { body.appendParagraph(line); });
      return 'Added ' + lines.length + ' paragraph(s) to the end of the Doc.';
    }
    case 'doc_replace': {
      const body = DocumentApp.openById(a.id).getBody();
      const count = body.getText().split(String(a.find)).length - 1;
      if (count === 0) return 'The text was not found, so nothing changed.';
      body.replaceText(escapeRegex(a.find), String(a.replace || '').replace(/\$/g, '\\$'));
      return 'Replaced ' + count + ' place(s) in the Doc.';
    }
    case 'sheet_write': {
      const sheet = pickSheet(a);
      const count = writeRows(sheet, a.range || 'A1', a.values);
      return 'Wrote ' + count + ' row(s) starting at ' + (a.range || 'A1') + ' on the tab ' + sheet.getName() + '.';
    }
    case 'sheet_append': {
      const sheet = pickSheet(a);
      a.values.forEach(function (r) { sheet.appendRow(Array.isArray(r) ? r : [r]); });
      return 'Added ' + a.values.length + ' row(s) to the tab ' + sheet.getName() + '.';
    }
    case 'slides_add': {
      const deck = SlidesApp.openById(a.id);
      const slide = deck.appendSlide(SlidesApp.PredefinedLayout.TITLE_AND_BODY);
      const title = slide.getPlaceholder(SlidesApp.PlaceholderType.TITLE);
      const body = slide.getPlaceholder(SlidesApp.PlaceholderType.BODY);
      if (title && a.title) title.asShape().getText().setText(String(a.title));
      if (body && a.body) body.asShape().getText().setText(String(a.body));
      return 'Added slide ' + deck.getSlides().length + '.';
    }
    case 'slides_replace': {
      const count = SlidesApp.openById(a.id).replaceAllText(String(a.find), String(a.replace || ''), true);
      return 'Replaced ' + count + ' place(s) in the Slides file.';
    }
    default:
      throw new Error('Unknown change: ' + a.op);
  }
}
"""#
    }
}

/// The "Connections" block in Settings.
struct ConnectionsSettingsBlock: View {
    @EnvironmentObject var app: AppModel
    @State private var tokenText = ""
    @State private var scriptText = ""
    @State private var addressText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Built into Satchel: nothing is installed and no one else's code runs. For Satchel to use any of these, Actions must also be switched on in Computer control.")
                .font(.system(size: 11)).foregroundStyle(Brand.muted)

            Toggle(isOn: Binding(get: { app.githubEnabled }, set: { app.githubEnabled = $0; app.saveSettings() })) {
                Text("GitHub").font(.system(size: 12, weight: .semibold))
            }.toggleStyle(.switch)
            Text("Read repositories, files, issues and pull requests. Public repositories work without a token. A token lets Satchel see your private repositories and, only after you approve each one, create issues and comments.")
                .font(.system(size: 11)).foregroundStyle(Brand.muted)
            if app.githubEnabled {
                SecureField("GitHub token (optional)", text: $tokenText).textFieldStyle(.roundedBorder).font(.system(size: 12))
                HStack(spacing: 10) {
                    Button("Save token") { app.saveGitHubToken(tokenText); tokenText = "" }
                        .buttonStyle(.bordered).disabled(tokenText.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Test connection") { Task { await app.testGitHubConnection() } }.buttonStyle(.bordered)
                    if !app.githubToken.isEmpty {
                        Button("Remove token") { app.saveGitHubToken("") }.buttonStyle(.bordered)
                    }
                }
                Text(L(app.githubToken.isEmpty ? "No token saved." : "A token is saved in your Satchel folder, in Configuration, readable only by your Mac account. It is never shown again or written to the action log."))
                    .font(.system(size: 11)).foregroundStyle(Brand.muted)
                Text("Make one at github.com/settings/tokens. A fine-grained token limited to the repositories you choose is safest. Give it read access, and add write access to Issues only if you want Satchel to post for you.")
                    .font(.system(size: 11)).foregroundStyle(Brand.muted)
                if !app.connectionsStatus.isEmpty {
                    Text(app.connectionsStatus).font(.system(size: 11)).foregroundStyle(Brand.accent).textSelection(.enabled)
                }
            }

            Divider()

            Toggle(isOn: Binding(get: { app.googleEnabled }, set: { app.googleEnabled = $0; app.saveSettings() })) {
                Text("Google Docs, Sheets and Slides").font(.system(size: 12, weight: .semibold))
            }.toggleStyle(.switch)
            Text("Without any setup, Satchel can read files shared as “Anyone with the link can view”. For private files, and to find, create and edit files live, add the full-access script below. You do not need a Google developer account, only a normal Google account.")
                .font(.system(size: 11)).foregroundStyle(Brand.muted)
            if app.googleEnabled {
                Text("Full access, in four steps").font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.text)
                Text("1. Press Make my script, then Copy script.\n2. Press Open Google Apps Script, delete the sample code, paste, and press the save icon.\n3. Press Deploy, then New deployment, choose the type Web app, set Execute as to Me and Who has access to Anyone, and press Deploy. Google asks you to allow access. It says the app is not verified because you wrote it yourself: choose Advanced, then Go to the project.\n4. Copy the Web app address, paste it below, press Save address, then Test.")
                    .font(.system(size: 11)).foregroundStyle(Brand.muted)
                Text("“Anyone” only means Google does not ask for a sign-in. The script ignores every request that does not carry the long secret key that Satchel put in it. The script lives in your account, you can read all of it, and it has no code to delete or share files. Use a personal Google account. Some school or work accounts do not allow this.")
                    .font(.system(size: 11)).foregroundStyle(Brand.muted)
                HStack(spacing: 10) {
                    Button("Make my script") { scriptText = app.prepareGoogleScript() }.buttonStyle(.bordered)
                    Button("Open Google Apps Script") {
                        if let url = URL(string: "https://script.google.com/create") { NSWorkspace.shared.open(url) }
                    }.buttonStyle(.bordered)
                }
                if !scriptText.isEmpty {
                    ScrollView { Text(scriptText).font(.system(size: 10, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                        .frame(height: 130).padding(6)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Brand.surface))
                    Button("Copy script") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(scriptText, forType: .string)
                        app.googleStatus = "The script is copied. Paste it into Google Apps Script."
                    }.buttonStyle(.bordered)
                }
                TextField("Paste the Web app address here (it ends in /exec)", text: $addressText).textFieldStyle(.roundedBorder).font(.system(size: 12))
                HStack(spacing: 10) {
                    Button("Save address") { app.saveGoogleScriptAddress(addressText); addressText = "" }
                        .buttonStyle(.bordered).disabled(addressText.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Test") { Task { await app.testGoogleBridge() } }.buttonStyle(.bordered).disabled(app.googleBridge == nil)
                    if !app.googleScriptURL.isEmpty || !app.googleKey.isEmpty {
                        Button("Remove full access") { app.removeGoogleBridge(); scriptText = "" }.buttonStyle(.bordered)
                    }
                }
                Text(L(app.googleBridge == nil ? "Full access is not set up. Reading links shared by anyone works." : "Full access is set up. Satchel can find, read, create and edit your Google files, asking you first for every change."))
                    .font(.system(size: 11)).foregroundStyle(Brand.muted)
                if !app.googleStatus.isEmpty {
                    Text(app.googleStatus).font(.system(size: 11)).foregroundStyle(Brand.accent).textSelection(.enabled)
                }
            }
        }
    }
}
