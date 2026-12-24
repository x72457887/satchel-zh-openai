// Satchel · MessageViews.swift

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

struct MessageBubble: View {

    @EnvironmentObject var app: AppModel
    let message: ChatMessage

    private var isUser: Bool { message.role == "user" }

    var body: some View {
        if message.role == "action" {
            ActionRow(message: message)
        } else {
            bubble
        }
    }

    private var bubble: some View {

        HStack {

            if isUser { Spacer(minLength: 100) }

            VStack(alignment: .leading, spacing: 9) {

                HStack(spacing: 7) {

                    Image(systemName: isUser ? "person.fill" : "sparkle")

                        .font(.system(size: 10)).foregroundStyle(isUser ? Brand.muted : Brand.accent)

                    Text(L(isUser ? "YOU" : "SATCHEL"))

                        .font(.system(size: 9, weight: .bold)).tracking(1.2)

                        .foregroundStyle(isUser ? Brand.muted : Brand.accent)

                    Spacer()

                    Button { app.requestDeleteMessages([message.id]) } label: {
                        Image(systemName: "trash").font(.system(size: 10)).foregroundStyle(Brand.muted)
                    }.buttonStyle(.plain).help("Delete this message").accessibilityLabel("Delete this message")

                    if !isUser {

                        Button {
                            app.speak(message.content)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill").font(.system(size: 10)).foregroundStyle(Brand.green)
                        }.buttonStyle(.plain).help("Speak this reply").accessibilityLabel("Speak this reply")

                        Button {

                            NSPasteboard.general.clearContents()

                            NSPasteboard.general.setString(message.content, forType: .string)

                        } label: {

                            Image(systemName: "doc.on.doc").font(.system(size: 10)).foregroundStyle(Brand.muted)

                        }.buttonStyle(.plain).help("Copy answer").accessibilityLabel("Copy answer")

                    }

                }

                if let attachments = message.attachments, !attachments.isEmpty {
                    SentAttachmentsView(attachments: attachments)
                }

                if !message.content.isEmpty {
                    MarkdownContent(content: message.content)
                }

            }

            .padding(15)

            .frame(maxWidth: 720, alignment: .leading)

            .background(isUser ? Brand.userBubble : Brand.assistantBubble, in: RoundedRectangle(cornerRadius: 13))

            .overlay(RoundedRectangle(cornerRadius: 13).stroke(isUser ? Brand.gold.opacity(0.25) : Brand.green.opacity(0.12), lineWidth: 1))
            .contextMenu {
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(message.content, forType: .string)
                }
                if !isUser && app.isLastAssistantMessage(message.id) && app.canRedoLastExchange {
                    Button("Regenerate reply") { app.redoLastExchange(sendNow: true) }
                }
                if isUser && app.isLastUserMessage(message.id) && app.canRedoLastExchange {
                    Button("Edit and resend") { app.redoLastExchange(sendNow: false) }
                }
                Button("Delete message", role: .destructive) { app.requestDeleteMessages([message.id]) }
            }

            if !isUser { Spacer(minLength: 40) }

        }

        .padding(.horizontal, 26)

    }

}

struct MarkdownContent: View {

    let content: String

    private enum Block {
        case code(String)
        case heading(Int, String)
        case bullet(String, Int)
        case numbered(String, String)
        case quote(String)
        case table([[String]])
        case rule
        case paragraph(String)
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-"), trimmed.contains("|") else { return false }
        return trimmed.allSatisfy { "|-: ".contains($0) }
    }

    private static func tableCells(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func parse(_ content: String) -> [Block] {
        var blocks: [Block] = []
        let parts = content.components(separatedBy: "```")
        for (partIndex, part) in parts.enumerated() {
            if partIndex % 2 == 1 {
                blocks.append(.code(part))
                continue
            }
            let lines = part.components(separatedBy: "\n")
            var paragraph: [String] = []
            var i = 0
            while i < lines.count {
                let line = lines[i].trimmingCharacters(in: .whitespaces)
                if line.isEmpty {
                    if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))); paragraph = [] }
                    i += 1
                    continue
                }
                var handled = false
                if line.hasPrefix("#") {
                    let hashes = line.prefix(while: { $0 == "#" }).count
                    let rest = line.dropFirst(hashes)
                    if hashes <= 6, rest.first == " " {
                        handled = true
                        blocks.append(.heading(hashes, rest.trimmingCharacters(in: .whitespaces)))
                    }
                }
                if !handled, line.contains("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                    var rows = [tableCells(line)]
                    i += 2
                    while i < lines.count, lines[i].contains("|"), !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                        rows.append(tableCells(lines[i]))
                        i += 1
                    }
                    if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))); paragraph = [] }
                    blocks.append(.table(rows))
                    continue
                }
                if !handled, line == "---" || line == "***" || line == "___" {
                    handled = true
                    blocks.append(.rule)
                }
                if !handled, let marker = line.range(of: #"^[-*+•]\s+"#, options: .regularExpression) {
                    handled = true
                    let indent = lines[i].prefix(while: { $0 == " " || $0 == "\t" }).count / 2
                    blocks.append(.bullet(String(line[marker.upperBound...]), indent))
                }
                if !handled, let marker = line.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) {
                    handled = true
                    let number = String(line[line.startIndex..<marker.upperBound]).trimmingCharacters(in: .whitespaces)
                    blocks.append(.numbered(number, String(line[marker.upperBound...])))
                }
                if !handled, line.hasPrefix(">") {
                    handled = true
                    blocks.append(.quote(String(line.dropFirst()).trimmingCharacters(in: .whitespaces)))
                }
                if handled {
                    // A block of another kind ends any paragraph in progress; keep order by flushing first.
                    if !paragraph.isEmpty, let last = blocks.popLast() {
                        blocks.append(.paragraph(paragraph.joined(separator: "\n")))
                        paragraph = []
                        blocks.append(last)
                    }
                } else {
                    paragraph.append(line)
                }
                i += 1
            }
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
        }
        return blocks
    }

    private func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var result = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        // links use the app's own colour, not the system blue
        let linkRanges = result.runs.compactMap { $0.link != nil ? $0.range : nil }
        for range in linkRanges {
            result[range].foregroundColor = Brand.accent
            result[range].underlineStyle = .single
        }
        return result
    }

    var body: some View {
        let blocks = MarkdownContent.parse(content)
        VStack(alignment: .leading, spacing: 9) {
            ForEach(blocks.indices, id: \.self) { index in
                blockView(blocks[index])
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: Block) -> some View {
        switch block {
        case .code(let source):
            CodePanel(source: source)
        case .heading(let level, let text):
            Text(inline(text))
                .font(.system(size: level == 1 ? 18 : (level == 2 ? 16 : 14), weight: .semibold))
                .foregroundStyle(Brand.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        case .bullet(let text, let indent):
            HStack(alignment: .top, spacing: 8) {
                Text("•").foregroundStyle(Brand.accent)
                Text(inline(text)).foregroundStyle(Brand.ink).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 13))
            .padding(.leading, CGFloat(indent) * 16 + 4)
        case .numbered(let number, let text):
            HStack(alignment: .top, spacing: 8) {
                Text(number).foregroundStyle(Brand.accent)
                Text(inline(text)).foregroundStyle(Brand.ink).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 13))
            .padding(.leading, 4)
        case .quote(let text):
            HStack(spacing: 9) {
                Rectangle().fill(Brand.accent.opacity(0.6)).frame(width: 3)
                Text(inline(text)).font(.system(size: 13)).foregroundStyle(Brand.muted).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .table(let rows):
            tableView(rows)
        case .rule:
            Divider()
        case .paragraph(let text):
            Text(inline(text))
                .font(.system(size: 13))
                .foregroundStyle(Brand.ink)
                .textSelection(.enabled)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func tableView(_ rows: [[String]]) -> some View {
        let columns = rows.map { $0.count }.max() ?? 0
        return ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                ForEach(rows.indices, id: \.self) { row in
                    GridRow {
                        ForEach(0..<columns, id: \.self) { column in
                            Text(inline(column < rows[row].count ? rows[row][column] : ""))
                                .font(.system(size: 12, weight: row == 0 ? .semibold : .regular))
                                .foregroundStyle(Brand.ink)
                                .textSelection(.enabled)
                        }
                    }
                    if row == 0 { Divider() }
                }
            }
            .padding(10)
        }
        .background(Brand.background.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Brand.border, lineWidth: 1))
    }

}
