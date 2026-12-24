// Satchel · DocumentReader.swift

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

/// Removes emoji so the assistant's replies stay plain, whatever the model tries to do.
enum EmojiFilter {
    private static func isEmojiScalar(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        if value == 0xFE0F || value == 0x20E3 { return true }
        let properties = scalar.properties
        if properties.isEmojiPresentation { return true }
        if properties.isEmoji && value >= 0x2600 { return true }
        return false
    }

    static func strip(_ text: String) -> String {
        var output = String.UnicodeScalarView()
        var removedLast = false
        var skipSpace = false
        for scalar in text.unicodeScalars {
            if scalar.value == 0x200D && removedLast { continue }
            if isEmojiScalar(scalar) {
                removedLast = true
                skipSpace = true
                continue
            }
            removedLast = false
            if skipSpace && scalar == " " {
                skipSpace = false
                if let last = output.last, last != " ", last != "\n" { output.append(scalar) }
                continue
            }
            skipSpace = false
            output.append(scalar)
        }
        return String(output)
    }
}

/// Reads Excel (.xlsx) and PowerPoint (.pptx) files by unpacking them with the Mac's built-in unzip tool.
/// Nothing leaves the Mac and nothing is written to disk.
enum OfficeReader {
    private static func unzip(_ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    static func entries(in url: URL) -> [String] {
        guard let data = unzip(["-Z1", url.path]), let text = String(data: data, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").map { String($0) }
    }

    static func entry(_ name: String, in url: URL) -> Data? {
        unzip(["-p", url.path, name])
    }

    private static func run(_ delegate: XMLParserDelegate, _ data: Data) {
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
    }

    private static func number(in name: String) -> Int {
        Int(name.filter { $0.isNumber }) ?? 0
    }

    // MARK: PowerPoint

    static func readPPTX(_ url: URL, budget: Int) -> String {
        let names = entries(in: url)
        let slides = names
            .filter { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }
            .sorted { number(in: $0) < number(in: $1) }
        var out = ""
        for name in slides {
            if out.utf8.count > budget { break }
            guard let data = entry(name, in: url) else { continue }
            let collector = OfficeTextCollector(textTag: "a:t", paragraphTag: "a:p")
            run(collector, data)
            let slideNumber = number(in: name)
            out += "Slide \(slideNumber):\n" + collector.out.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
            let notesName = "ppt/notesSlides/notesSlide\(slideNumber).xml"
            if names.contains(notesName), let notesData = entry(notesName, in: url) {
                let notes = OfficeTextCollector(textTag: "a:t", paragraphTag: "a:p")
                run(notes, notesData)
                let text = notes.out.trimmingCharacters(in: .whitespacesAndNewlines)
                if text.count > 2 { out += "Speaker notes: " + text + "\n" }
            }
            out += "\n"
        }
        return out
    }

    // MARK: Excel

    static func readXLSX(_ url: URL, budget: Int) -> String {
        var shared: [String] = []
        if let data = entry("xl/sharedStrings.xml", in: url) {
            let parser = OfficeSharedStrings()
            run(parser, data)
            shared = parser.strings
        }
        var sheetList: [(name: String, path: String)] = []
        if let workbook = entry("xl/workbook.xml", in: url), let rels = entry("xl/_rels/workbook.xml.rels", in: url) {
            let workbookParser = OfficeWorkbookParser()
            run(workbookParser, workbook)
            let relsParser = OfficeWorkbookParser()
            run(relsParser, rels)
            for sheet in workbookParser.sheets {
                guard let target = relsParser.targets[sheet.rid] else { continue }
                let path = target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target
                sheetList.append((name: sheet.name, path: path))
            }
        }
        if sheetList.isEmpty {
            let names = entries(in: url)
                .filter { $0.hasPrefix("xl/worksheets/sheet") && $0.hasSuffix(".xml") }
                .sorted { number(in: $0) < number(in: $1) }
            for name in names { sheetList.append((name: "Sheet \(number(in: name))", path: name)) }
        }
        var out = ""
        for sheet in sheetList {
            let remaining = budget - out.utf8.count
            if remaining <= 0 { break }
            guard let data = entry(sheet.path, in: url) else { continue }
            let parser = OfficeSheetParser(shared: shared, budget: remaining)
            run(parser, data)
            out += "Sheet: \(sheet.name)\n" + parser.out + "\n"
        }
        return out
    }
}

/// Collects the text of one kind of element, adding a line break after each paragraph.
final class OfficeTextCollector: NSObject, XMLParserDelegate {
    let textTag: String
    let paragraphTag: String
    var out = ""
    private var inText = false

    init(textTag: String, paragraphTag: String) {
        self.textTag = textTag
        self.paragraphTag = paragraphTag
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == textTag { inText = true }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inText { out += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == textTag {
            inText = false
        } else if elementName == paragraphTag {
            out += "\n"
        }
    }
}

/// Reads the shared string table of a spreadsheet.
final class OfficeSharedStrings: NSObject, XMLParserDelegate {
    var strings: [String] = []
    private var current = ""
    private var inItem = false
    private var inText = false
    private var phoneticDepth = 0

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "si": inItem = true; current = ""
        case "rPh": phoneticDepth += 1
        case "t": if inItem && phoneticDepth == 0 { inText = true }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inText { current += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "t": inText = false
        case "rPh": phoneticDepth = max(0, phoneticDepth - 1)
        case "si": strings.append(current); inItem = false
        default: break
        }
    }
}

/// Reads sheet names and the links that point to each sheet file.
final class OfficeWorkbookParser: NSObject, XMLParserDelegate {
    var sheets: [(name: String, rid: String)] = []
    var targets: [String: String] = [:]

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "sheet" {
            sheets.append((name: attributeDict["name"] ?? "Sheet", rid: attributeDict["r:id"] ?? ""))
        } else if elementName == "Relationship" {
            targets[attributeDict["Id"] ?? ""] = attributeDict["Target"] ?? ""
        }
    }
}

/// Turns one worksheet into tab-separated rows.
final class OfficeSheetParser: NSObject, XMLParserDelegate {
    let shared: [String]
    let budget: Int
    var out = ""
    private var rowCells: [Int: String] = [:]
    private var rowCount = 0
    private var cellColumn = 0
    private var cellType = ""
    private var value = ""
    private var collecting = false

    init(shared: [String], budget: Int) {
        self.shared = shared
        self.budget = budget
    }

    static func columnIndex(_ reference: String) -> Int {
        var number = 0
        for scalar in reference.unicodeScalars {
            guard scalar.value >= 65 && scalar.value <= 90 else { break }
            number = number * 26 + Int(scalar.value - 64)
        }
        return max(number - 1, 0)
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "row":
            rowCells = [:]
        case "c":
            cellType = attributeDict["t"] ?? ""
            cellColumn = OfficeSheetParser.columnIndex(attributeDict["r"] ?? "")
            value = ""
        case "v", "t":
            collecting = true
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if collecting { value += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "v", "t":
            collecting = false
        case "c":
            var text = value
            if cellType == "s" {
                if let index = Int(value.trimmingCharacters(in: .whitespaces)), index >= 0, index < shared.count {
                    text = shared[index]
                } else {
                    text = ""
                }
            } else if cellType == "b" {
                text = value == "1" ? "TRUE" : "FALSE"
            }
            if !text.isEmpty { rowCells[cellColumn] = text }
        case "row":
            if let last = rowCells.keys.max() {
                let width = min(last, 200)
                var cells: [String] = []
                for column in 0...width { cells.append(rowCells[column] ?? "") }
                var line = cells.joined(separator: "\t")
                while line.hasSuffix("\t") { line.removeLast() }
                out += line + "\n"
                rowCount += 1
                if out.utf8.count > budget || rowCount >= 500 { parser.abortParsing() }
            }
        default:
            break
        }
    }
}

/// Reads text out of documents and images, entirely on this Mac.
enum DocumentReader {
    struct Result {
        var text: String
        var note: String
    }

    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp"]

    static func isImage(_ url: URL) -> Bool {
        imageExtensions.contains(url.pathExtension.lowercased())
    }

    /// Reads the start of a text file. Returns nil for files that are not text, such as pictures or archives.
    private static func readString(_ url: URL, maxBytes: Int = 8_000_000) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: maxBytes)) ?? Data()
        if data.isEmpty { return "" }
        if data.prefix(4096).contains(0) { return nil }
        // A cut-off file can end in the middle of a character, so allow a few bytes to be dropped.
        for cut in 0...3 where data.count > cut {
            if let text = String(data: data.dropLast(cut), encoding: .utf8) { return text }
        }
        return String(data: data, encoding: .isoLatin1)
    }

    static func readText(from url: URL, limit: Int = 20000) -> Result {
        let ext = url.pathExtension.lowercased()
        var body = ""
        var note = ""
        let fileSize = ((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize) ?? 0
        if fileSize > 150_000_000 {
            return Result(text: "", note: "That file is larger than 150 MB, so only its name was supplied. Try a smaller part of it.")
        }
        switch ext {
        case "pdf":
            if let document = PDFDocument(url: url) {
                let direct = (document.string ?? "").trimmedText
                if direct.count > 20 {
                    body = direct
                } else {
                    var pieces: [String] = []
                    let pages = min(document.pageCount, 4)
                    for index in 0..<pages {
                        guard let page = document.page(at: index) else { continue }
                        let image = page.thumbnail(of: CGSize(width: 1300, height: 1800), for: .mediaBox)
                        if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                            pieces.append(recogniseText(in: cgImage))
                        }
                    }
                    body = pieces.joined(separator: "\n\n")
                    note = "This PDF has no text layer, so its first \(pages) page(s) were read with on-device OCR."
                }
            } else {
                note = "That PDF could not be opened."
            }
        case "rtf", "rtfd", "doc", "docx", "odt":
            if let attributed = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) {
                body = attributed.string
            } else {
                note = "That document could not be read."
            }
        case "html", "htm":
            if let raw = readString(url) { body = WebSearch.htmlToText(raw) }
        case "xlsx", "xlsm":
            body = OfficeReader.readXLSX(url, budget: limit + 4000)
            if body.trimmedText.isEmpty { note = "No text could be read from that spreadsheet, so only its name was supplied." }
            else { note = "This is a spreadsheet. Each row is on its own line with the columns separated by tabs." }
        case "pptx":
            body = OfficeReader.readPPTX(url, budget: limit + 4000)
            if body.trimmedText.isEmpty { note = "No text could be read from that presentation, so only its name was supplied." }
        case "xls", "ppt", "pages", "numbers", "key":
            note = "This type of file cannot be read yet, so only its name was supplied. Saving it as .xlsx, .pptx or PDF first will work."
        default:
            if let raw = readString(url) {
                body = raw
            } else {
                note = "This is not a plain text file, so only its name was supplied."
            }
        }
        body = body.trimmedText
        if body.count > limit {
            body = String(body.prefix(limit))
            note += (note.isEmpty ? "" : " ") + "Only the first \(limit) characters were included."
        }
        return Result(text: body, note: note)
    }

    static func recogniseText(in image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return "" }
        let observations = request.results ?? []
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    /// Where a piece of text is on a picture. x and y are the middle, from 0 to 1, with y counted from the top.
    struct TextBox {
        let text: String
        let x: Double
        let y: Double
    }

    /// Every line of text on a picture with its position, in reading order.
    static func recogniseLines(in image: CGImage) -> [TextBox] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return [] }
        var boxes: [TextBox] = []
        for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let rect = observation.boundingBox
            boxes.append(TextBox(text: candidate.string, x: Double(rect.midX), y: Double(1 - rect.midY)))
        }
        return boxes.sorted { abs($0.y - $1.y) > 0.008 ? $0.y < $1.y : $0.x < $1.x }
    }

    /// Finds the words in a picture and returns the middle of just those words, not the whole line they are in.
    static func findText(_ query: String, in image: CGImage) -> [TextBox] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return [] }
        var boxes: [TextBox] = []
        for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let line = candidate.string
            var searchFrom = line.startIndex
            while searchFrom < line.endIndex,
                  let range = line.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: searchFrom..<line.endIndex) {
                var rect = observation.boundingBox
                if let part = try? candidate.boundingBox(for: range) { rect = part.boundingBox }
                boxes.append(TextBox(text: line, x: Double(rect.midX), y: Double(1 - rect.midY)))
                searchFrom = range.upperBound
            }
        }
        return boxes.sorted { abs($0.y - $1.y) > 0.008 ? $0.y < $1.y : $0.x < $1.x }
    }

    /// A reduced JPEG for a vision model, plus any text found in the picture.
    /// A reduced JPEG for a vision model, a small thumbnail for the chat, and (only when asked) text found in the picture.
    /// 1024 pixels is plenty for a screenshot and keeps the vision model fast: larger pictures use far more of its memory.
    static func prepareImage(_ url: URL, maxPixels: Int = 1024, needOCR: Bool = true) -> (base64: String, ocr: String, thumbnail: Data?)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        func scaled(_ size: Int) -> CGImage? {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: size
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        guard let cgImage = scaled(maxPixels) else { return nil }
        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else { return nil }
        var thumbnail: Data?
        if let small = scaled(240) {
            thumbnail = NSBitmapImageRep(cgImage: small).representation(using: .jpeg, properties: [.compressionFactor: 0.7])
        }
        var found = ""
        if needOCR { found = recogniseText(in: scaled(2048) ?? cgImage) }
        return (jpeg.base64EncodedString(), found, thumbnail)
    }

    /// A small picture of the first page of a PDF, for the attachment card.
    static func fileThumbnail(_ url: URL) -> Data? {
        guard url.pathExtension.lowercased() == "pdf", let document = PDFDocument(url: url), let page = document.page(at: 0) else { return nil }
        let image = page.thumbnail(of: CGSize(width: 96, height: 124), for: .mediaBox)
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }
}
