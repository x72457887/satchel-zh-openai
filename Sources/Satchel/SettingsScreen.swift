// Satchel · SettingsScreen.swift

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

/// Settings box for the instructions Satchel follows in every chat.
struct StandingInstructionsEditor: View {
    @EnvironmentObject var app: AppModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Standing instructions").font(.system(size: 12, weight: .semibold)).foregroundStyle(Brand.text)
            TextEditor(text: $app.customInstructions)
                .focused($focused)
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 92)
                .background(Brand.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Brand.border))
                .onChange(of: focused) { _, isFocused in if !isFocused { app.saveSettings() } }
                .onDisappear { app.saveSettings() }
            Text("Anything you want followed in every chat, for example \"Explain things simply\" or \"Always give code in Python\". The first 1,500 characters are used. They never override the rules about honesty or asking before actions.")
                .font(.system(size: 10)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ActionHistoryView: View {
    @EnvironmentObject var app: AppModel
    @State private var open = false
    @State private var entries: [ActionLog.Entry] = []

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            if entries.isEmpty {
                Text("Nothing has been logged yet. Actions you allow will appear here.")
                    .font(.system(size: 11)).foregroundStyle(Brand.muted)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 8) {
                                Text(entry.action).font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.text)
                                if let when = entry.when {
                                    Text(when.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 10)).foregroundStyle(Brand.muted)
                                }
                            }
                            Text(entry.details).font(.system(size: 10)).foregroundStyle(Brand.muted).lineLimit(2)
                            if !entry.result.isEmpty {
                                Text(entry.result).font(.system(size: 10)).foregroundStyle(Brand.muted).lineLimit(2)
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }
        } label: {
            Text("Recent actions").font(.system(size: 12, weight: .semibold))
        }
        .onChange(of: open) { _, isOpen in if isOpen { entries = app.recentActions() } }
    }
}

// MARK: - Dictation text rules

struct SettingsScreen: View {
    @EnvironmentObject var app: AppModel
    @State private var customModel = ""
    @State private var deleteConfirmation = ""
    private let columns = [GridItem(.adaptive(minimum:190),spacing:12)]
    enum SettingsTab: String, CaseIterable, Identifiable {
        case appearance = "Appearance"
        case chat = "Chat"
        case models = "AI models"
        case voice = "Voice"
        case control = "Computer control"
        case storage = "Storage and privacy"
        case connections = "Connections"
        case updates = "Updates"
        case danger = "Danger zone"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .appearance: return "paintpalette"
            case .chat: return "bubble.left.and.bubble.right"
            case .models: return "cpu"
            case .voice: return "waveform"
            case .control: return "cursorarrow.click.2"
            case .storage: return "lock.shield"
            case .connections: return "link"
            case .updates: return "arrow.down.circle"
            case .danger: return "exclamationmark.triangle"
            }
        }
        var blurb: String {
            switch self {
            case .appearance: return "Themes, colours and the app icon."
            case .chat: return "How answers are written, how web search behaves and the quick question bar."
            case .models: return "Which model does which job, and the engine that runs them."
            case .voice: return "Speaking replies aloud, the voice, speed and pitch."
            case .control: return "What the assistant may do on this Mac, always with your approval."
            case .storage: return "Where your data lives and what leaves this Mac."
            case .connections: return "Optional links to GitHub, Google and your mailbox. Everything here is off until you switch it on."
            case .updates: return "Check for a newer Satchel and see what changed."
            case .danger: return "Permanent actions that cannot be undone."
            }
        }
    }
    @State private var tab: SettingsTab = .appearance

    private static func tab(for title:String)->SettingsTab {
        if title.hasPrefix("THEMES") || title.hasPrefix("CUSTOM") || title.hasPrefix("APPLICATION") { return .appearance }
        if title.hasPrefix("VOICE") { return .voice }
        if title.hasPrefix("CHAT") || title.hasPrefix("QUICK") { return .chat }
        if title.hasPrefix("AI MODELS") || title.hasPrefix("LOCAL AI") || title.hasPrefix("THIRD-PARTY") { return .models }
        if title.hasPrefix("COMPUTER") { return .control }
        if title.hasPrefix("DANGER") { return .danger }
        if title.hasPrefix("CONNECTIONS") || title.hasPrefix("MAIL") { return .connections }
        if title.hasPrefix("UPDATES") { return .updates }
        return .storage
    }

    private var categoryList: some View {
        VStack(alignment:.leading,spacing:4) {
            Text("SETTINGS").font(.system(size:10,weight:.bold)).tracking(1.4).foregroundStyle(Brand.muted).padding(.horizontal,12).padding(.bottom,8)
            ForEach(SettingsTab.allCases) { item in
                Button { tab = item } label: {
                    HStack(spacing:10) {
                        Image(systemName:item.icon).font(.system(size:13)).frame(width:20)
                        Text(L(item.rawValue)).font(.system(size:13,weight:tab == item ? .semibold : .regular))
                        Spacer()
                    }
                    .foregroundStyle(tab == item ? Brand.accent : Brand.text)
                    .padding(.horizontal,12).padding(.vertical,9)
                    .background(tab == item ? Brand.accent.opacity(0.14) : Color.clear,in:RoundedRectangle(cornerRadius:10))
                    .contentShape(RoundedRectangle(cornerRadius:10))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(14).frame(width:210)
        .background(Brand.surface.opacity(0.5))
    }

    var body: some View {
        HStack(spacing:0) {
            categoryList
            Rectangle().fill(Brand.border.opacity(0.7)).frame(width:1)
            ScrollView {
            VStack(alignment:.leading,spacing:20) {
                VStack(alignment:.leading,spacing:5) {
                    Text(L(tab.rawValue)).font(.system(size:26,weight:.semibold,design:.rounded)).foregroundStyle(Brand.text)
                    Text(L(tab.blurb)).font(.system(size:12)).foregroundStyle(Brand.muted)
                }
                section("THEMES", subtitle:"Choose a coordinated palette. Text, surfaces, controls and accents are designed to work together.") {
                    Toggle(isOn:Binding(get:{ app.matchSystemAppearance }, set:{ app.matchSystemAppearance=$0; app.saveSettings() })) {
                        VStack(alignment:.leading,spacing:2) {
                            Text("Match macOS appearance").font(.system(size:12,weight:.semibold)).foregroundStyle(Brand.text)
                            Text("Uses Satchel Light when your Mac is in light mode and Satchel Dark when it is in dark mode.").font(.system(size:11)).foregroundStyle(Brand.muted)
                        }
                    }.toggleStyle(.switch)
                    LazyVGrid(columns:columns,spacing:12) { ForEach(ThemePreset.allCases) { preset in themeCard(preset) } }
                }
                section("CUSTOM COLOURS", subtitle:"Override individual interface colours. Changes are applied immediately and saved automatically.") {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:245),spacing:12)],spacing:12) {
                        ForEach(app.colourLabels) { item in
                            HStack {
                                Text(item.label).font(.system(size:12,weight:.medium)).foregroundStyle(Brand.text)
                                Spacer()
                                ColorPicker("",selection:app.colourBinding(item.key),supportsOpacity:false).labelsHidden()
                            }.padding(10).background(Brand.background.opacity(0.42),in:RoundedRectangle(cornerRadius:9))
                        }
                    }
                    HStack {
                        Button("Reset colours to theme") { app.resetCustomColours() }.buttonStyle(.bordered)
                        Spacer()
                        Text("14 editable colour roles").font(.system(size:10)).foregroundStyle(Brand.muted)
                    }
                }
                section("APPLICATION ICON",subtitle:"Choose your own square artwork. The image is saved in your Satchel folder and previewed in the app.") {
                    HStack(spacing:14) {
                        Image(nsImage:NSApp.applicationIconImage ?? NSImage(size:NSSize(width:64,height:64)))
                            .resizable().aspectRatio(contentMode:.fit).frame(width:58,height:58).clipShape(RoundedRectangle(cornerRadius:13))
                        VStack(alignment:.leading,spacing:4) {
                            Text("Custom application artwork").font(.system(size:12,weight:.semibold)).foregroundStyle(Brand.text)
                            Text(L(app.iconStatus)).font(.system(size:10)).foregroundStyle(Brand.muted)
                        }
                        Spacer()
                        Button("Upload icon…") { app.chooseApplicationIcon() }.buttonStyle(.borderedProminent).tint(Brand.accent).foregroundStyle(Brand.buttonText)
                    }
                }
                section("VOICE · KOKORO NEURAL SPEECH",subtitle:"Generate natural speech locally, on this Mac. Apple speech remains available as a fallback.") {
                    Toggle("Enable spoken responses",isOn:$app.voiceEnabled).tint(Brand.accent)
                        .onChange(of:app.voiceEnabled) { _, _ in app.saveSettings() }
                    Toggle("Automatically speak Talk mode replies",isOn:$app.autoSpeakResponses).tint(Brand.accent)
                        .onChange(of:app.autoSpeakResponses) { _, _ in app.saveSettings() }
                    Picker("Speech engine",selection:$app.voiceEngine) {
                        Text("Kokoro neural voice").tag("Kokoro")
                        Text("Apple speech fallback").tag("Apple")
                    }.onChange(of:app.voiceEngine) { _, _ in app.voiceEngineChanged() }
                    Picker("Voice",selection:$app.kokoroVoice) {
                        ForEach(AppModel.britishVoices,id:\.id) { voice in
                            Text(L(voice.name)).tag(voice.id)
                        }
                    }.onChange(of:app.kokoroVoice) { _, _ in app.saveSettings() }
                    VStack(alignment:.leading,spacing:5) {
                        HStack {
                            Text("Speaking speed").font(.system(size:12,weight:.medium)).foregroundStyle(Brand.text)
                            Spacer()
                            Text(String(format:"%.2fx",app.kokoroSpeed)).font(.system(size:11,weight:.regular,design:.monospaced)).foregroundStyle(Brand.muted)
                        }
                        Slider(value:$app.kokoroSpeed,in:0.7...1.2,step:0.05)
                            .tint(Brand.accent).onChange(of:app.kokoroSpeed) { _, _ in app.saveSettings() }
                    }
                    VStack(alignment:.leading,spacing:5) {
                        HStack {
                            Text("Voice pitch").font(.system(size:12,weight:.medium)).foregroundStyle(Brand.text)
                            Spacer()
                            Text(app.kokoroPitch == 0 ? L("Natural") : String(format:"%+.1f",app.kokoroPitch)).font(.system(size:11,weight:.regular,design:.monospaced)).foregroundStyle(Brand.muted)
                        }
                        Slider(value:$app.kokoroPitch,in:-4...4,step:0.5)
                            .tint(Brand.accent).onChange(of:app.kokoroPitch) { _, _ in app.saveSettings() }
                    }
                    HStack(spacing:10) {
                        Button("Preview selected voice") { app.previewKokoroVoice() }
                            .buttonStyle(.borderedProminent).tint(Brand.accent).foregroundStyle(Brand.buttonText)
                        Button("Stop speech") { app.stopSpeaking() }.buttonStyle(.bordered)
                        if !app.kokoroReady {
                            Button(L(app.voiceInstalling ? "Installing…" : "Install the natural voice")) { app.installVoice() }
                                .buttonStyle(.bordered).disabled(app.voiceInstalling)
                        }
                    }
                    if app.voiceInstalling || !app.voiceLog.isEmpty {
                        Text(L(app.voiceLog)).font(.system(size:10,design:.monospaced)).foregroundStyle(Brand.muted).lineLimit(8)
                    }
                    Label(L(app.kokoroReady ? "Kokoro model and runtime installed" : "Kokoro runtime not yet installed"),systemImage:app.kokoroReady ? "checkmark.circle.fill":"exclamationmark.triangle.fill")
                        .font(.system(size:11,weight:.medium)).foregroundStyle(app.kokoroReady ? Brand.accent:.orange)
                    Text(L(app.kokoroStatus)).font(.system(size:10)).foregroundStyle(Brand.muted).textSelection(.enabled)
                    Text("Pitch makes the voice higher or lower without changing its speed. Natural leaves the voice exactly as Kokoro makes it. Apple speech ignores this setting.")
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                }
                Group {
                section("CHAT BEHAVIOUR",subtitle:"How Satchel answers, searches and tells you it is done.") {
                    Picker("Web access",selection:$app.webMode) {
                        Text("Auto: search when it helps").tag("Auto")
                        Text("Always search the web").tag("On")
                        Text("Off: stay fully offline").tag("Off")
                    }.onChange(of:app.webMode) { _, _ in app.saveSettings() }
                    Text("Web searches use DuckDuckGo and Wikipedia with no account or key. Only your search words leave this Mac, and nothing from the web is stored on it. With access Off, Satchel never touches the internet.")
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                    Toggle("Allow emojis in replies",isOn:$app.allowEmojis).tint(Brand.accent)
                        .onChange(of:app.allowEmojis) { _, _ in app.saveSettings() }
                    Toggle("Let the AI name new chats",isOn:$app.autoTitles).tint(Brand.accent)
                        .onChange(of:app.autoTitles) { _, _ in app.saveSettings() }
                    Text("After the first answer, the same local model gives the chat a short name. A chat you rename yourself is never changed.")
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                    Text("Reply length").font(.system(size:12,weight:.semibold)).foregroundStyle(Brand.text)
                    Picker("Reply length", selection: $app.replyStyle) {
                        Text("Short").tag("Short")
                        Text("Balanced").tag("Balanced")
                        Text("Detailed").tag("Detailed")
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
                    .onChange(of: app.replyStyle) { _, _ in app.saveSettings() }
                    StandingInstructionsEditor()
                    Toggle("Send a Mac notification when a response is finished",isOn:$app.notifyOnFinish).tint(Brand.accent)
                        .onChange(of:app.notifyOnFinish) { _, _ in app.saveSettings() }
                    Toggle("Only when Satchel is not the front app",isOn:$app.notifyOnlyInBackground).tint(Brand.accent)
                        .disabled(!app.notifyOnFinish)
                        .onChange(of:app.notifyOnlyInBackground) { _, _ in app.saveSettings() }
                    Picker("Warn before deleting",selection:$app.deleteWarning) {
                        Text("Always").tag("Always")
                        Text("Only when deleting several things").tag("Several")
                        Text("Never").tag("Never")
                    }.onChange(of:app.deleteWarning) { _, _ in app.saveSettings() }
                    Picker("How much of a chat the AI can hold in mind at once",selection:$app.contextTokens) {
                        Text("Small (4,096)").tag(4096)
                        Text("Standard (8,192)").tag(8192)
                        Text("Large (16,384, needs more memory)").tag(16384)
                    }.onChange(of:app.contextTokens) { _, _ in app.saveSettings() }
                    Text("Older parts of a long chat are summarised automatically, and anything you ask it to remember \"for this chat\" is kept for that chat only.")
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                }
                section("AI MODELS",subtitle:"Pick a model for each job. Chat is used for everyday talk, the code model in Code mode, and the vision model when you attach a picture. Models are stored in your Satchel folder.") {
                    Text(LF("This Mac has %lld GB of memory. Models of about 3 to 8 billion parameters suit 8 to 16 GB.", app.physicalMemoryGB))
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                    modelPicker("CHAT MODEL",selection:$app.modelName,allowSame:false)
                    modelPicker("CODE MODEL (Code mode)",selection:$app.codeModelName,allowSame:true)
                    modelPicker("VISION MODEL (pictures)",selection:$app.visionModelName,allowSame:true)
                    Group {
                        Picker("Picture maker",selection:$app.imageBackend) {
                            Text("Off").tag("Off")
                            Text("Built-in: Bonsai (about 3.9 GB download, no other app needed)").tag("Bonsai")
                            Text("Draw Things app (local, needs its own download)").tag("DrawThings")
                            Text("Ollama image model (experimental, needs lots of memory)").tag("Ollama")
                        }.onChange(of:app.imageBackend) { _, _ in app.saveSettings() }
                        if app.imageBackend == "Bonsai" {
                            BonsaiSettingsBlock()
                        } else if app.imageBackend == "Ollama" {
                            modelPicker("IMAGE MODEL (Ollama)",selection:$app.imageModelName,allowSame:true,emptyLabel:"None (drawing is off)")
                        } else {
                            Text("Install the free Draw Things app, download a small image model inside it, then open its settings and switch on the API server (port 7860). Satchel frees the chat model's memory, asks Draw Things for the picture and saves it in the Generated folder. The model, size and quality are the ones chosen in Draw Things. Draw Things keeps its own settings and history in the Mac's Library folder.")
                                .font(.system(size:10)).foregroundStyle(Brand.muted)
                            Button("Get Draw Things") {
                                if let url = URL(string:"https://drawthings.ai") { NSWorkspace.shared.open(url) }
                            }.buttonStyle(.bordered)
                        }
                        Text("To draw a picture, type /image followed by what you want, or ask \"draw a picture of ...\". It can take a few minutes.")
                            .font(.system(size:10)).foregroundStyle(Brand.muted)
                    }
                    VStack(alignment:.leading,spacing:6) {
                        Text("INSTALLED MODELS").font(.system(size:9,weight:.bold)).tracking(1.2).foregroundStyle(Brand.muted)
                        if app.installedModels.isEmpty {
                            Text("None found yet. Press Test / start engine below to refresh.").font(.system(size:11)).foregroundStyle(Brand.muted)
                        }
                        ForEach(app.installedModels) { model in
                            HStack {
                                Text(model.name).font(.system(size:12,weight:.medium,design:.monospaced)).foregroundStyle(Brand.text)
                                Spacer()
                                Text(model.sizeText).font(.system(size:11)).foregroundStyle(Brand.muted)
                                Button("Remove") { app.deleteModel(model.name) }.buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                    }
                    VStack(alignment:.leading,spacing:8) {
                        Text("SUGGESTED DOWNLOADS (needs the internet once)").font(.system(size:9,weight:.bold)).tracking(1.2).foregroundStyle(Brand.muted)
                        ForEach(suggestedDownloads) { suggestion in
                            HStack(alignment:.top) {
                                VStack(alignment:.leading,spacing:2) {
                                    Text(verbatim: "\(L(suggestion.role)) · \(suggestion.tag)").font(.system(size:12,weight:.medium)).foregroundStyle(Brand.text)
                                    Text(verbatim: "\(L(suggestion.note)) \(L(suggestion.size)).").font(.system(size:10)).foregroundStyle(Brand.muted)
                                }
                                Spacer()
                                Button("Download") { app.pullModel(suggestion.tag,role:suggestion.role) }
                                    .buttonStyle(.borderedProminent).tint(Brand.accent).foregroundStyle(Brand.buttonText)
                                    .controlSize(.small).disabled(app.isPullingModel)
                            }
                        }
                    }
                    HStack(spacing:8) {
                        TextField("Any other model name, for example llama3.2:3b",text:$customModel).textFieldStyle(.roundedBorder).font(.system(size:12))
                        Button("Download") { app.pullModel(customModel); customModel = "" }
                            .buttonStyle(.bordered).disabled(app.isPullingModel || customModel.trimmingCharacters(in:.whitespaces).isEmpty)
                    }
                    if app.isPullingModel {
                        if let progress = app.modelPullProgress { ProgressView(value:progress).tint(Brand.accent) } else { ProgressView().controlSize(.small) }
                        Button("Cancel download") { app.cancelModelPull() }.buttonStyle(.bordered).controlSize(.small)
                    }
                    if !app.modelPullStatus.isEmpty {
                        Text(L(app.modelPullStatus)).font(.system(size:10)).foregroundStyle(Brand.muted).textSelection(.enabled)
                    }
                }
                section("THIRD-PARTY MODELS",subtitle:"Chat with a cloud or self-hosted service that speaks the OpenAI Chat Completions protocol, such as DeepSeek or OpenAI. Local Ollama models remain available and unchanged.") {
                    ThirdPartySettingsBlock()
                }
                section("COMPUTER CONTROL",subtitle:"Let Satchel check your calendar and email, run commands and control apps on this Mac. It is off until you turn it on.") {
                    Picker("Actions",selection:$app.actionsMode) {
                        Text("Off").tag("Off")
                        Text("On: ask me before anything that changes something").tag("Changes")
                        Text("On: ask me before every action").tag("All")
                    }.onChange(of:app.actionsMode) { _, _ in app.saveSettings() }
                    Text("Reading your calendar and email needs a permission the first time, which macOS asks for. Running commands, AppleScript, opening things, writing files, adding calendar events and starting email drafts always show you exactly what will happen first. It never uses sudo, and a draft is opened in Mail for you to send yourself.")
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                    Text("To click, type and scroll for you, Satchel needs Accessibility (to move the mouse and press keys) and Screen Recording (to see the screen). macOS asks the first time. It hides its own window first so the clicks go to the app behind it, and every click or keystroke is shown to you for approval.")
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                    Text("A small local model can misunderstand a request. Read what it asks to do before you allow it. The Stop button above the message box cancels an action in progress.")
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                    HStack(spacing:10) {
                        Button("Open Privacy settings") {
                            if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy") { NSWorkspace.shared.open(url) }
                        }.buttonStyle(.bordered)
                        Button("Open Accessibility settings") {
                            if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
                        }.buttonStyle(.bordered)
                        Button("Show action log") { app.revealActionLog() }.buttonStyle(.bordered)
                    }
                    ActionHistoryView()
                }
                section("CONNECTIONS",subtitle:"Optional links to GitHub, Google files, Reminders, Contacts, Notes, Notion, Todoist and your own services. Off until you switch them on.") {
                    ConnectionsSettingsBlock()
                    Divider()
                    ConnectorsSettingsBlock()
                }
                section("BACKUP",subtitle:"Keep a copy of your chats, memory and settings somewhere safe.") {
                    BackupSettingsBlock()
                }
                section("MAIL",subtitle:"Choose how Satchel reads your email. Off until an Action asks for it, and always read-only.") {
                    MailSettingsBlock()
                }
                section("UPDATES",subtitle:"Check for a newer Satchel, and see what changed.") {
                    UpdateSettingsBlock()
                }
                section("LOCAL AI ENGINE",subtitle:"The models run locally through Ollama. No administrator access is used.") {
                    Text("Private engine on 127.0.0.1:11435. Satchel starts it from your Satchel folder and stops it when you quit. The engine itself never connects to any other server.").font(.system(size:10)).foregroundStyle(Brand.muted)
                    HStack(spacing:10) {
                        Button("Save settings") { app.saveSettings() }.buttonStyle(.borderedProminent).tint(Brand.accent).foregroundStyle(Brand.buttonText)
                        Button("Test / start engine") { Task { await app.startEngine() } }.buttonStyle(.bordered)
                    }
                }
                }
                section("QUICK ACCESS",subtitle:"Open a compact question bar from anywhere while Satchel is running.") {
                    Label("Control + Option + Space", systemImage:"keyboard")
                        .font(.system(size:12,weight:.semibold)).foregroundStyle(Brand.text)
                    Text("The first time, macOS may require Satchel to be allowed under System Settings → Privacy & Security → Input Monitoring. The shortcut only detects the chosen key combination.")
                        .font(.system(size:10)).foregroundStyle(Brand.muted)
                }
                section("STORAGE AND PRIVACY",subtitle:"Satchel keeps your chats, memory, models and settings in one folder and does not scan your Mac.") {
                    Label(L(app.usbAvailable ? "Storage is ready" : "Storage is not available"),systemImage:app.usbAvailable ? "checkmark.circle.fill":"exclamationmark.triangle.fill")
                        .font(.system(size:12,weight:.medium)).foregroundStyle(app.usbAvailable ? Brand.accent:.orange)
                    Text(verbatim: app.workspacePath).font(.system(size:11,design:.monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled)
                    Text(L(app.workspaceKind == "drive" ? "This folder is on an external drive. Use Safe Eject so everything is saved before you unplug it." : "This folder is on this Mac. To keep nothing on the Mac, run setup again and choose a USB drive."))
                        .font(.system(size:11)).foregroundStyle(Brand.muted)
                    HStack(spacing:10) {
                        Button("Show in Finder") { app.revealWorkspace() }.buttonStyle(.bordered)
                        Button("Run setup again") { app.restartSetup() }.buttonStyle(.bordered)
                    }
                    Text("Satchel uses the internet only when you ask: downloading the engine, models and voice, and web search if you leave it on. It never asks for an administrator password.")
                        .font(.system(size:11)).foregroundStyle(Brand.muted)
                }
                section("DANGER ZONE",subtitle:"Permanent actions. There is no undo, and nothing goes to the Bin.") {
                    VStack(alignment:.leading,spacing:10) {
                        Text("Delete Satchel and everything it has stored").font(.system(size:13,weight:.semibold)).foregroundStyle(Color.red)
                        Text("This permanently deletes your Satchel folder (every chat, memory, document, picture, model, the engine and the voice), the Satchel app itself, and its settings, caches and permission records on this Mac.")
                            .font(.system(size:11)).foregroundStyle(Brand.muted)
                        Text(verbatim: app.workspacePath).font(.system(size:11,design:.monospaced)).foregroundStyle(Brand.text).textSelection(.enabled)
                        Text("Back up anything you want to keep first. Apps such as Draw Things keep their own files, which Satchel cannot remove.")
                            .font(.system(size:11)).foregroundStyle(Brand.muted)
                        TextField("Type DELETE to unlock the button",text:$deleteConfirmation)
                            .textFieldStyle(.roundedBorder).frame(maxWidth:280)
                        Button { app.deleteEverything() } label: {
                            Label(L(app.dangerBusy ? "Deleting…" : "Delete Satchel and all its files"),systemImage:"trash")
                        }
                        .buttonStyle(.borderedProminent).tint(.red)
                        .disabled(deleteConfirmation != "DELETE" || app.dangerBusy)
                        if !app.dangerMessage.isEmpty {
                            Text(L(app.dangerMessage)).font(.system(size:11)).foregroundStyle(Color.orange)
                        }
                    }
                }
                Text(app.status).font(.system(size:10)).foregroundStyle(Brand.muted)
            }.padding(26)
            }
        }.background(Brand.background)
            .onAppear { Task { await app.refreshInstalledModels() } }
    }
    @ViewBuilder private func section<Content:View>(_ title:String,subtitle:String,@ViewBuilder content:()->Content)->some View {
        if SettingsScreen.tab(for: title) == tab {
            VStack(alignment:.leading,spacing:12) {
                Text(L(title)).font(.system(size:10,weight:.bold)).tracking(1.4).foregroundStyle(Brand.muted)
                Text(L(subtitle)).font(.system(size:11)).foregroundStyle(Brand.muted)
                content()
            }.padding(16).frame(maxWidth:.infinity,alignment:.leading)
                .background(Brand.surface,in:RoundedRectangle(cornerRadius:15))
                .overlay(RoundedRectangle(cornerRadius:15).stroke(Brand.border.opacity(0.8),lineWidth:1))
        }
    }
    @ViewBuilder private func themeCard(_ preset:ThemePreset)->some View {
        let p=preset.palette; let selected=app.selectedTheme==preset.rawValue
        Button {
            withAnimation(.easeInOut(duration:0.2)) { app.matchSystemAppearance=false; app.selectedTheme=preset.rawValue; app.customColours.removeAll(); app.applyTheme(); app.saveSettings() }
        } label: {
            VStack(alignment:.leading,spacing:10) {
                HStack(spacing:4) {
                    ForEach([p.background,p.sidebar,p.surface,p.accent,p.secondaryAccent],id:\.self) { colour in RoundedRectangle(cornerRadius:5).fill(colour).frame(height:34) }
                }
                HStack {
                    VStack(alignment:.leading,spacing:3) {
                        Text(L(preset.title)).font(.system(size:13,weight:.semibold)).foregroundStyle(p.text)
                        Text(L(preset.subtitle)).font(.system(size:10)).foregroundStyle(p.muted).lineLimit(2)
                    }
                    Spacer()
                    if selected { Image(systemName:"checkmark.circle.fill").foregroundStyle(p.accent) }
                }
            }.padding(10).background(p.background,in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).stroke(selected ? p.accent:p.border,lineWidth:selected ? 2:1))
        }.buttonStyle(.plain)
    }
    private var suggestedDownloads:[ModelSuggestion] {
        let installed = Set(app.installedModels.map { $0.name })
        return AppModel.modelSuggestions.filter { !installed.contains($0.tag) }
    }
    private func pickerNames(including current:String)->[String] {
        var names = app.installedModels.map { $0.name }
        if !current.isEmpty && !names.contains(current) { names.insert(current,at:0) }
        return names
    }
    private func modelPicker(_ label:String,selection:Binding<String>,allowSame:Bool,emptyLabel:String = "Same as chat model")->some View {
        VStack(alignment:.leading,spacing:6) {
            Text(L(label)).font(.system(size:9,weight:.bold)).tracking(1.2).foregroundStyle(Brand.muted)
            Picker("",selection:selection) {
                if allowSame { Text(L(emptyLabel)).tag("") }
                ForEach(pickerNames(including:selection.wrappedValue),id:\.self) { name in
                    Text(name).tag(name)
                }
            }
            .labelsHidden()
            .onChange(of:selection.wrappedValue) { _, _ in app.saveSettings() }
        }
    }
    private func settingField(_ label:String,text:Binding<String>)->some View {
        VStack(alignment:.leading,spacing:6) {
            Text(label).font(.system(size:9,weight:.bold)).tracking(1.2).foregroundStyle(Brand.muted)
            TextField("",text:text).textFieldStyle(.roundedBorder).font(.system(size:12))
        }
    }
}
