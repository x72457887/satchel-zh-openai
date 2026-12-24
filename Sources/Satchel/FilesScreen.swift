// Satchel · FilesScreen.swift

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

struct FilesScreen: View {

    @EnvironmentObject var app: AppModel

    var body: some View {

        VStack(alignment: .leading, spacing: 15) {

            Text("Your workspace").font(.system(size: 24, design: .serif)).foregroundStyle(Brand.ink)

            Text("Choose documents to add to a conversation. Copies are kept in the Documents folder inside your Satchel folder.")

                .font(.system(size: 12)).foregroundStyle(Brand.muted)

            Button { app.attachFile() } label: {

                Label("Add documents", systemImage: "plus")

                    .font(.system(size: 12, weight: .semibold))

                    .padding(12).foregroundStyle(.white).background(Brand.accent, in: RoundedRectangle(cornerRadius: 9))

            }.buttonStyle(.plain)

            Label("Documents folder in your Satchel folder", systemImage: "folder")

                .font(.system(size: 12)).foregroundStyle(Brand.green)

            Spacer()

        }.padding(28)

    }

}
