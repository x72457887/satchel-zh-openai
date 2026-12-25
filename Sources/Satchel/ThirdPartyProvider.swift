// Satchel · ThirdPartyProvider.swift
// Minimal support for third-party AI services that speak the OpenAI Chat Completions protocol.
// Only pure request/response translation lives here; AppModel owns configuration and state.

import Foundation

enum ThirdPartyProvider {

    /// Stored value for the built-in local Ollama engine.
    static let providerOllama = "ollama"
    /// Stored value for any service that speaks the OpenAI Chat Completions protocol.
    static let providerOpenAICompatible = "thirdparty"

    /// Name of the API key inside Configuration/connections.json (same private file as the other secrets).
    static let secretKeyName = "thirdPartyAPIKey"

    /// Builds the chat completions URL from a user supplied Base URL.
    /// https://api.deepseek.com/v1 -> https://api.deepseek.com/v1/chat/completions
    /// A Base URL that already ends in /chat/completions is accepted as well.
    static func chatCompletionsURL(base: String) -> URL? {
        let text = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, var components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty else { return nil }
        var path = components.percentEncodedPath
        while path.hasSuffix("/") { path.removeLast() }
        let suffix = "/chat/completions"
        if path.lowercased().hasSuffix(suffix) { path.removeLast(suffix.count) }
        components.percentEncodedPath = path + suffix
        components.fragment = nil
        return components.url
    }

    /// Chat Completions status codes that mean the request succeeded.
    static func isSuccess(status: Int) -> Bool {
        (200..<300).contains(status)
    }

    /// Removes reasoning blocks from a reply, matching the local Ollama path.
    static func strippingThinking(_ text: String) -> String {
        text.replacingOccurrences(of: "(?s)<think>.*?</think>", with: "", options: .regularExpression)
    }

    /// The name shown in the app for the configured third-party service.
    static func displayName(name: String, modelID: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return modelID.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func request(url: URL, apiKey: String, body: [String: Any], timeout: TimeInterval) -> URLRequest? {
        guard JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = data
        return request
    }

    /// Tools the third-party path may offer to the model.
    /// Limited to the user's built-in connectors (Reminders, Apple Notes and the notes folder).
    /// Commands, AppleScript, screen control, mail, GitHub, Google and file writing are not offered.
    static let allowedToolNames: Set<String> = [
        "reminders_list", "reminders_add", "reminders_complete",
        "notes_search", "notes_read", "notes_add",
        "vault_list", "vault_search", "vault_read", "vault_add"
    ]

    /// Keeps only the allowed connector tools from a list of function schemas.
    static func allowedTools(from schemas: [[String: Any]]) -> [[String: Any]] {
        schemas.filter { schema in
            guard let function = schema["function"] as? [String: Any],
                  let name = function["name"] as? String else { return false }
            return allowedToolNames.contains(name)
        }
    }

    /// Converts the app's internal Ollama-style message dictionaries into OpenAI Chat Completions messages.
    /// Images are sent as standard image_url content parts with a data URL.
    /// Tool calls are converted to the OpenAI shape, and each following tool result is paired
    /// with the call id it answers (the internal loop records results in the same order).
    static func openAIMessages(from messages: [[String: Any]]) -> [[String: Any]] {
        var output: [[String: Any]] = []
        var pendingIDs: [String] = []
        var counter = 0

        func argumentsText(_ value: Any?) -> String {
            if let raw = value as? String { return raw.isEmpty ? "{}" : raw }
            if let object = value, JSONSerialization.isValidJSONObject(object),
               let data = try? JSONSerialization.data(withJSONObject: object),
               let text = String(data: data, encoding: .utf8) {
                return text
            }
            return "{}"
        }

        for item in messages {
            let role = (item["role"] as? String) ?? "user"
            let text = (item["content"] as? String) ?? ""
            if role == "assistant", let calls = item["tool_calls"] as? [[String: Any]], !calls.isEmpty {
                var converted: [[String: Any]] = []
                for call in calls {
                    guard let function = call["function"] as? [String: Any] else { continue }
                    let name = (function["name"] as? String) ?? ""
                    var id = (call["id"] as? String) ?? ""
                    if id.isEmpty {
                        counter += 1
                        id = "call_\(counter)"
                    }
                    converted.append([
                        "id": id,
                        "type": "function",
                        "function": ["name": name, "arguments": argumentsText(function["arguments"])]
                    ])
                    pendingIDs.append(id)
                }
                output.append(["role": "assistant", "content": text, "tool_calls": converted])
                continue
            }
            if role == "tool" {
                let id = pendingIDs.isEmpty ? "call_0" : pendingIDs.removeFirst()
                output.append(["role": "tool", "tool_call_id": id, "content": text])
                continue
            }
            var message: [String: Any] = ["role": role]
            if role == "user", let images = item["images"] as? [String], !images.isEmpty {
                var parts: [[String: Any]] = []
                if !text.isEmpty { parts.append(["type": "text", "text": text]) }
                for image in images {
                    let value = image.hasPrefix("data:") ? image : "data:image/jpeg;base64,\(image)"
                    parts.append(["type": "image_url", "image_url": ["url": value]])
                }
                message["content"] = parts
            } else {
                message["content"] = text
            }
            output.append(message)
        }
        return output
    }

    /// The error message inside an OpenAI-style error body, if any.
    static func errorMessage(fromJSON json: [String: Any]) -> String? {
        if let error = json["error"] as? [String: Any] {
            if let message = error["message"] as? String, !message.isEmpty { return message }
            if let code = error["code"] as? String, !code.isEmpty { return code }
        }
        if let error = json["error"] as? String, !error.isEmpty { return error }
        if let message = json["message"] as? String, !message.isEmpty { return message }
        if let detail = json["detail"] as? String, !detail.isEmpty { return detail }
        return nil
    }

    static func error(status: Int, body: Data) -> NSError {
        var detail = ""
        if let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
            detail = errorMessage(fromJSON: json) ?? ""
        }
        if detail.isEmpty, let text = String(data: body, encoding: .utf8) {
            detail = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        }
        let head = L("The third-party service returned an error")
        let message = detail.isEmpty ? "\(head) (HTTP \(status))." : "\(head) (HTTP \(status)): \(detail)"
        return NSError(domain: "Satchel.ThirdParty", code: status, userInfo: [NSLocalizedDescriptionKey: message])
    }

    static func error(message: String) -> NSError {
        NSError(domain: "Satchel.ThirdParty", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    /// Extracts choices[0].delta.content from one streamed chunk.
    static func deltaContent(fromJSON json: [String: Any]) -> String? {
        guard let choices = json["choices"] as? [[String: Any]], let first = choices.first else { return nil }
        if let delta = first["delta"] as? [String: Any], let content = delta["content"] as? String { return content }
        if let message = first["message"] as? [String: Any], let content = message["content"] as? String { return content }
        if let text = first["text"] as? String { return text }
        return nil
    }

    /// Extracts choices[0].message.content from a non-streaming response.
    static func completionContent(fromJSON json: [String: Any]) -> String? {
        guard let choices = json["choices"] as? [[String: Any]], let first = choices.first else { return nil }
        if let message = first["message"] as? [String: Any], let content = message["content"] as? String { return content }
        if let text = first["text"] as? String { return text }
        return nil
    }

    /// The payload of an SSE "data:" line, or nil for comments, blank lines and other fields.
    static func ssePayload(from line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return nil }
        return String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
    }

    /// One non-streaming chat completion. Used by quick questions, web planning, titles and summaries.
    static func complete(url: URL, apiKey: String, model: String, messages: [[String: Any]], timeout: TimeInterval) async throws -> String {
        let body: [String: Any] = ["model": model, "messages": openAIMessages(from: messages), "stream": false]
        guard let request = request(url: url, apiKey: apiKey, body: body, timeout: timeout) else {
            throw error(message: L("The request could not be prepared."))
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard isSuccess(status: status) else { throw error(status: status, body: data) }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw error(message: L("The model returned an unexpected response."))
        }
        if let message = errorMessage(fromJSON: json) { throw error(message: message) }
        guard let content = completionContent(fromJSON: json) else {
            throw error(message: L("The model returned an unexpected response."))
        }
        return strippingThinking(content)
    }

    /// One non-streaming chat completion that may also return tool calls.
    /// Returns the service's `choices[0].message` dictionary: `content` (may be null) and
    /// `tool_calls` in the OpenAI shape, which the existing tool loop already knows how to read.
    static func completeWithTools(url: URL, apiKey: String, model: String, messages: [[String: Any]], tools: [[String: Any]], timeout: TimeInterval) async throws -> [String: Any] {
        var body: [String: Any] = ["model": model, "messages": openAIMessages(from: messages), "stream": false]
        if !tools.isEmpty { body["tools"] = tools }
        guard let request = request(url: url, apiKey: apiKey, body: body, timeout: timeout) else {
            throw error(message: L("The request could not be prepared."))
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard isSuccess(status: status) else {
            let bodyText = String(data: data, encoding: .utf8)?.lowercased() ?? ""
            if [400, 422].contains(status), bodyText.contains("tool") || bodyText.contains("function") {
                throw error(message: L("The third-party service rejected the tool definitions. The selected model may not support tools; turn Computer control off in Settings or choose a model that supports function calling."))
            }
            throw error(status: status, body: data)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw error(message: L("The model returned an unexpected response."))
        }
        if let message = errorMessage(fromJSON: json) { throw error(message: message) }
        guard let choices = json["choices"] as? [[String: Any]], let first = choices.first,
              let message = first["message"] as? [String: Any] else {
            throw error(message: L("The model returned an unexpected response."))
        }
        return message
    }
}
