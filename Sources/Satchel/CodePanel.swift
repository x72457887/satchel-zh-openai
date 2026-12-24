// Satchel · CodePanel.swift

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

/// Colours code in the code panel. It reads the code once, token by token, so it is fast and works offline.
enum SyntaxHighlighter {
    private static let baseColor = Color(red: 232 / 255, green: 236 / 255, blue: 228 / 255)
    private static let keywordColor = Color(red: 240 / 255, green: 140 / 255, blue: 80 / 255)
    private static let stringColor = Color(red: 160 / 255, green: 205 / 255, blue: 140 / 255)
    private static let commentColor = Color(red: 135 / 255, green: 142 / 255, blue: 150 / 255)
    private static let numberColor = Color(red: 222 / 255, green: 182 / 255, blue: 112 / 255)
    private static let typeColor = Color(red: 125 / 255, green: 190 / 255, blue: 210 / 255)
    private static let functionColor = Color(red: 236 / 255, green: 222 / 255, blue: 170 / 255)

    private static let keywords: Set<String> = [
        "if", "else", "elif", "for", "while", "do", "switch", "case", "default", "break", "continue", "return",
        "func", "function", "def", "fn", "let", "var", "const", "val", "static", "final", "class", "struct", "enum",
        "interface", "protocol", "extension", "impl", "trait", "type", "typealias", "import", "from", "export", "package",
        "module", "use", "public", "private", "protected", "internal", "open", "override", "init", "self", "this",
        "super", "new", "try", "catch", "except", "finally", "throw", "throws", "raise", "async", "await", "guard",
        "where", "in", "is", "as", "not", "and", "or", "lambda", "yield", "with", "pass", "global", "del", "mut",
        "None", "True", "False", "nil", "null", "true", "false", "undefined", "void", "int", "float", "double", "bool",
        "char", "long", "short", "unsigned", "signed", "then", "fi", "done", "esac", "echo", "local",
        "defer", "inout", "some", "any", "lazy", "weak", "unowned", "mutating", "namespace", "using", "template",
        "typename", "virtual", "abstract", "extends", "implements", "instanceof", "typeof", "delete", "readonly"
    ]

    private static let sqlKeywords: Set<String> = [
        "select", "from", "where", "insert", "into", "values", "update", "set", "delete", "create", "table", "drop",
        "alter", "add", "join", "left", "right", "inner", "outer", "full", "on", "group", "by", "order", "having",
        "limit", "offset", "as", "and", "or", "not", "null", "is", "in", "like", "between", "distinct", "union",
        "all", "case", "when", "then", "else", "end", "primary", "key", "foreign", "references", "index", "view",
        "count", "sum", "avg", "min", "max", "asc", "desc", "true", "false", "default", "unique", "constraint"
    ]

    private static let hashFamily: Set<String> = [
        "python", "py", "sh", "bash", "zsh", "shell", "console", "yaml", "yml", "ruby", "rb", "toml", "r", "perl",
        "pl", "dockerfile", "makefile", "make", "conf", "ini", "powershell", "ps1", "elixir"
    ]

    private static let markupFamily: Set<String> = ["html", "htm", "xml", "svg", "xhtml", "plist"]

    static func plain(_ code: String) -> AttributedString {
        var text = AttributedString(code)
        text.foregroundColor = baseColor
        return text
    }

    static func highlight(_ code: String, language: String) -> AttributedString {
        if code.utf8.count > 24000 { return plain(code) }
        let lang = language.lowercased().trimmingCharacters(in: .whitespaces)
        let hashComments = hashFamily.contains(lang)
        let dashComments = lang == "sql"
        let markup = markupFamily.contains(lang)
        let slashComments = !hashComments && !dashComments && !markup && lang != "json"
        let blockComments = slashComments || dashComments || lang == "css"

        let s = Array(code.unicodeScalars)
        let n = s.count
        var out = AttributedString()
        var plainStart = 0
        var i = 0

        func text(_ from: Int, _ to: Int) -> String {
            String(String.UnicodeScalarView(s[from..<to]))
        }

        func put(_ from: Int, _ to: Int, _ color: Color) {
            guard to > from else { return }
            var piece = AttributedString(text(from, to))
            piece.foregroundColor = color
            out.append(piece)
        }

        func token(_ from: Int, _ to: Int, _ color: Color) {
            put(plainStart, from, baseColor)
            put(from, to, color)
            plainStart = to
        }

        func isDigit(_ c: Unicode.Scalar) -> Bool { c.value >= 48 && c.value <= 57 }
        func isIdentStart(_ c: Unicode.Scalar) -> Bool {
            (c.value >= 65 && c.value <= 90) || (c.value >= 97 && c.value <= 122) || c == "_" || c == "$" || c.value > 127
        }
        func isIdentPart(_ c: Unicode.Scalar) -> Bool { isIdentStart(c) || isDigit(c) }

        func endOfLine(_ from: Int) -> Int {
            var j = from
            while j < n && s[j] != "\n" { j += 1 }
            return j
        }

        func find(_ pattern: [Unicode.Scalar], from: Int) -> Int? {
            var j = from
            while j + pattern.count <= n {
                var matches = true
                for k in 0..<pattern.count where s[j + k] != pattern[k] { matches = false; break }
                if matches { return j }
                j += 1
            }
            return nil
        }

        while i < n {
            let c = s[i]
            let next: Unicode.Scalar = i + 1 < n ? s[i + 1] : " "

            if blockComments && c == "/" && next == "*" {
                let end = find(["*", "/"], from: i + 2).map { $0 + 2 } ?? n
                token(i, end, commentColor)
                i = end
            } else if slashComments && c == "/" && next == "/" {
                let end = endOfLine(i)
                token(i, end, commentColor)
                i = end
            } else if hashComments && c == "#" {
                let end = endOfLine(i)
                token(i, end, commentColor)
                i = end
            } else if dashComments && c == "-" && next == "-" {
                let end = endOfLine(i)
                token(i, end, commentColor)
                i = end
            } else if markup && c == "<" && next == "!" && i + 3 < n && s[i + 2] == "-" && s[i + 3] == "-" {
                let end = find(["-", "-", ">"], from: i + 4).map { $0 + 3 } ?? n
                token(i, end, commentColor)
                i = end
            } else if c == "\"" || c == "'" || c == "`" {
                var end = i + 1
                if c == "\"" && next == "\"" && i + 2 < n && s[i + 2] == "\"" {
                    end = find(["\"", "\"", "\""], from: i + 3).map { $0 + 3 } ?? n
                } else {
                    while end < n {
                        if s[end] == "\\" { end += 2; continue }
                        if s[end] == c { end += 1; break }
                        if s[end] == "\n" && c != "`" { break }
                        end += 1
                    }
                    if end > n { end = n }
                }
                token(i, end, stringColor)
                i = end
            } else if isDigit(c) && (i == 0 || !isIdentPart(s[i - 1])) {
                var end = i + 1
                while end < n {
                    let d = s[end]
                    if isIdentPart(d) { end += 1 }
                    else if d == "." && end + 1 < n && isDigit(s[end + 1]) { end += 1 }
                    else { break }
                }
                token(i, end, numberColor)
                i = end
            } else if isIdentStart(c) {
                var end = i + 1
                while end < n && isIdentPart(s[end]) { end += 1 }
                let word = text(i, end)
                var color: Color? = nil
                let isKeyword: Bool
                if lang == "sql" {
                    isKeyword = sqlKeywords.contains(word.lowercased())
                } else if lang == "json" {
                    isKeyword = word == "true" || word == "false" || word == "null"
                } else {
                    isKeyword = keywords.contains(word)
                }
                if markup && i > 0 && (s[i - 1] == "<" || (i > 1 && s[i - 1] == "/" && s[i - 2] == "<")) {
                    color = keywordColor
                } else if isKeyword {
                    color = keywordColor
                } else if !markup {
                    var k = end
                    while k < n && (s[k] == " " || s[k] == "\t") { k += 1 }
                    if k < n && s[k] == "(" {
                        color = functionColor
                    } else if let first = word.unicodeScalars.first, first.value >= 65 && first.value <= 90 {
                        color = typeColor
                    }
                }
                if let color = color { token(i, end, color) }
                i = end
            } else {
                i += 1
            }
        }
        put(plainStart, n, baseColor)
        return out
    }
}

struct CodePanel: View {

    let source: String

    private var language: String {

        let first = source.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""

        return first.trimmingCharacters(in: .whitespaces).isEmpty ? "CODE" : String(first).uppercased()

    }

    private var code: String {

        let lines = source.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)

        return lines.count > 1 ? String(lines[1]) : String(lines[0])

    }

    var body: some View {

        VStack(alignment: .leading, spacing: 0) {

            HStack {

                Text(language).font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(Brand.gold)

                Spacer()

                Button {

                    NSPasteboard.general.clearContents()

                    NSPasteboard.general.setString(code, forType: .string)

                } label: {

                    Label("Copy code", systemImage: "doc.on.doc").font(.system(size: 10)).foregroundStyle(.white.opacity(0.8))

                }.buttonStyle(.plain)

            }.padding(10).background(Brand.isDark ? Color(hex: "303641")! : Color(red: 34/255, green: 43/255, blue: 39/255))

            ScrollView(.horizontal) {

                Text(SyntaxHighlighter.highlight(code, language: language))

                    .font(.system(size: 11, design: .monospaced))

                    .textSelection(.enabled)

                    .frame(maxWidth: .infinity, alignment: .leading)

                    .padding(12)

            }

            .background(Brand.isDark ? Color(hex: "171B22")! : Color(red: 25/255, green: 31/255, blue: 29/255))

        }

        .clipShape(RoundedRectangle(cornerRadius: 9))

    }

}
