// Satchel · SetupView.swift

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

// The first-run setup screen and the view that decides whether to show it.

struct RootView: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        Group {
            if app.needsSetup {
                SetupView()
            } else {
                MainView()
            }
        }
        .modifier(UpdateHost())
        // every control, link and sheet uses the Satchel colour instead of the system blue
        .tint(Brand.accent)
    }
}

struct SetupView: View {
    @EnvironmentObject var app: AppModel
    @State private var chosenModel = ""
    @State private var copyApp = true
    @State private var name = ""
    @State private var notes = ""

    var body: some View {
        ZStack {
            Brand.background.ignoresSafeArea()
            VStack(spacing: 0) {
                progressDots.padding(.top, 26)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        stepContent
                        if !app.setupError.isEmpty {
                            Text(app.setupError)
                                .font(.system(size: 12))
                                .foregroundStyle(Color.orange)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 40)
                    .padding(.vertical, 26)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .preferredColorScheme(Brand.isDark ? .dark : .light)
        .onAppear {
            chosenModel = app.recommendedModelID
            app.refreshDrives()
        }
    }

    // MARK: pieces

    private var progressDots: some View {
        HStack(spacing: 8) {
            ForEach(AppModel.SetupStep.allCases, id: \.rawValue) { step in
                Capsule()
                    .fill(step.rawValue <= app.setupStep.rawValue ? Brand.accent : Brand.border)
                    .frame(width: step == app.setupStep ? 26 : 8, height: 8)
            }
        }
    }

    @ViewBuilder private var stepContent: some View {
        switch app.setupStep {
        case .welcome: welcome
        case .location: location
        case .engine: engine
        case .model: model
        case .extras: extras
        case .finish: finish
        }
    }

    private func title(_ text: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L(text)).font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(Brand.text)
            Text(L(subtitle)).font(.system(size: 14)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func primaryButton(_ label: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L(label)).font(.system(size: 14, weight: .semibold)).frame(minWidth: 140).padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .tint(Brand.accent)
        .foregroundStyle(Brand.buttonText)
        .disabled(!enabled)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border))
    }

    // MARK: steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 84, height: 84)
            title("Welcome to Satchel", "A private AI assistant that runs on your own computer. Your chats, memory and files stay with you.")
            card {
                Label("Runs on your Mac. No account and no subscription.", systemImage: "lock.shield")
                Label("Remembers what you tell it, and you can edit or delete anything.", systemImage: "brain")
                Label("Reads documents, pictures and web pages when you ask.", systemImage: "doc.text.magnifyingglass")
                Label("Can use your calendar, mail and apps, only with your approval each time.", systemImage: "checkmark.shield")
            }
            .font(.system(size: 13))
            .foregroundStyle(Brand.text)
            Text("Setup takes a few minutes and needs the internet once, to download the engine and a language model. It never asks for an administrator password.")
                .font(.system(size: 12)).foregroundStyle(Brand.muted)
            primaryButton("Get started") { app.setupStep = .location }
            if app.setupAlreadyDone {
                Button("Back to Satchel") { app.leaveSetup() }.buttonStyle(.plain).foregroundStyle(Brand.accent)
            }
        }
    }

    private var location: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("Where should Satchel keep its files?", "Everything goes in one folder: chats, memory, models and settings. Plan for about 5 to 15 GB.")
            card {
                Label("On this Mac", systemImage: "laptopcomputer").font(.system(size: 15, weight: .semibold))
                Text(LF("Simple and fast. The folder is inside your Library: %@", WorkspaceLocation.macDefault.path))
                    .font(.system(size: 12)).foregroundStyle(Brand.muted)
                primaryButton("Use this Mac") { app.chooseMacLocation() }
            }
            .foregroundStyle(Brand.text)
            card {
                Label("On a USB drive or external disk", systemImage: "externaldrive").font(.system(size: 15, weight: .semibold))
                Text("Nothing but one small preference stays on this Mac, and you can take Satchel to another Apple-silicon Mac. Use a fast drive, and encrypt it in Finder if you want it protected.")
                    .font(.system(size: 12)).foregroundStyle(Brand.muted)
                if app.drives.isEmpty {
                    Text("No external drive found. Plug one in and press Refresh.")
                        .font(.system(size: 12)).foregroundStyle(Brand.muted)
                } else {
                    ForEach(app.drives) { drive in
                        HStack {
                            Image(systemName: drive.isInternal ? "internaldrive" : "externaldrive.fill")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(drive.name).font(.system(size: 13, weight: .medium))
                                Text(drive.freeText).font(.system(size: 11)).foregroundStyle(Brand.muted)
                            }
                            Spacer()
                            Button("Use this drive") { app.chooseDrive(drive, copyApp: copyApp) }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                Toggle("Also copy Satchel onto the drive so it runs from there", isOn: $copyApp)
                    .font(.system(size: 12)).tint(Brand.accent)
                Button("Refresh drives") { app.refreshDrives() }.buttonStyle(.plain).foregroundStyle(Brand.accent)
            }
            .foregroundStyle(Brand.text)
            Button("Back") { app.setupStep = .welcome }.buttonStyle(.plain).foregroundStyle(Brand.accent)
        }
    }

    private var engine: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("Install the engine", "Satchel runs language models with Ollama, an open-source engine. It is downloaded from Ollama's official release on GitHub (about 100 MB), checked against its published checksum, and kept inside your Satchel folder.")
            card {
                if app.engineInstalled && !app.setupBusy {
                    Label("The engine is installed.", systemImage: "checkmark.circle.fill").foregroundStyle(Brand.accent)
                    primaryButton("Continue") {
                        Task { await app.startEngine() }
                        app.setupStep = .model
                    }
                } else if app.setupBusy {
                    Text(app.setupMessage).font(.system(size: 13)).foregroundStyle(Brand.text)
                    if let value = app.setupProgress {
                        ProgressView(value: value).tint(Brand.accent)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Button("Cancel") { app.cancelEngineDownload() }.buttonStyle(.bordered)
                } else {
                    Text(LF("Folder: %@", app.workspacePath)).font(.system(size: 11, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled)
                    primaryButton("Download and install") { app.installEngine() }
                }
            }
            if !app.setupBusy { Button("Back") { app.setupStep = .location }.buttonStyle(.plain).foregroundStyle(Brand.accent) }
        }
    }

    private var model: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("Choose a language model", LF("This is the brain Satchel chats with. You can add more or change it later in Settings. It downloads once and then works offline. Your Mac has %lld GB of memory.", app.physicalMemoryGB))
            ForEach(app.setupModelChoices) { choice in
                Button {
                    if !app.isPullingModel { chosenModel = choice.id }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: chosenModel == choice.id ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(Brand.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(L(choice.title)).font(.system(size: 14, weight: .semibold))
                                if choice.id == app.recommendedModelID {
                                    Text("RECOMMENDED").font(.system(size: 9, weight: .bold)).tracking(1)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Brand.accent, in: Capsule()).foregroundStyle(Brand.buttonText)
                                }
                            }
                            Text(L(choice.note)).font(.system(size: 12)).foregroundStyle(Brand.muted)
                            Text(verbatim: choice.id + " · " + L(choice.size)).font(.system(size: 11, design: .monospaced)).foregroundStyle(Brand.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(chosenModel == choice.id ? Brand.accent : Brand.border, lineWidth: chosenModel == choice.id ? 2 : 1))
                    .foregroundStyle(Brand.text)
                }
                .buttonStyle(.plain)
            }
            let installed = app.installedModels.contains { $0.name == chosenModel }
            if app.isPullingModel {
                VStack(alignment: .leading, spacing: 8) {
                    Text(app.modelPullStatus).font(.system(size: 12)).foregroundStyle(Brand.text)
                    if let value = app.modelPullProgress { ProgressView(value: value).tint(Brand.accent) } else { ProgressView().controlSize(.small) }
                    Button("Cancel") { app.cancelModelPull() }.buttonStyle(.bordered)
                }
            } else if installed {
                Label(LF("%@ is ready.", chosenModel), systemImage: "checkmark.circle.fill").foregroundStyle(Brand.accent)
                primaryButton("Continue") { app.modelName = chosenModel; app.saveSettings(); app.setupStep = .extras }
            } else {
                primaryButton(LF("Download %@", chosenModel)) { app.installChatModel(chosenModel) }
                if !app.modelPullStatus.isEmpty {
                    Text(app.modelPullStatus).font(.system(size: 11)).foregroundStyle(Brand.muted)
                }
                Button("Skip for now") { app.setupStep = .extras }.buttonStyle(.plain).foregroundStyle(Brand.accent)
            }
            if !app.isPullingModel { Button("Back") { app.setupStep = .engine }.buttonStyle(.plain).foregroundStyle(Brand.accent) }
        }
    }

    private var extras: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("Make it yours", "Everything on this page is optional and can be changed later.")
            card {
                Text("About you").font(.system(size: 14, weight: .semibold))
                TextField("What should Satchel call you?", text: $name).textFieldStyle(.roundedBorder)
                TextField("Anything it should always remember or do, for example “Keep answers short.”", text: $notes, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(2...4)
                Text("These become the first items in Memory. You can edit them there.").font(.system(size: 11)).foregroundStyle(Brand.muted)
            }
            .foregroundStyle(Brand.text)
            card {
                Text("Natural voice").font(.system(size: 14, weight: .semibold))
                Text("A neural voice that reads answers aloud, fully offline once installed. It downloads about 300 MB and takes a few minutes. Without it Satchel uses the standard Mac voice.")
                    .font(.system(size: 12)).foregroundStyle(Brand.muted)
                if app.voiceInstalling {
                    if let value = app.setupProgress { ProgressView(value: value).tint(Brand.accent) } else { ProgressView().controlSize(.small) }
                    Text(app.voiceLog).font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).lineLimit(8)
                    Button("Cancel") { app.cancelVoiceInstall() }.buttonStyle(.bordered)
                } else if app.kokoroReady {
                    Label("The voice is installed.", systemImage: "checkmark.circle.fill").foregroundStyle(Brand.accent)
                } else {
                    Button("Install the voice") { app.installVoice() }.buttonStyle(.bordered)
                    if !app.voiceLog.isEmpty {
                        Text(app.voiceLog).font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).lineLimit(8)
                    }
                }
            }
            .foregroundStyle(Brand.text)
            Text("Web search, pictures, calendar and mail, and controlling apps are all switched off until you turn them on in Settings.")
                .font(.system(size: 12)).foregroundStyle(Brand.muted)
            HStack {
                Button("Back") { app.setupStep = .model }.buttonStyle(.plain).foregroundStyle(Brand.accent)
                Spacer()
                primaryButton("Continue", enabled: !app.voiceInstalling) { app.setupStep = .finish }
            }
        }
    }

    private var finish: some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 54)).foregroundStyle(Brand.accent)
            title("You are ready", LF("Satchel keeps everything in %@. Press Start to open your first chat.", app.workspacePath))
            card {
                Label("Settings has your model list, voice, web search, themes and computer control.", systemImage: "gearshape")
                Label("Memory shows everything Satchel remembers. Edit or delete anything.", systemImage: "brain")
                if app.workspaceKind == "drive" {
                    Label("Use Safe Eject before unplugging the drive.", systemImage: "eject")
                }
            }
            .font(.system(size: 13)).foregroundStyle(Brand.text)
            HStack {
                Button("Back") { app.setupStep = .extras }.buttonStyle(.plain).foregroundStyle(Brand.accent)
                Spacer()
                primaryButton("Start using Satchel") { app.finishSetup(name: name, notes: notes) }
            }
        }
    }
}
