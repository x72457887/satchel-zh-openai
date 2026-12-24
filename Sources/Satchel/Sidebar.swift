// Satchel · Sidebar.swift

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

/// Press Command K to jump to any chat by typing part of its name or of something said in it.
struct ChatSwitcherSheet: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var focused: Bool

    private var matches: [Conversation] {
        let ordered = app.conversations.sorted(by: Conversation.sidebarOrder)
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return Array(ordered.prefix(12)) }
        return Array(ordered.filter { item in
            item.title.localizedCaseInsensitiveContains(text) || item.messages.contains { $0.content.localizedCaseInsensitiveContains(text) }
        }.prefix(12))
    }

    private func open(_ item: Conversation) {
        app.selectConversation(item)
        app.page = .chat
        dismiss()
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search your chats. Return opens the first result.", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .padding(16)
                .focused($focused)
                .onSubmit {
                    if let first = matches.first { open(first) }
                    else { app.newConversation(); app.page = .chat; dismiss() }
                }
            Divider()
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(matches) { item in
                        Button { open(item) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: item.pinned ? "pin.fill" : "bubble.left")
                                    .font(.system(size: 11)).foregroundStyle(item.pinned ? Brand.accent : Brand.muted).frame(width: 16)
                                Text(item.title).lineLimit(1).font(.system(size: 13)).foregroundStyle(Brand.text)
                                Spacer(minLength: 8)
                                Text(item.updated, style: .date).font(.system(size: 10)).foregroundStyle(Brand.muted)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if matches.isEmpty {
                        Text("No chat matches. Press Return to start a new one.")
                            .font(.system(size: 12)).foregroundStyle(Brand.muted).padding(20)
                    }
                }
                .padding(.vertical, 6)
            }
            Divider()
            HStack {
                Button("New conversation") { app.newConversation(); app.page = .chat; dismiss() }
                    .buttonStyle(.plain).foregroundStyle(Brand.accent).font(.system(size: 12))
                Spacer()
                Button("Close") { dismiss() }.buttonStyle(.plain).foregroundStyle(Brand.muted).font(.system(size: 12))
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .frame(width: 540, height: 430)
        .background(Brand.background)
        .onAppear { focused = true }
    }
}

struct Sidebar: View {

    @EnvironmentObject var app: AppModel
    @State private var renamingID: UUID?
    @State private var renameText = ""
    @State private var selecting = false
    @State private var selectedIDs: Set<UUID> = []

    var body: some View {

        VStack(alignment: .leading, spacing: 18) {

            HStack(spacing: 11) {

                ZStack {

                    Color.clear.frame(width: 42, height: 42)

                    Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(width: 52, height: 52)

                }

                VStack(alignment: .leading, spacing: 1) {

                    Text("SATCHEL").font(.system(size: 16, weight: .bold, design: .serif)).tracking(1.3).foregroundStyle(Brand.ink)

                    Text("PERSONAL AI ASSISTANT").font(.system(size: 8, weight: .semibold)).tracking(1.5).foregroundStyle(Brand.muted)

                }

            }

            .padding(.top, 24)



            Button { app.newConversation() } label: {

                Label("New conversation", systemImage: "plus")

                    .font(.system(size: 13, weight: .semibold))

                    .frame(maxWidth: .infinity)

                    .padding(.vertical, 11)

                    .foregroundStyle(.white)

                    .background(Brand.accent, in: RoundedRectangle(cornerRadius: 10))

            }

            .buttonStyle(.plain)



            VStack(alignment: .leading, spacing: 5) {

                Text("WORKSPACE").font(.system(size: 9, weight: .bold)).tracking(1.5).foregroundStyle(Brand.muted).padding(.horizontal, 9)

                ForEach(Page.allCases, id: \.rawValue) { item in

                    Button { app.page = item } label: {

                        Label(item.rawValue, systemImage: icon(for: item))

                            .font(.system(size: 13, weight: app.page == item ? .semibold : .regular))

                            .foregroundStyle(app.page == item ? Brand.accent : Brand.text)

                            .padding(.horizontal, 10)

                            .padding(.vertical, 9)

                            .frame(maxWidth: .infinity, alignment: .leading)

                            .background(app.page == item ? Brand.green.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(RoundedRectangle(cornerRadius: 8))

                    }.buttonStyle(.plain)

                }

            }



            VStack(alignment: .leading, spacing: 8) {

                HStack {

                    Text("RECENT").font(.system(size: 9, weight: .bold)).tracking(1.5).foregroundStyle(Brand.muted)

                    Spacer()

                    Text("\(app.conversations.count)").font(.system(size: 10, weight: .medium)).foregroundStyle(Brand.muted)

                    Button(L(selecting ? "Done" : "Select")) {
                        selecting.toggle()
                        selectedIDs = []
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Brand.accent)
                    .help("Choose several conversations to delete at once")

                }.padding(.horizontal, 9)



                TextField("Search conversations", text: $app.searchText)

                    .textFieldStyle(.plain)

                    .font(.system(size: 11))

                    .padding(9)

                    .background(Brand.surface.opacity(0.92), in: RoundedRectangle(cornerRadius: 8))

                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Brand.gold.opacity(0.25)))



                ScrollView {

                    VStack(spacing: 3) {

                        ForEach(app.filteredConversations) { item in

                            if selecting {
                                Button {
                                    if selectedIDs.contains(item.id) { selectedIDs.remove(item.id) } else { selectedIDs.insert(item.id) }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: selectedIDs.contains(item.id) ? "checkmark.circle.fill" : "circle").accessibilityLabel(L(selectedIDs.contains(item.id) ? "Selected" : "Not selected"))
                                            .foregroundStyle(selectedIDs.contains(item.id) ? Brand.accent : Brand.muted)
                                        Text(item.title).lineLimit(1).font(.system(size: 11)).foregroundStyle(Brand.text)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(9)
                                    .background(selectedIDs.contains(item.id) ? Brand.green.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 7))
                                    .contentShape(RoundedRectangle(cornerRadius: 7))
                                }
                                .buttonStyle(.plain)
                            } else {

                            HStack(spacing: 4) {

                                if renamingID == item.id {
                                    TextField("Name", text: $renameText)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 11))
                                        .padding(9)
                                        .onSubmit {
                                            app.renameConversation(item.id, to: renameText)
                                            renamingID = nil
                                        }
                                        .onExitCommand { renamingID = nil }
                                } else {
                                    Button { app.selectConversation(item) } label: {
                                        ((item.pinned ? Text(Image(systemName: "pin.fill")) + Text("  ") : Text("")) + Text(item.title))
                                            .lineLimit(1)
                                            .font(.system(size: 11, weight: app.selectedID == item.id ? .semibold : .regular))
                                            .foregroundStyle(app.selectedID == item.id ? Brand.accent : Brand.text)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(9)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(L(item.pinned ? "Unpin" : "Pin to top")) { app.togglePin(item.id) }
                                        Button("Rename…") { renameText = item.title; renamingID = item.id }
                                        Button("Duplicate") { app.duplicateChat(item.id) }
                                        Button("Copy chat") { app.copyChat(item.id) }
                                        Button("Export as Markdown…") { app.exportChat(item.id) }
                                        Button("Share as web page…") { app.shareChatAsPage(item.id) }
                                        Button("Copy share link") { app.copyShareLink(item.id) }
                                        Divider()
                                        Button("Delete", role: .destructive) { app.deleteConversation(item) }
                                    }
                                    Button { renameText = item.title; renamingID = item.id } label: {
                                        Image(systemName: "pencil").font(.system(size: 10)).foregroundStyle(Brand.muted)
                                    }.buttonStyle(.plain).help("Rename").accessibilityLabel("Rename this chat")
                                }

                                Button { app.deleteConversation(item) } label: {

                                    Image(systemName: "trash").font(.system(size: 10)).foregroundStyle(Brand.muted)

                                }.buttonStyle(.plain).padding(.trailing, 7).accessibilityLabel("Delete this chat")

                            }

                            .background(app.selectedID == item.id ? Brand.green.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 7))

                            }

                        }

                    }

                }

                if selecting {
                    HStack(spacing: 8) {
                        Button(L(selectedIDs.count == app.filteredConversations.count && !selectedIDs.isEmpty ? "Select none" : "Select all")) {
                            if selectedIDs.count == app.filteredConversations.count {
                                selectedIDs = []
                            } else {
                                selectedIDs = Set(app.filteredConversations.map { $0.id })
                            }
                        }
                        .buttonStyle(.bordered)
                        Spacer(minLength: 0)
                        Button(LF("Delete (%lld)", selectedIDs.count)) {
                            if app.requestDeleteConversations(Array(selectedIDs)) {
                                selectedIDs = []
                                selecting = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(selectedIDs.isEmpty)
                    }
                    .controlSize(.small)
                    .font(.system(size: 11))
                    .padding(.horizontal, 4)
                }

            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {

                Circle().fill((app.usesThirdParty ? app.thirdPartyReady : app.isReady) ? Color.green : Color.orange).frame(width: 7, height: 7)

                Text(app.usesThirdParty
                     ? (app.thirdPartyReady ? LF("Third-party model: %@", app.thirdPartyDisplayName) : L("Third-party model not configured"))
                     : (app.isReady ? L("Local engine online") : L("Engine connecting")))

                    .font(.system(size: 10, weight: .medium)).foregroundStyle(Brand.muted)

            }.padding(10)

                .frame(maxWidth: .infinity, alignment: .leading)

                .background(Brand.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 8))

            if app.workspaceKind == "drive" {
            Button { app.requestSafeEject() } label: {
                Label("Safe Eject Drive", systemImage: "eject")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .foregroundStyle(Brand.text)
                    .background(Brand.surface.opacity(0.92), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Brand.border.opacity(0.8)))
            }
            .buttonStyle(.plain)
            .disabled(app.isEjecting)
            .help("Save everything, stop the engine, quit and eject the drive")
            }
            Text("YOUR DATA. YOUR DEVICE. YOUR CONTROL.").font(.system(size: 8, weight: .semibold)).tracking(1).foregroundStyle(Brand.muted).padding(.bottom, 15)

        }

        .padding(.horizontal, 16)

        .background(Brand.panel)

    }



    func icon(for page: Page) -> String {

        switch page {

        case .chat: return "bubble.left.and.bubble.right"

        case .memory: return "brain"

        case .files: return "folder"

        case .settings: return "slider.horizontal.3"

        }

    }

}
