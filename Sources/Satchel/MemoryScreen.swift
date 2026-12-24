// Satchel · MemoryScreen.swift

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

/// Memory import: copy a prompt into another assistant, paste what it says back, tick what to keep.
struct MemoryImportSheet: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""
    @State private var candidates: [MemoryImport.Candidate] = []
    @State private var reviewed = false
    @State private var note = ""
    @State private var copied = false

    private var chosen: Int { candidates.filter { $0.keep }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Bring your memories over").font(.system(size: 20, design: .serif)).foregroundStyle(Brand.ink)
            Text("Moving from ChatGPT, Claude, Gemini or another assistant? Nothing leaves this Mac. You will see every item and choose what to keep before anything is saved.")
                .font(.system(size: 12)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)

            if !reviewed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("1. Ask the other assistant").font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.text)
                    Text("Copy this question, paste it into a chat with the other assistant, then copy its answer.")
                        .font(.system(size: 11)).foregroundStyle(Brand.muted)
                    Text(MemoryImport.promptForOtherAssistant)
                        .font(.system(size: 11)).foregroundStyle(Brand.text).textSelection(.enabled)
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Brand.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
                    Button(L(copied ? "Copied" : "Copy the question")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(MemoryImport.promptForOtherAssistant, forType: .string)
                        copied = true
                    }.buttonStyle(.bordered)

                    Text("2. Paste the answer here, or choose a file").font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.text).padding(.top, 4)
                    TextEditor(text: $pasted)
                        .font(.system(size: 12)).scrollContentBackground(.hidden).padding(6).frame(height: 130)
                        .background(Brand.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Brand.border))
                    HStack(spacing: 10) {
                        Button("Choose a file…") { chooseFile() }.buttonStyle(.bordered)
                        Text("Text, Markdown, JSON, PDF or Word").font(.system(size: 10)).foregroundStyle(Brand.muted)
                        Spacer()
                        Button("Review") { review() }
                            .buttonStyle(.borderedProminent).tint(Brand.accent).foregroundStyle(Brand.buttonText)
                            .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if !note.isEmpty { Text(note).font(.system(size: 11)).foregroundStyle(Color.orange) }
                }
            } else {
                Text("3. Choose what to keep").font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.text)
                Text("Memories are given to the AI as trusted facts in every chat, so remove anything you do not recognise or do not want it to rely on.")
                    .font(.system(size: 11)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Keep all new") { for index in candidates.indices { candidates[index].keep = !candidates[index].alreadySaved } }.buttonStyle(.bordered).controlSize(.small)
                    Button("Keep none") { for index in candidates.indices { candidates[index].keep = false } }.buttonStyle(.bordered).controlSize(.small)
                    Spacer()
                    Text(LF("%lld of %lld selected", chosen, candidates.count)).font(.system(size: 11)).foregroundStyle(Brand.muted)
                }
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach($candidates) { $item in
                            HStack(alignment: .top, spacing: 8) {
                                Toggle("", isOn: $item.keep).labelsHidden().toggleStyle(.checkbox)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.text).font(.system(size: 12)).foregroundStyle(item.alreadySaved ? Brand.muted : Brand.text)
                                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                                    HStack(spacing: 8) {
                                        Picker("", selection: $item.category) {
                                            ForEach(MemoryCategory.all, id: \.self) { Text(L($0)).tag($0) }
                                        }.labelsHidden().frame(width: 120).controlSize(.small)
                                        if item.alreadySaved { Text("Already in memory").font(.system(size: 10)).foregroundStyle(Brand.muted) }
                                    }
                                }
                            }
                            .padding(8)
                            .background(Brand.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .frame(minHeight: 200)
                HStack {
                    Button("Back") { reviewed = false }.buttonStyle(.bordered)
                    Spacer()
                    Button(LF("Import %lld", chosen)) { runImport() }
                        .buttonStyle(.borderedProminent).tint(Brand.accent).foregroundStyle(Brand.buttonText)
                        .disabled(chosen == 0)
                }
            }
            if !reviewed {
                HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.plain).foregroundStyle(Brand.muted) }
            }
        }
        .padding(22)
        .frame(width: 640, height: 600)
        .background(Brand.background)
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = L("Choose a file that lists what the other assistant knows about you.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let result = DocumentReader.readText(from: url, limit: 200_000)
        if result.text.isEmpty {
            note = result.note.isEmpty ? L("Nothing could be read from that file.") : result.note
        } else {
            pasted = result.text
            note = ""
        }
    }

    private func review() {
        let parsed = MemoryImport.parse(pasted)
        if parsed.isEmpty {
            note = L("No facts were found. Each one should be on its own line, for example a bullet starting with a dash.")
            return
        }
        note = ""
        candidates = parsed.map { item in
            let saved = app.memoryExists(item.text)
            return MemoryImport.Candidate(text: item.text, category: MemoryCategory.all.contains(item.category) ? item.category : "General", keep: !saved, alreadySaved: saved)
        }
        reviewed = true
    }

    private func runImport() {
        let chosenItems = candidates.filter { $0.keep }.map { (text: $0.text, category: $0.category) }
        let added = app.importMemories(chosenItems)
        app.status = added == 1 ? L("1 memory imported") : LF("%lld memories imported", added)
        dismiss()
    }
}

struct MemoryScreen: View {
    @EnvironmentObject var app: AppModel
    @State private var newText = ""
    @State private var newCategory = "General"
    @State private var newImportance = 2
    @State private var filterCategory = "All"
    @State private var showImport = false

    private var visible: [MemoryItem] {
        app.filteredMemories.filter { filterCategory == "All" || $0.category == filterCategory }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Memory that works for you.")
                .font(.system(size: 24, design: .serif)).foregroundStyle(Brand.ink)
            Text("Everything here is given to Satchel with every message, so it always knows it. Stored in your Satchel folder.")
                .font(.system(size: 12)).foregroundStyle(Brand.muted)

            HStack(spacing: 8) {
                TextField("Add something for Satchel to remember…", text: $newText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addNew() }
                Picker("", selection: $newCategory) {
                    ForEach(MemoryCategory.all, id: \.self) { name in
                        Text(L(name)).tag(name)
                    }
                }.labelsHidden().frame(width: 120)
                Picker("", selection: $newImportance) {
                    Text("Low").tag(1)
                    Text("Normal").tag(2)
                    Text("High").tag(3)
                }.labelsHidden().frame(width: 90)
                Button("Add") { addNew() }
                    .buttonStyle(.borderedProminent).tint(Brand.accent)
                    .disabled(newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            HStack(spacing: 8) {
                TextField("Search memories", text: $app.memorySearch)
                    .textFieldStyle(.roundedBorder)
                Picker("", selection: $filterCategory) {
                    Text("All categories").tag("All")
                    ForEach(MemoryCategory.all, id: \.self) { name in
                        Text(L(name)).tag(name)
                    }
                }.labelsHidden().frame(width: 150)
                Text(LF("%lld of %lld", visible.count, app.memories.count))
                    .font(.system(size: 10)).foregroundStyle(Brand.muted)
                Button("Import…") { showImport = true }.buttonStyle(.bordered).controlSize(.small)
                    .help("Bring memories over from ChatGPT, Claude, Gemini or a file")
                Button("Export…") { app.exportMemories() }.buttonStyle(.bordered).controlSize(.small)
                    .help("Save your memories as a Markdown file")
            }

            if visible.isEmpty {
                Text(L(app.memories.isEmpty ? "Nothing saved yet. Add a memory above, or just tell Satchel \"remember that …\" in a chat." : "No memories match."))
                    .font(.system(size: 12)).foregroundStyle(Brand.muted)
                    .padding(.top, 8)
            }

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(visible) { item in
                        MemoryRow(item: item)
                    }
                }
            }

            Text("Stored in your Satchel folder · High-importance memories are repeated to the AI on every message.")
                .font(.system(size: 10)).foregroundStyle(Brand.muted)
        }.padding(28)
        .sheet(isPresented: $showImport) { MemoryImportSheet().environmentObject(app) }
    }

    private func addNew() {
        if app.addMemory(newText, category: newCategory, importance: newImportance) { newText = "" }
    }
}

struct MemoryRow: View {
    @EnvironmentObject var app: AppModel
    let item: MemoryItem
    @State private var editing = false
    @State private var draft = ""
    @State private var draftCategory = "General"
    @State private var draftImportance = 2

    var body: some View {
        let level = min(3, max(1, item.importance))
        VStack(alignment: .leading, spacing: 8) {
            if editing {
                TextField("Memory", text: $draft, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(1...4)
                HStack(spacing: 8) {
                    Picker("", selection: $draftCategory) {
                        ForEach(MemoryCategory.all, id: \.self) { name in
                            Text(L(name)).tag(name)
                        }
                    }.labelsHidden().frame(width: 120)
                    Picker("", selection: $draftImportance) {
                        Text("Low").tag(1)
                        Text("Normal").tag(2)
                        Text("High").tag(3)
                    }.labelsHidden().frame(width: 90)
                    Spacer()
                    Button("Cancel") { editing = false }
                        .buttonStyle(.bordered).controlSize(.small)
                    Button("Save") {
                        app.updateMemory(id: item.id, text: draft, category: draftCategory, importance: draftImportance)
                        editing = false
                    }.buttonStyle(.borderedProminent).tint(Brand.accent).controlSize(.small)
                }
            } else {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.text)
                            .font(.system(size: 13)).foregroundStyle(Brand.text)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 8) {
                            Text(L(item.category).uppercased())
                                .font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(Brand.accent)
                            Text(String(repeating: "★", count: level) + String(repeating: "☆", count: 3 - level))
                                .font(.system(size: 10)).foregroundStyle(Brand.muted)
                        }
                    }
                    Button {
                        draft = item.text
                        draftCategory = item.category
                        draftImportance = item.importance
                        editing = true
                    } label: {
                        Image(systemName: "pencil")
                    }.buttonStyle(.plain).foregroundStyle(Brand.muted).help("Edit").accessibilityLabel("Edit this memory")
                    Button { app.deleteMemory(id: item.id) } label: {
                        Image(systemName: "trash")
                    }.buttonStyle(.plain).foregroundStyle(Brand.muted).help("Delete").accessibilityLabel("Delete this memory")
                }
            }
        }
        .padding(12)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.border.opacity(0.8)))
    }
}
