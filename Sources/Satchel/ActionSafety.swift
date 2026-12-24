// Satchel · ActionSafety.swift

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

/// Plain-language checks that make approvals clearer. They use nothing but Foundation so they can be tested on their own.
/// They warn the user; they do not replace the approval window, which is the real safeguard.
enum ActionSafety {
    /// Actions that are switched off for the rest of a message once outside text (an email, a file, a web page or an
    /// attachment) has been read. Such text could contain instructions written to trick the assistant.
    static let switchedOffAfterOutsideText: Set<String> = Set<String>(["run_command", "applescript", "run_shortcut", "type_text", "press_key"]).union(Connections.githubWriteNames).union(Connectors.writeNames)
    /// Actions whose results bring text from outside into the conversation.
    static let bringsInOutsideText: Set<String> = Set<String>(["mail_read", "mail_recent", "read_file"]).union(Connections.readOnlyNames)

    private static let commandWarnings: [(pattern: String, message: String)] = [
        (#"(^|[\s;&|(\"'`])rm\s"#, "Deletes files. They skip the Bin and cannot be recovered."),
        (#"\bfind\b.*(-delete|-exec\s+rm)"#, "Deletes the files it finds."),
        (#"(^|[\s;&|(\"'`])(mv|cp|rsync)\s"#, "Moves or copies files and can overwrite existing ones."),
        (#"(?<![>&0-9])>\s*(?!/dev/null)[^\s>&]"#, "Writes to a file and replaces what was in it."),
        (#"\b(chmod|chown|chflags|xattr)\b"#, "Changes who can use files, or their flags."),
        (#"\b(kill|killall|pkill)\b"#, "Stops running programs."),
        (#"\b(curl|wget)\b[^|]*\|\s*(sh|bash|zsh)\b"#, "Downloads code from the internet and runs it."),
        (#"\b(curl|wget|scp|sftp|ssh|nc|ncat)\b"#, "Connects to the internet or to another computer."),
        (#"\b(launchctl|crontab|defaults\s+write|networksetup|scutil|pmset|spctl|csrutil|tccutil|dscl|diskutil|hdiutil|security)\b"#, "Changes system settings or disks."),
        (#"\bgit\s+(push|reset\s+--hard|clean|checkout\s+--)"#, "Changes or discards work in a Git project."),
        (#"\b(brew|pip3?|npm|gem|cargo)\s+(install|uninstall|remove|upgrade)"#, "Installs or removes software."),
        (#"\b(eval|base64\s+(-d|--decode))\b"#, "Runs hidden or encoded code."),
        (#"(\.zshrc|\.zprofile|\.zshenv|\.bash_profile|\.bashrc|\.ssh/|launchagents|\.aws/|\.gnupg)"#, "Touches a startup file or a file that holds passwords or keys."),
    ]

    /// What a shell command could do, in plain words. Empty when nothing risky was spotted.
    static func warnings(forCommand command: String) -> [String] {
        let lowered = command.lowercased()
        var found: [String] = []
        for item in commandWarnings where lowered.range(of: item.pattern, options: .regularExpression) != nil {
            if !found.contains(item.message) { found.append(item.message) }
        }
        return found
    }

    /// What an AppleScript could do, in plain words.
    static func warnings(forScript script: String) -> [String] {
        let lowered = script.lowercased()
        var found: [String] = []
        if lowered.contains("do shell script") {
            found.append("Runs a shell command from inside the script.")
            for message in warnings(forCommand: lowered) where !found.contains(message) { found.append(message) }
        }
        if lowered.range(of: #"\b(delete|move to trash|empty the trash|empty trash)\b"#, options: .regularExpression) != nil {
            found.append("Deletes or trashes items.")
        }
        if lowered.range(of: #"\b(keystroke|key code)\b"#, options: .regularExpression) != nil {
            found.append("Types on your keyboard.")
        }
        if lowered.range(of: #"\b(shut down|restart|log out)\b"#, options: .regularExpression) != nil {
            found.append("Can restart, shut down or log out of your Mac.")
        }
        if lowered.range(of: #"\bsend\b"#, options: .regularExpression) != nil {
            found.append("May send a message.")
        }
        return found
    }

    private static let readSensitive: [(path: String, reason: String)] = [
        (".ssh", "This folder holds your private SSH keys."),
        (".gnupg", "This folder holds your private encryption keys."),
        (".aws", "This folder holds cloud account passwords."),
        (".config/gcloud", "This folder holds cloud account passwords."),
        (".kube", "This folder holds cluster passwords."),
        (".netrc", "This file holds saved passwords."),
        (".zsh_history", "Your command history can contain passwords."),
        (".bash_history", "Your command history can contain passwords."),
        ("Library/Keychains", "This is where macOS keeps saved passwords."),
        ("Library/Cookies", "Cookies can be used to sign in as you."),
        ("Library/Safari", "This holds your browsing data."),
        ("Library/Messages", "This holds your private messages."),
        ("Library/Mail", "This holds your mail files."),
        ("Library/Application Support/Google/Chrome", "This holds saved logins and browsing data."),
        ("Library/Application Support/Firefox", "This holds saved logins and browsing data."),
        ("Library/Application Support/AddressBook", "This holds your contacts."),
    ]

    private static let writeSensitive: [(path: String, reason: String)] = [
        (".zshrc", "A startup file. Anything added here runs every time Terminal opens."),
        (".zprofile", "A startup file. Anything added here runs every time you log in."),
        (".zshenv", "A startup file. Anything added here runs every time a shell starts."),
        (".bash_profile", "A startup file. Anything added here runs every time you log in."),
        (".bashrc", "A startup file. Anything added here runs every time Terminal opens."),
        (".profile", "A startup file. Anything added here runs every time you log in."),
        ("Library/LaunchAgents", "Programs placed here start automatically."),
    ]

    /// Why a path deserves extra care, or nil when it is an ordinary place. Reading is checked against places that
    /// hold secrets. Writing is also checked against startup files and system folders.
    static func sensitivePathReason(_ path: String, forWriting: Bool, home: String = NSHomeDirectory()) -> String? {
        let expanded = (path as NSString).expandingTildeInPath
        let resolved = URL(fileURLWithPath: expanded).resolvingSymlinksInPath().standardizedFileURL.path
        let homePath = URL(fileURLWithPath: home).resolvingSymlinksInPath().standardizedFileURL.path
        var homeRules = readSensitive
        if forWriting { homeRules += writeSensitive }
        for rule in homeRules {
            let base = homePath + "/" + rule.path
            if resolved == base || resolved.hasPrefix(base + "/") { return rule.reason }
        }
        var systemFolders = ["/var/db", "/private/var/db"]
        if forWriting {
            systemFolders += ["/etc", "/private/etc", "/Library/LaunchDaemons", "/Library/LaunchAgents", "/System", "/usr", "/bin", "/sbin"]
        }
        for folder in systemFolders where resolved == folder || resolved.hasPrefix(folder + "/") {
            return "This is a system location."
        }
        let name = URL(fileURLWithPath: resolved).lastPathComponent.lowercased()
        if name == ".env" || name.hasPrefix(".env.") { return "Files like this often hold passwords and keys." }
        if (name.hasPrefix("id_rsa") || name.hasPrefix("id_ed25519") || name.hasPrefix("id_ecdsa")) && !name.hasSuffix(".pub") {
            return "This looks like a private key."
        }
        return nil
    }

    /// Hides values that look like passwords, tokens or keys, so they do not end up in the action log.
    static func redact(_ text: String) -> String {
        let rules: [(pattern: String, template: String)] = [
            (#"(?i)(password|passwd|secret|token|api[_-]?key|apikey|access[_-]?key)(\s*[=:]\s*)("[^"]*"|'[^']*'|[^\s"']+)"#, "$1$2•••"),
            (#"(?i)(bearer\s+)[A-Za-z0-9._~+/=\-]{8,}"#, "$1•••"),
            (#"(?i)(\s--?(?:password|passwd|pass|token|secret|api-key|apikey)[=\s]+)("[^"]*"|'[^']*'|[^\s"']+)"#, "$1•••"),
            (#"\b(sk-[A-Za-z0-9_\-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9\-]{10,})"#, "•••"),
            (#"(https?://[^/\s:@]+:)[^@\s]+@"#, "$1•••@"),
        ]
        var out = text
        for rule in rules { out = out.replacingOccurrences(of: rule.pattern, with: rule.template, options: .regularExpression) }
        return out
    }

    private static let wholeDiskTargets: Set<String> = [
        "/", "~", "$home", "${home}", "/users", "/volumes", "/system", "/library", "/applications", "/usr", "/etc", "/var", "/bin",
        "~/documents", "~/desktop", "~/downloads", "~/library", "~/pictures", "~/movies", "~/music",
    ]

    private static func isWholeFolderTarget(_ token: String) -> Bool {
        var path = token
        for prefix in ["${home}", "$home"] where path.hasPrefix(prefix) { path = "~" + String(path.dropFirst(prefix.count)) }
        while path.hasSuffix("*") || (path.hasSuffix("/") && path.count > 1) { path.removeLast() }
        if path.isEmpty { return true }
        if wholeDiskTargets.contains(path) { return true }
        return path.range(of: #"^/(users|volumes)/[^/]+$"#, options: .regularExpression) != nil
    }

    /// Commands that would wipe a disk or a whole home folder. These are refused outright. Anything else risky is
    /// only warned about, because no list can catch every way of deleting files. The approval window is the safeguard.
    static func isCatastrophic(_ command: String) -> Bool {
        let lowered = command.lowercased()
        for fragment in ["mkfs", "diskutil erase", "diskutil partition", "dd if=", "dd of=/dev", ":(){", "> /dev/disk", ">/dev/disk"] where lowered.contains(fragment) {
            return true
        }
        let separators = CharacterSet(charactersIn: " \t\n;&|()`")
        let quotes = CharacterSet(charactersIn: "\"'")
        let tokens = lowered.components(separatedBy: separators).filter { !$0.isEmpty }.map { $0.trimmingCharacters(in: quotes) }
        var index = 0
        while index < tokens.count {
            if tokens[index] == "rm" {
                var recursive = false
                var targets: [String] = []
                var next = index + 1
                while next < tokens.count, tokens[next] != "rm" {
                    let token = tokens[next]
                    if token == "--recursive" || (token.hasPrefix("-") && !token.hasPrefix("--") && token.contains("r")) {
                        recursive = true
                    } else if !token.hasPrefix("-") {
                        targets.append(token)
                    }
                    next += 1
                }
                if recursive && targets.contains(where: { isWholeFolderTarget($0) }) { return true }
                index = next
            } else {
                index += 1
            }
        }
        return false
    }
}

enum ActionLog {
    struct Entry: Identifiable, Equatable {
        let id: Int
        let when: Date?
        let action: String
        let details: String
        let result: String
    }

    /// Turns the text of actions.log into entries, newest first. Lines that do not fit the format are skipped.
    /// Each line reads: time | action | details | result
    static func parse(_ text: String, limit: Int = 40) -> [Entry] {
        let formatter = ISO8601DateFormatter()
        var entries: [Entry] = []
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        for (number, line) in lines.enumerated() {
            let parts = line.components(separatedBy: " | ")
            guard parts.count >= 4 else { continue }
            entries.append(Entry(id: number, when: formatter.date(from: parts[0]), action: parts[1],
                                 details: parts[2], result: parts[3...].joined(separator: " | ")))
        }
        return Array(entries.reversed().prefix(max(0, limit)))
    }

    /// Reads at most the last `maxBytes` of the file, so a big log never slows the window down.
    static func recent(at url: URL, limit: Int = 40, maxBytes: Int = 120_000) -> [Entry] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        try? handle.seek(toOffset: start)
        let data = (try? handle.readToEnd()) ?? Data()
        var text = String(decoding: data, as: UTF8.self)
        if start > 0, let newline = text.firstIndex(of: "\n") { text = String(text[text.index(after: newline)...]) }
        return parse(text, limit: limit)
    }
}
