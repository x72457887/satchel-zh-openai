// Satchel · StorageSafety.swift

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

/// Small helpers that make saving safer. They use nothing but Foundation so they can be tested on their own.
enum StorageSafety {
    /// The unique ID macOS gives the disk that holds `url`. Two different drives with the same name have different IDs.
    static func volumeID(of url: URL) -> String? {
        var probe = url
        let fm = FileManager.default
        while !fm.fileExists(atPath: probe.path), probe.path != "/" { probe = probe.deletingLastPathComponent() }
        return (try? probe.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString
    }

    /// Writes `data` to `url` all-or-nothing. Before it replaces an existing file it keeps one copy of the old
    /// version beside it, named "<file>.previous". That copy is refreshed at most once every `interval` seconds,
    /// so a bad save can be undone by hand without the cost of copying a large file on every save.
    /// Keeping the copy is best effort: if it fails, the save itself still goes ahead.
    static func write(_ data: Data, to url: URL, keepPreviousEvery interval: TimeInterval = 300) throws {
        let fm = FileManager.default
        if interval >= 0, fm.fileExists(atPath: url.path) {
            let previous = url.appendingPathExtension("previous")
            let modified = (try? previous.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            let age = modified.map { Date().timeIntervalSince($0) } ?? .infinity
            if age >= interval {
                let temp = url.appendingPathExtension("previous-tmp")
                try? fm.removeItem(at: temp)
                if (try? fm.copyItem(at: url, to: temp)) != nil {
                    try? fm.removeItem(at: previous)
                    if (try? fm.moveItem(at: temp, to: previous)) == nil { try? fm.removeItem(at: temp) }
                }
            }
        }
        try data.write(to: url, options: .atomic)
    }

    /// Keeps a log file from growing forever: once it passes `maxBytes` it becomes "<name>.1.log" and a new one starts.
    static func rotateLog(at url: URL, maxBytes: Int = 1_000_000) {
        let fm = FileManager.default
        guard let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > maxBytes else { return }
        let older = url.deletingPathExtension().appendingPathExtension("1.log")
        try? fm.removeItem(at: older)
        try? fm.moveItem(at: url, to: older)
    }
}
