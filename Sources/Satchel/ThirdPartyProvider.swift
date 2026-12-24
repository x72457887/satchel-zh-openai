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

    /// Converts the app's internal Ollama-style message dictionaries into OpenAI Chat Completions messages.
    /// Images are sent as standard image_url content parts with a data URL.
    static func openAIMessages(from messages: [[String: Any]]) -> [[String: Any]] {
        messages.map { item in
            let role = (item["role"] as? String) ?? "user"
            let text = (item["content"] as? String) ?? ""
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
            return message
        }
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
}
