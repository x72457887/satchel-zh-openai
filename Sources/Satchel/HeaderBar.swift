// Satchel · HeaderBar.swift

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

struct HeaderBar: View {

    @EnvironmentObject var app: AppModel

    /// One of the two Talk / Code buttons. In compact mode only the icon is shown.
    /// The label is pinned to a single line so it can never squash or drop below the baseline.
    @ViewBuilder
    private func modeButton(_ title: String, icon: String, compact: Bool) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.18)) { app.selectedMode = title }
        } label: {
            Group {
                if compact {
                    Image(systemName: icon).accessibilityLabel(L(title))
                } else {
                    Label(L(title), systemImage: icon)
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(app.selectedMode == title ? Brand.ivory : Brand.green)
            .padding(.horizontal, compact ? 11 : 12)
            .padding(.vertical, 8)
            .background {
                if app.selectedMode == title { Capsule().fill(Brand.green) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(title == "Code" ? L("Code mode: uses the code model and replies with code") : L("Talk mode: everyday conversation"))
    }

    private func titleBlock(maxWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(L(app.page.rawValue))
                .font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(Brand.ink)
                .lineLimit(1)
            Text(app.status)
                .font(.system(size: 10))
                .foregroundStyle(Brand.muted)
                .lineLimit(1)
                .truncationMode(.tail)
            if !app.storageNotice.isEmpty {
                Text(app.storageNotice)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.orange)
                    .lineLimit(4)
            }
        }
        .frame(maxWidth: maxWidth, alignment: .leading)
    }

    /// The whole header in one of two sizes. SwiftUI shows the first one that fits the window.
    private func row(compact: Bool) -> some View {
        HStack(alignment: .center, spacing: 14) {
            titleBlock(maxWidth: compact ? 200 : 380)

            Spacer(minLength: 8)

            if app.page == .chat {
                Button { app.clearCurrentChat() } label: {
                    Group {
                        if compact {
                            Image(systemName: "trash").accessibilityLabel("Clear chat")
                        } else {
                            Label("Clear chat", systemImage: "trash")
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Brand.muted)
                }
                .buttonStyle(.plain)
                .disabled(app.messages.isEmpty || app.isSending)
                .help("Delete every message in this conversation")

                HStack(spacing: 4) {
                    modeButton("Talk", icon: "bubble.left.and.bubble.right", compact: compact)
                    modeButton("Code", icon: "chevron.left.forwardslash.chevron.right", compact: compact)
                }
                .padding(4)
                .background(Brand.green.opacity(0.07), in: Capsule())
                .overlay(Capsule().stroke(Brand.gold.opacity(0.35), lineWidth: 1))
                .fixedSize()
            }

            HStack(spacing: 5) {
                Image(systemName: "lock.fill").font(.system(size: 11))
                if !compact {
                    Text("PRIVATE").font(.system(size: 9, weight: .bold)).tracking(1)
                }
            }
            .foregroundStyle(Brand.green)
            .fixedSize()
            .help("Everything stays on your computer")
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(compact: false)
            row(compact: true)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 17)
        .background(Brand.background)
    }
}
