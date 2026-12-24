// Satchel · AttachmentViews.swift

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

/// Satchel's working indicator: three dots that turn as a triangle, slide into a line with one dot lit at a time,
/// and fold back. With Reduce Motion on it stays a still triangle.
struct WorkingDots: View {
    var size: CGFloat = 18
    var color: Color = Brand.loader
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                dots(at: 0)
            } else {
                TimelineView(.animation) { context in
                    dots(at: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Working")
    }

    private func dots(at time: Double) -> some View {
        let frame = LoaderMotion.frame(at: time)
        let points = LoaderMotion.positions(for: frame)
        let tint = color
        return Canvas { context, canvasSize in
            let centre = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let spread = canvasSize.width * 0.36
            let radius = canvasSize.width * 0.12
            for (index, point) in points.enumerated() {
                let lit = frame.active == index
                let r = lit ? radius * 1.3 : radius
                let rect = CGRect(x: centre.x + point.x * spread - r, y: centre.y + point.y * spread - r, width: r * 2, height: r * 2)
                let opacity = (frame.active == nil || lit) ? 1.0 : 0.35
                context.fill(Path(ellipseIn: rect), with: .color(tint.opacity(opacity)))
            }
        }
    }
}

/// A thin dashed line with a glow that sweeps along it while Satchel is working.
struct WorkingLine: View {
    var count = 28
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<count, id: \.self) { index in
                    Capsule()
                        .fill(Brand.loader.opacity(reduceMotion ? 0.35 : LoaderMotion.dashLevel(index: index, count: count, time: time)))
                        .frame(height: 2)
                }
            }
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}

/// An expandable list of what Satchel has done so far in this reply.
struct ThinkingSteps: View {
    let steps: [String]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { open.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                    Text(LF("%lld steps", steps.count)).font(.system(size: 11))
                }
                .foregroundStyle(Brand.muted)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L(open ? "Hide the steps" : "Show the steps"))
            if open {
                ForEach(Array(steps.enumerated()), id: \.offset) { pair in
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: pair.offset == steps.count - 1 ? "circle.dotted" : "checkmark.circle.fill")
                            .font(.system(size: 10)).foregroundStyle(Brand.loader).padding(.top, 2)
                        Text(pair.element).font(.system(size: 11)).foregroundStyle(Brand.text).lineLimit(2)
                    }
                }
            }
        }
    }
}

/// The level of the microphone as a row of dots that grow into bars when you speak.
struct DictationWaveform: View {
    let levels: [Double]

    var body: some View {
        Canvas { context, size in
            let count = DictationMeter.barCount
            let gap: CGFloat = 3
            let width = max(2, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            let recent = Array(levels.suffix(count))
            let padded = Array(repeating: 0.0, count: max(0, count - recent.count)) + recent
            for (index, level) in padded.enumerated() {
                let height = CGFloat(DictationMeter.barHeight(level: level, dot: Double(width), maxHeight: Double(size.height)))
                let rect = CGRect(x: CGFloat(index) * (width + gap), y: (size.height - height) / 2, width: width, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(Brand.text.opacity(0.35 + 0.55 * level)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Listening")
    }
}

/// Shown in place of the message box while dictating: cancel, the level, stop, and send.
struct DictationBar: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !app.composer.isEmpty {
                Text(app.composer).font(.system(size: 13)).foregroundStyle(Brand.text).lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                Button { app.cancelDictation() } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.text)
                        .frame(width: 30, height: 30).background(Circle().fill(Brand.muted.opacity(0.2)))
                }
                .buttonStyle(.plain).help("Cancel dictation and drop what was dictated").accessibilityLabel("Cancel dictation")
                DictationWaveform(levels: app.dictationLevels).frame(height: 26)
                Button { app.stopListening() } label: {
                    Image(systemName: "stop.fill").font(.system(size: 11)).foregroundStyle(Brand.text)
                        .frame(width: 30, height: 30).background(Circle().fill(Brand.muted.opacity(0.2)))
                }
                .buttonStyle(.plain).help("Stop dictating and keep the words").accessibilityLabel("Stop dictation")
                Button { app.stopListening(); app.sendTapped() } label: {
                    Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 34, height: 34).background(Circle().fill(Brand.accent))
                }
                .buttonStyle(.plain).disabled(!app.canSend).opacity(app.canSend ? 1 : 0.45)
                .help("Stop dictating and send").accessibilityLabel("Send message")
            }
        }
    }
}

/// The notice shown when dictation stopped before every word was caught.
struct DictationToast: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Brand.accent)
            Text(app.dictationNotice).font(.system(size: 12)).foregroundStyle(Brand.text).lineLimit(3)
            Spacer(minLength: 8)
            Button { app.dismissDictationNotice() } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Brand.muted)
            }
            .buttonStyle(.plain).accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1))
        .transition(.opacity)
    }
}

/// An attachment sitting above the message box, before it is sent.
struct PendingAttachmentCard: View {
    let item: PendingAttachment
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            thumb
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.text).lineLimit(1)
                Text(item.isReading ? L("Reading…") : L(item.detail))
                    .font(.system(size: 10))
                    .foregroundStyle(item.failed ? Color.orange : Brand.muted)
                    .lineLimit(1)
                if !item.preview.isEmpty && item.kind != "image" && !item.isReading {
                    Text(item.preview).font(.system(size: 9)).foregroundStyle(Brand.muted).lineLimit(2)
                }
            }
            .frame(maxWidth: 200, alignment: .leading)
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(Brand.muted)
            }
            .buttonStyle(.plain)
            .help("Remove this attachment").accessibilityLabel("Remove this attachment")
        }
        .padding(8)
        .background(Brand.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.gold.opacity(0.3)))
    }

    @ViewBuilder
    private var thumb: some View {
        if item.isReading {
            WorkingDots(size: 26).frame(width: 42, height: 42)
        } else if let data = item.thumbnail, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFill().frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 7))
        } else {
            Image(systemName: item.kind == "text" ? "text.alignleft" : "doc.text")
                .font(.system(size: 22)).foregroundStyle(Brand.accent).frame(width: 42, height: 42)
        }
    }
}

/// The attachments of a message that was already sent, shown above its text.
struct SentAttachmentsView: View {
    @EnvironmentObject var app: AppModel
    let attachments: [MessageAttachment]
    @State private var expanded: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(attachments) { item in
                row(item)
            }
        }
    }

    @ViewBuilder
    private func row(_ item: MessageAttachment) -> some View {
        if item.kind == "generated", let path = item.path {
            VStack(alignment: .leading, spacing: 6) {
                if let image = ImageCache.image(for: app.workspaceFileURL(path)) {
                    Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 440).clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Label("The picture file is no longer there.", systemImage: "photo").font(.system(size: 11)).foregroundStyle(Brand.muted)
                }
                HStack(spacing: 10) {
                    Text(item.detail).font(.system(size: 10)).foregroundStyle(Brand.muted)
                    Button("Open") { NSWorkspace.shared.open(app.workspaceFileURL(path)) }.buttonStyle(.plain).font(.system(size: 10, weight: .semibold)).foregroundStyle(Brand.accent)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([app.workspaceFileURL(path)]) }.buttonStyle(.plain).font(.system(size: 10, weight: .semibold)).foregroundStyle(Brand.accent)
                }
            }
        } else if item.kind == "image", let data = item.thumbnail, let image = NSImage(data: data) {
            VStack(alignment: .leading, spacing: 4) {
                Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 220, maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 9))
                Text(item.name).font(.system(size: 10)).foregroundStyle(Brand.muted).lineLimit(1)
            }
        } else {
            let isOpen = expanded.contains(item.id)
            Button {
                if isOpen { expanded.remove(item.id) } else { expanded.insert(item.id) }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    if let data = item.thumbnail, let image = NSImage(data: data) {
                        Image(nsImage: image).resizable().scaledToFill().frame(width: 38, height: 48).clipShape(RoundedRectangle(cornerRadius: 5))
                    } else {
                        Image(systemName: item.kind == "text" ? "text.alignleft" : "doc.text").font(.system(size: 20)).foregroundStyle(Brand.accent).frame(width: 30)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.text).lineLimit(1)
                        if !item.detail.isEmpty { Text(item.detail).font(.system(size: 10)).foregroundStyle(Brand.muted) }
                        if !item.preview.isEmpty {
                            Text(item.preview).font(.system(size: 10)).foregroundStyle(Brand.muted).lineLimit(isOpen ? 14 : 2).multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 9)).foregroundStyle(Brand.muted)
                }
                .padding(9)
                .frame(maxWidth: 420, alignment: .leading)
                .background(Brand.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Brand.gold.opacity(0.25)))
            }
            .buttonStyle(.plain)
        }
    }
}

/// A slim line in the chat showing something the AI did on this Mac.
struct ActionRow: View {
    let message: ChatMessage

    private var icon: String {
        if message.content.hasPrefix("Denied") { return "hand.raised.fill" }
        if message.content.hasPrefix("Blocked") { return "nosign" }
        return "gearshape.fill"
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 10)).foregroundStyle(Brand.accent)
            Text(message.content).font(.system(size: 11)).foregroundStyle(Brand.muted).lineLimit(3).textSelection(.enabled)
            Spacer()
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 2)
    }
}
