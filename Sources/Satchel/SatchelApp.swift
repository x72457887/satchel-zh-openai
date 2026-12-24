// Satchel · SatchelApp.swift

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



@main

struct SatchelApp: App {

    @StateObject private var app = AppModel()

    var body: some Scene {

        WindowGroup {

            RootView()

                .environmentObject(app)

                .frame(minWidth: 820, minHeight: 540)

                .background(Brand.background)

        }

        .windowStyle(.hiddenTitleBar)

        .defaultSize(width: 1280, height: 820)

    }

}

struct MainView: View {

    @EnvironmentObject var app: AppModel

    var body: some View {

        HStack(spacing: 0) {

            Sidebar()

                .frame(width: 260)

            Rectangle().fill(Brand.gold.opacity(0.35)).frame(width: 1)

            VStack(spacing: 0) {

                HeaderBar()

                Rectangle().fill(Brand.gold.opacity(0.25)).frame(height: 1)

                Group {

                    switch app.page {

                    case .chat: ChatScreen()

                    case .memory: MemoryScreen()

                    case .files: FilesScreen()

                    case .settings: SettingsScreen()

                    }

                }

                .frame(maxWidth: .infinity, maxHeight: .infinity)

            }

        }

        .background(Brand.background)

        .preferredColorScheme(Brand.isDark ? .dark : .light)
        .onAppear { GlobalQuickAccess.shared.install(app: app) }
        .sheet(isPresented: $app.showSwitcher) { ChatSwitcherSheet().environmentObject(app) }
        .background {
            // Command K opens the chat switcher.
            Button("Switch chat") { app.showSwitcher = true }
                .keyboardShortcut("k", modifiers: .command)
                .opacity(0).frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true)
        }

    }

}
