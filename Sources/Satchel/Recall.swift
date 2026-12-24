// Satchel · Recall.swift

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

/// Limits that keep a conversation inside the model's memory, using nothing but Foundation so they can be tested alone.
enum ContextBudget {
    /// A cautious estimate of how many tokens a text takes: about three bytes per token. It over-counts ordinary English a little, which is the safe direction.
    static func estimateTokens(_ text: String) -> Int { (text.utf8.count + 2) / 3 }

    /// How much of the model's memory a chat is using: the estimated tokens, and that as a fraction from 0 to 1.
    /// `overheadTokens` stands for the standing instructions, memories and tool descriptions that go with every reply.
    static func usage(messageTokens: Int, summaryTokens: Int, overheadTokens: Int = 1500, contextTokens: Int) -> (used: Int, fraction: Double) {
        let used = max(0, messageTokens) + max(0, summaryTokens) + max(0, overheadTokens)
        return (used, min(1, Double(used) / Double(max(contextTokens, 1))))
    }

    /// Decides which messages fit. `messageTokens` runs oldest to newest. The newest message is always kept.
    /// `keepFrom` is the index of the oldest message that fits. If even the newest message is too big on its own,
    /// `newestLimit` says how many tokens of it can be kept.
    static func plan(systemTokens: Int, messageTokens: [Int], contextTokens: Int, replyReserve: Int = 1024) -> (keepFrom: Int, newestLimit: Int?) {
        guard !messageTokens.isEmpty else { return (0, nil) }
        let available = max(contextTokens - systemTokens - replyReserve, 512)
        let lastIndex = messageTokens.count - 1
        if messageTokens[lastIndex] > available { return (lastIndex, available) }
        var used = messageTokens[lastIndex]
        var start = lastIndex
        while start > 0, used + messageTokens[start - 1] <= available {
            start -= 1
            used += messageTokens[start]
        }
        return (start, nil)
    }

    /// Cuts the middle out of a long text, keeping the start and the end, so it fits in about `limit` tokens.
    static func shorten(_ text: String, toTokens limit: Int) -> String {
        guard estimateTokens(text) > limit else { return text }
        let marker = "\n\n[The middle of this message was left out to fit the model\u{2019}s memory.]\n\n"
        let total = max(limit * 3 - marker.utf8.count, 300)
        let headBytes = total * 6 / 10
        let tailBytes = total - headBytes
        var head = ""
        for character in text {
            if head.utf8.count + character.utf8.count > headBytes { break }
            head.append(character)
        }
        var tailReversed = ""
        for character in text.reversed() {
            if tailReversed.utf8.count + character.utf8.count > tailBytes { break }
            tailReversed.append(character)
        }
        return head + marker + String(tailReversed.reversed())
    }
}

/// Chooses which saved memories go with a message, and spots memories that look related to a new one.
enum MemoryRanking {
    private static let stopWords: Set<String> = [
        "the", "and", "for", "are", "but", "not", "you", "your", "with", "that", "this", "have", "has", "was", "were", "from",
        "they", "their", "what", "when", "where", "who", "how", "can", "could", "would", "should", "will", "about", "into",
        "than", "then", "them", "been", "being", "does", "did", "just", "also", "its", "his", "her", "our", "any", "all",
    ]

    private static func stem(_ word: String) -> String {
        var result = word
        for suffix in ["ing", "ed", "es", "s"] where result.count > suffix.count + 2 && result.hasSuffix(suffix) {
            result.removeLast(suffix.count)
            break
        }
        // "live", "lives", "lived" and "living" should all become the same stem.
        if result.count > 3 && result.hasSuffix("e") { result.removeLast() }
        return result
    }

    /// The meaningful words of a text, reduced to their stems. Chinese, Japanese and Korean text is split into characters.
    static func stems(_ text: String) -> Set<String> {
        var found = Set<String>()
        for word in text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted) where !word.isEmpty {
            if word.unicodeScalars.contains(where: { $0.value >= 0x2E80 }) {
                for character in word { found.insert(String(character)) }
            } else if word.count > 2 && !stopWords.contains(word) {
                found.insert(stem(word))
            }
        }
        return found
    }

    static func similarity(_ first: String, _ second: String) -> Double {
        let a = stems(first)
        let b = stems(second)
        let union = a.union(b).count
        return union == 0 ? 0 : Double(a.intersection(b).count) / Double(union)
    }

    /// A saved memory in the same category that overlaps a new one without being a duplicate, such as "Lives in London"
    /// and "Lives in Paris". Exact and near duplicates are handled elsewhere. Returns that memory's text.
    static func relatedMemory(to text: String, category: String, among existing: [(text: String, category: String)]) -> String? {
        var best: (text: String, score: Double)?
        for item in existing where item.category == category {
            let score = similarity(text, item.text)
            if score >= 0.3 && score < 0.8 && (best == nil || score > best!.score) { best = (item.text, score) }
        }
        return best?.text
    }

    private static func isBroad(_ query: String) -> Bool {
        let lowered = query.lowercased()
        return ["about me", "remember", "what do you know", "my memories", "everything you know"].contains { lowered.contains($0) }
    }

    /// Indices of the memories to send, best first. A small collection is sent whole. A larger one sends everything
    /// marked important plus whatever shares words with the message, within a size limit.
    static func select(_ items: [(text: String, importance: Int, updated: Date)], query: String,
                       sendAllUpTo: Int = 15, maxItems: Int = 24, tokenBudget: Int = 700) -> [Int] {
        let order = items.indices.sorted { (items[$0].importance, items[$0].updated) > (items[$1].importance, items[$1].updated) }
        if items.count <= sendAllUpTo { return order }
        let broad = isBroad(query)
        let limit = broad ? 40 : maxItems
        let budget = broad ? tokenBudget * 2 : tokenBudget
        let queryStems = stems(query)
        var chosen: [Int] = []
        var spent = 0
        func take(_ index: Int) {
            let cost = ContextBudget.estimateTokens(items[index].text) + 6
            if chosen.count < limit && spent + cost <= budget { chosen.append(index); spent += cost }
        }
        for index in order where items[index].importance >= 3 { take(index) }
        var scored: [(index: Int, score: Int)] = []
        for index in order where items[index].importance < 3 {
            let overlap = stems(items[index].text).intersection(queryStems).count
            if overlap > 0 || broad { scored.append((index, overlap * 10 + items[index].importance * 2)) }
        }
        scored.sort { $0.score > $1.score }
        for entry in scored { take(entry.index) }
        return chosen
    }
}

// MARK: - Action history (read-only view of Logs/actions.log)

/// How Satchel's working indicator moves: three dots turn together as a triangle, slide into a line, pass a
/// highlight along the line one dot at a time, then fold back into the triangle.
enum LoaderMotion {
    static let spinTime = 1.2, toLineTime = 0.4, lineTime = 1.2, toTriangleTime = 0.4
    static var cycle: Double { spinTime + toLineTime + lineTime + toTriangleTime }

    struct Frame: Equatable {
        /// 0 is a triangle, 1 is a straight line.
        var line: Double
        /// Extra turn of the triangle, in radians.
        var angle: Double
        /// The dot that is lit while the dots are in a line (0 top, 1 bottom right, 2 bottom left), else nil.
        var active: Int?
    }

    static func smooth(_ x: Double) -> Double {
        let clamped = min(1, max(0, x))
        return clamped * clamped * (3 - 2 * clamped)
    }

    static func frame(at time: Double) -> Frame {
        var t = time.truncatingRemainder(dividingBy: cycle)
        if t < 0 { t += cycle }
        if t < spinTime { return Frame(line: 0, angle: 2 * Double.pi * smooth(t / spinTime), active: nil) }
        t -= spinTime
        if t < toLineTime { return Frame(line: smooth(t / toLineTime), angle: 0, active: nil) }
        t -= toLineTime
        if t < lineTime {
            // Left to right along the line: the bottom left dot, the top dot, then the bottom right dot.
            let step = min(2, Int(t / (lineTime / 3)))
            return Frame(line: 1, angle: 0, active: [2, 0, 1][step])
        }
        t -= lineTime
        return Frame(line: 1 - smooth(t / toTriangleTime), angle: 0, active: nil)
    }

    /// Where the three dots sit, each coordinate between -1 and 1, with y growing downwards.
    static func positions(for frame: Frame) -> [CGPoint] {
        let lineX = [0.0, 1.0, -1.0]
        return (0..<3).map { index in
            let a = -Double.pi / 2 + Double(index) * 2 * Double.pi / 3 + frame.angle
            let x = cos(a) * (1 - frame.line) + lineX[index] * frame.line
            let y = sin(a) * (1 - frame.line)
            return CGPoint(x: x, y: y)
        }
    }

    /// Brightness from 0.18 to 1 of one dash in the dashed progress line, with a soft glow sweeping across it.
    static func dashLevel(index: Int, count: Int, time: Double) -> Double {
        guard count > 0 else { return 0.18 }
        var progress = (time / 1.8).truncatingRemainder(dividingBy: 1)
        if progress < 0 { progress += 1 }
        let head = progress * Double(count + 6) - 3
        let distance = abs(Double(index) - head)
        return 0.18 + 0.82 * max(0, 1 - distance / 3)
    }
}

/// The microphone level shown while dictating, and the wording of the notice when dictation drops words.
enum DictationMeter {
    static let barCount = 36
    static let notice = "Some dictated words couldn\u{2019}t be added. Check your message and dictate what\u{2019}s missing."

    static func rms(_ samples: UnsafeBufferPointer<Float>) -> Float {
        guard samples.count > 0 else { return 0 }
        var sum: Float = 0
        for value in samples { sum += value * value }
        return (sum / Float(samples.count)).squareRoot()
    }

    /// Turns a loudness into 0...1. Silence is 0 and a clear speaking voice is close to 1.
    static func level(fromRMS rms: Float) -> Double {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(Double(rms))
        return min(1, max(0, (decibels + 50) / 40))
    }

    /// A plain dot while it is quiet, growing into a bar as the voice gets louder.
    static func barHeight(level: Double, dot: Double, maxHeight: Double) -> Double {
        let value = level < 0.08 ? 0 : min(1, level)
        return dot + max(0, maxHeight - dot) * value
    }

    static func pushed(_ levels: [Double], _ new: Double, keep: Int) -> [Double] {
        var result = levels
        result.append(min(1, max(0, new)))
        if result.count > keep { result.removeFirst(result.count - keep) }
        return result
    }

    /// The notice is only for recognition that fails while the person is still dictating and has said something.
    static func shouldWarn(listening: Bool, heardWords: Bool) -> Bool { listening && heardWords }
}

/// The steps of one reply, built from the changing status line, for the expandable list under the working indicator.
enum LoaderSteps {
    static func clean(_ label: String) -> String {
        label.replacingOccurrences(of: #" · \d+s$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func record(_ steps: [String], label: String) -> [String] {
        let step = clean(label)
        guard !step.isEmpty, steps.last != step else { return steps }
        var result = steps
        result.append(step)
        if result.count > 30 { result.removeFirst(result.count - 30) }
        return result
    }
}

enum DictationText {
    private static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
    }

    /// True when the recogniser has started a fresh phrase instead of extending the last one. After a pause it drops
    /// its earlier words, so the new text is much shorter and begins differently. A longer text, or one that begins
    /// the same way, is just the same phrase growing or being corrected, so it is never treated as new.
    static func startedNewPhrase(previous: String?, current: String) -> Bool {
        guard let previous = previous else { return false }
        let old = words(previous), new = words(current)
        guard old.count >= 3, !new.isEmpty else { return false }
        guard new.count + 1 < old.count else { return false }
        return new.first != old.first
    }
}
