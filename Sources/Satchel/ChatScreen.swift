// Satchel · ChatScreen.swift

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

/// A small gauge under the message box showing how much of the model's memory this chat is using.
struct ChatMemoryMeter: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        let use = app.chatMemoryUse
        let percent = Int((use.fraction * 100).rounded())
        let tint: Color = use.fraction >= 0.9 ? .red : (use.fraction >= 0.7 ? .orange : Brand.muted)
        HStack(spacing: 5) {
            ZStack(alignment: .leading) {
                Capsule().fill(Brand.muted.opacity(0.25))
                GeometryReader { geometry in
                    Capsule().fill(tint).frame(width: max(3, geometry.size.width * use.fraction))
                }
            }
            .frame(width: 46, height: 4)
            Text(verbatim: "\(percent)%").font(.system(size: 9)).foregroundStyle(tint)
        }
        .help(LF("Chat memory: about %lld%% is in use (roughly %lld of %lld tokens). When it fills up, older messages are summarised or left out of replies. A larger context size in Settings keeps more.", percent, use.used, app.contextTokens))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LF("Chat memory, about %lld percent in use", percent))
    }
}

struct ChatScreen: View {

    @State private var dropTargeted = false

    @EnvironmentObject var app: AppModel

    var body: some View {

        VStack(spacing: 0) {

            if app.messages.isEmpty {

                Spacer()

                VStack(spacing: 15) {

                    ZStack {

                        Color.clear.frame(width: 76, height: 76)

                        Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(width: 92, height: 92)

                    }

                    Text("Intelligence, on your terms.")

                        .font(.system(size: 25, weight: .regular, design: .serif)).foregroundStyle(Brand.ink)

                    Text("Private by design. Ready when you are.")

                        .font(.system(size: 13)).foregroundStyle(Brand.muted)

                    Text(L(app.selectedMode == "Code" ? "CODE MODE · PROGRAMMING & TECHNICAL WORK" : "TALK MODE · EVERYDAY QUESTIONS & IDEAS"))

                        .font(.system(size: 9, weight: .semibold)).tracking(1.4).foregroundStyle(Brand.green)

                        .padding(.top, 7)

                }

                Spacer()

            } else {

                ScrollViewReader { scrollProxy in
                ScrollView {

                    LazyVStack(spacing: 18) {

                        ForEach(app.messages) { message in

                            MessageBubble(message: message)

                        }

                        if app.isSending && !app.streamingText.isEmpty {
                            MessageBubble(message: ChatMessage(role: "assistant", content: app.streamingText))
                        }
                        if app.isSending {

                            VStack(alignment: .leading, spacing: 8) {

                                HStack(spacing: 10) {

                                    WorkingDots(size: 20)

                                    Text(app.thinkingLabel).font(.system(size: 12, weight: .medium)).foregroundStyle(Brand.green).lineLimit(2)

                                    Spacer()

                                    Button("Stop") { app.stopSending() }.buttonStyle(.bordered).controlSize(.small).help("Stop this reply and any action in progress")

                                }

                                WorkingLine()

                                if app.thinkingSteps.count > 1 { ThinkingSteps(steps: app.thinkingSteps) }

                            }.padding(.horizontal, 30)

                        }

                        Color.clear.frame(height: 1).id("chat-bottom")
                    }

                    .padding(.vertical, 24)

                }
                .onChange(of: app.messages.count) { _, _ in scrollProxy.scrollTo("chat-bottom", anchor: .bottom) }
                .onChange(of: app.isSending) { _, _ in scrollProxy.scrollTo("chat-bottom", anchor: .bottom) }
                .onChange(of: app.streamingText.count / 60) { _, _ in scrollProxy.scrollTo("chat-bottom", anchor: .bottom) }
                }

            }



            if !app.pending.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(app.pending) { item in
                            PendingAttachmentCard(item: item) { app.removePending(item.id) }
                        }
                    }
                    .padding(.horizontal, 26)
                    .padding(.vertical, 4)
                }
            }



            if !app.currentChatNotes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("REMEMBERED FOR THIS CHAT").font(.system(size: 8, weight: .bold)).tracking(1.2).foregroundStyle(Brand.muted)
                    ForEach(Array(app.currentChatNotes.enumerated()), id: \.offset) { pair in
                        HStack(spacing: 6) {
                            Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Brand.accent)
                            Text(pair.element).font(.system(size: 11)).foregroundStyle(Brand.text).lineLimit(2)
                            Spacer()
                            Button { app.removeChatNote(at: pair.offset) } label: {
                                Image(systemName: "xmark").font(.system(size: 9)).accessibilityLabel("Remove this note")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Brand.muted)
                        }
                    }
                }
                .padding(.horizontal, 26).padding(.vertical, 4)
            }
            if let conflict = app.memoryConflict {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Brand.accent)
                    Text(LF("Saved. It looks like an older memory: “%@”", conflict.oldText))
                        .font(.system(size: 11)).foregroundStyle(Brand.text).lineLimit(2)
                    Spacer()
                    Button("Replace the old one") { app.resolveMemoryConflict(replaceOld: true) }
                        .buttonStyle(.borderedProminent).tint(Brand.accent).controlSize(.small)
                    Button("Keep both") { app.resolveMemoryConflict(replaceOld: false) }
                        .buttonStyle(.bordered).controlSize(.small)
                }
                .padding(.horizontal, 26).padding(.vertical, 6)
            }
            if !app.memoryFlash.isEmpty {
                Text(app.memoryFlash)
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(Brand.accent)
                    .padding(.horizontal, 26).padding(.bottom, 4)
            }
            ForEach(app.memorySuggestions) { suggestion in
                HStack(spacing: 10) {
                    Image(systemName: "brain").foregroundStyle(Brand.accent)
                    Text(LF("Remember this? %@", suggestion.text))
                        .font(.system(size: 11)).foregroundStyle(Brand.text).lineLimit(2)
                    Spacer()
                    Button("Save") { app.acceptSuggestion(suggestion) }
                        .buttonStyle(.borderedProminent).tint(Brand.accent).controlSize(.small)
                    Button("No thanks") { app.dismissSuggestion(suggestion) }
                        .buttonStyle(.bordered).controlSize(.small)
                }
                .padding(.horizontal, 26).padding(.vertical, 6)
            }
            VStack(spacing: 9) {
                if !app.dictationNotice.isEmpty { DictationToast() }

                if app.isListening {
                    DictationBar()
                        .padding(.horizontal, 13).padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13))
                        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Brand.gold.opacity(0.38), lineWidth: 1))
                } else {
                HStack(spacing: 10) {

                    Button { app.attachFile() } label: {

                        Image(systemName: "paperclip").font(.system(size: 16)).foregroundStyle(Brand.muted)

                    }.buttonStyle(.plain).help("Attach a document").accessibilityLabel("Attach a document")



                    TextField(L(app.selectedMode == "Code" ? "Ask Satchel to write or review code…" : "Message Satchel…"), text: $app.composer, axis: .vertical)

                        .font(.system(size: 13))

                        .lineLimit(1...5)

                        .textFieldStyle(.plain)

                        .onSubmit { app.sendTapped() }



                    Button { app.isListening ? app.stopListening() : app.startListening() } label: {
                        Image(systemName: app.isListening ? "stop.circle.fill" : "mic")
                            .font(.system(size: 16)).foregroundStyle(app.isListening ? Brand.accent : Brand.muted)
                    }.buttonStyle(.plain).help(L(app.isListening ? "Stop dictation" : "Dictate a message")).accessibilityLabel(L(app.isListening ? "Stop dictation" : "Dictate a message"))

                    WebModeMenu()

                    Button { app.sendTapped() } label: {

                        Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).accessibilityLabel("Send message").foregroundStyle(.white)

                            .frame(width: 34, height: 34).background(Brand.accent, in: RoundedRectangle(cornerRadius: 9))

                    }

                    .buttonStyle(.plain)

                    .disabled(!app.canSend)

                    .opacity(app.canSend ? 1 : 0.45)

                }

                .padding(.horizontal, 13).padding(.vertical, 9)

                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(Brand.gold.opacity(0.38), lineWidth: 1))
                }
                if !app.speechInputStatus.isEmpty && !app.isListening {
                    Text(app.speechInputStatus).font(.system(size:10)).foregroundStyle(Brand.muted)
                        .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,5)
                }

                ZStack {
                    Text("Satchel can make mistakes. Check important information.")
                        .font(.system(size: 9)).foregroundStyle(Brand.muted)
                    if !app.messages.isEmpty {
                        HStack { Spacer(); ChatMemoryMeter() }
                    }
                }

            }

            .padding(.horizontal, 26).padding(.top, 12).padding(.bottom, 17)

            .background(Brand.background)

        }

        .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted) { providers in
            app.handleDrop(providers)
        }

        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Brand.accent, style: StrokeStyle(lineWidth: 2, dash: [9, 6]))
                    .background(Brand.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        VStack(spacing: 6) {
                            Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 30)).foregroundStyle(Brand.accent)
                            Text("Drop files to attach them").font(.system(size: 14, weight: .semibold)).foregroundStyle(Brand.text)
                        }
                    )
                    .padding(10)
                    .allowsHitTesting(false)
            }
        }

    }

}

struct WebModeMenu: View {
    @EnvironmentObject var app: AppModel

    private var helpText: String {
        switch app.webMode {
        case "On": return L("Web access: always search the web")
        case "Off": return L("Web access: off (fully offline)")
        default: return L("Web access: search the web when it helps")
        }
    }

    var body: some View {
        Menu {
            Button("Auto: search when it helps") { app.webMode = "Auto"; app.saveSettings() }
            Button("Always search the web") { app.webMode = "On"; app.saveSettings() }
            Button("Off: stay fully offline") { app.webMode = "Off"; app.saveSettings() }
        } label: {
            Image(systemName: app.webMode == "Off" ? "wifi.slash" : "globe").accessibilityLabel(LF("Web search: %@", L(app.webMode)))
                .font(.system(size: 15))
                .foregroundStyle(app.webMode == "Off" ? Brand.muted : Brand.accent)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(helpText)
    }
}
