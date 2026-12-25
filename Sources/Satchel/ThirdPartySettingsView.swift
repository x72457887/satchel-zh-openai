// Satchel · ThirdPartySettingsView.swift
// Settings block for third-party OpenAI-compatible services. Kept in its own file to leave SettingsScreen small.

import SwiftUI

struct ThirdPartySettingsBlock: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Chat model source", selection: Binding(get: { app.chatProvider }, set: { app.chatProvider = $0; app.saveSettings() })) {
                Text("Local Ollama (on this Mac)").tag(ThirdPartyProvider.providerOllama)
                Text("Third-party service (OpenAI-compatible)").tag(ThirdPartyProvider.providerOpenAICompatible)
            }
            Text("Local mode uses the Ollama engine and the models above. Third-party mode sends chats and quick questions to the service configured below.")
                .font(.system(size: 10)).foregroundStyle(Brand.muted)
            field("Service name", hint: "A name shown in the app, for example DeepSeek", text: $app.thirdPartyName, secure: false)
            field("API Base URL", hint: "For example https://api.deepseek.com/v1", text: $app.thirdPartyBaseURL, secure: false)
            if app.thirdPartyBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("http://") {
                Text("This address uses http://, so the API key and chats are sent without encryption. Use https:// unless the service runs on your own network.")
                    .font(.system(size: 10)).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            field("API Key", hint: "Kept only in this Satchel folder, never shown in chats", text: $app.thirdPartyAPIKey, secure: true)
            field("Model ID", hint: "For example deepseek-chat or gpt-4o-mini", text: $app.thirdPartyModelID, secure: false)
            HStack(spacing: 10) {
                Button("Save third-party settings") { app.saveThirdPartySettings() }
                    .buttonStyle(.borderedProminent).tint(Brand.accent).foregroundStyle(Brand.buttonText)
                if app.usesThirdParty {
                    Label(L(app.thirdPartyReady ? "Ready to use" : "Not configured yet"), systemImage: app.thirdPartyReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(app.thirdPartyReady ? Brand.accent : .orange)
                }
            }
            Text("Requests use the OpenAI Chat Completions protocol: POST to <Base URL>/chat/completions with an Authorization: Bearer header. With Computer control on, the third-party model can use the Reminders, Notes and notes folder tools (each change asks first) and read saved memories; commands, AppleScript, screen control, mail, local vision models, picture making and model downloads stay on the local Ollama engine.")
                .font(.system(size: 10)).foregroundStyle(Brand.muted)
        }
        .onDisappear { app.saveThirdPartySettings() }
    }

    @ViewBuilder private func field(_ label: LocalizedStringKey, hint: LocalizedStringKey, text: Binding<String>, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.text)
            Group {
                if secure {
                    SecureField("", text: text)
                } else {
                    TextField("", text: text)
                }
            }
            .textFieldStyle(.roundedBorder).font(.system(size: 12))
            .onSubmit { app.saveThirdPartySettings() }
            Text(hint).font(.system(size: 9)).foregroundStyle(Brand.muted)
        }
    }
}
