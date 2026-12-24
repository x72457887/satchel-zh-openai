// Satchel · QuickAsk.swift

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

@MainActor
final class GlobalQuickAccess {
    static let shared = GlobalQuickAccess()
    private var monitor: Any?
    private var localMonitor: Any?
    private var panel: NSPanel?
    private weak var appModel: AppModel?

    func install(app: AppModel) {
        appModel = app
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 49,
                  event.modifierFlags.intersection([.control, .option]) == [.control, .option] else { return }
            Task { @MainActor in self?.showPanel() }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            if event.keyCode == 49,
               event.modifierFlags.intersection([.control, .option]) == [.control, .option] {
                Task { @MainActor in self?.showPanel() }
                return nil
            }
            return event
        }
    }

    private func showPanel() {
        guard let appModel else { return }
        if panel == nil {
            let window = NSPanel(contentRect:NSRect(x:0,y:0,width:620,height:360),
                styleMask:[.titled,.fullSizeContentView],
                backing:.buffered,defer:false)
            window.title = "Satchel Quick Ask"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isFloatingPanel = true
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
            window.isReleasedWhenClosed = false
            window.backgroundColor = NSColor.windowBackgroundColor
            window.contentView = NSHostingView(rootView:QuickAskView(app:appModel, close:{ [weak self] in self?.panel?.orderOut(nil) }).tint(Brand.accent))
            panel = window
        }
        if let screen = NSScreen.main, let panel {
            let origin = NSPoint(x:screen.visibleFrame.midX - panel.frame.width/2,
                                 y:screen.visibleFrame.midY - panel.frame.height/2 + 100)
            panel.setFrameOrigin(origin)
        }
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
}

struct QuickAskView: View {
    @ObservedObject var app: AppModel
    let close: () -> Void

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:9) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:25,height:25)
                    .clipShape(RoundedRectangle(cornerRadius:7))
                Text("SATCHEL").font(.system(size:12,weight:.bold)).tracking(1.1)
                Text("QUICK ASK").font(.system(size:9,weight:.semibold)).foregroundStyle(Brand.muted)
                Spacer()
                Button(action:close) { Image(systemName:"xmark").font(.system(size:11,weight:.semibold)).accessibilityLabel("Close") }.buttonStyle(.plain)
            }
            HStack(spacing:10) {
                Image(systemName:"magnifyingglass").foregroundStyle(Brand.muted)
                TextField("Ask anything…",text:$app.quickAskQuestion)
                    .textFieldStyle(.plain).font(.system(size:16))
                    .onSubmit { app.quickAskSubmit() }
                Button(action:{ app.quickAskSubmit() }) {
                    Image(systemName:"arrow.up").font(.system(size:12,weight:.bold)).accessibilityLabel("Ask")
                        .foregroundStyle(Brand.buttonText).frame(width:32,height:32)
                        .background(Brand.accent,in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain).disabled(app.quickAskQuestion.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || app.quickBusy)
            }
            .padding(12).background(Brand.surface,in:RoundedRectangle(cornerRadius:12))
            .overlay(RoundedRectangle(cornerRadius:12).stroke(Brand.border,lineWidth:1))
            if app.quickBusy {
                HStack(spacing:8) {
                    WorkingDots(size: 16)
                    Text("Thinking locally…").font(.system(size:10)).foregroundStyle(Brand.muted)
                    Spacer()
                    Button("Stop") { app.quickStop() }.buttonStyle(.plain).font(.system(size:10,weight:.semibold)).foregroundStyle(Brand.accent)
                }
            } else if !app.quickAnswer.isEmpty {
                VStack(alignment:.leading,spacing:8) {
                    if !app.quickQuestionShown.isEmpty {
                        Text(app.quickQuestionShown).font(.system(size:10,weight:.semibold)).foregroundStyle(Brand.muted).lineLimit(2)
                    }
                    ScrollView {
                        Text(app.quickAnswer).font(.system(size:12)).foregroundStyle(Brand.text)
                            .textSelection(.enabled)
                            .frame(maxWidth:.infinity,alignment:.leading)
                    }
                    .frame(maxHeight:.infinity)
                    HStack(spacing:14) {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(app.quickAnswer,forType:.string)
                        } label: { Label("Copy",systemImage:"doc.on.doc") }
                        Button {
                            app.quickOpenInChat()
                            close()
                        } label: { Label("Open in chat",systemImage:"bubble.left.and.bubble.right") }
                        Button {
                            app.quickNewQuestion()
                        } label: { Label("Clear",systemImage:"arrow.counterclockwise") }
                        Spacer()
                    }
                    .buttonStyle(.plain).font(.system(size:10,weight:.semibold)).foregroundStyle(Brand.accent)
                }
            } else {
                Text("Control + Option + Space to open this bar again. Quick Ask is separate from your chats and is not saved.").font(.system(size:10)).foregroundStyle(Brand.muted)
            }
        }
        .padding(18).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        .background(Brand.background)
        .onExitCommand(perform:close)
    }
}
