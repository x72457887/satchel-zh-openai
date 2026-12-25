import XCTest
@testable import Satchel

final class ThirdPartyProviderTests: XCTestCase {
    func testChatCompletionsURLNormalisesBaseURL() {
        XCTAssertEqual(ThirdPartyProvider.chatCompletionsURL(base: "https://api.deepseek.com/v1")?.absoluteString,
                       "https://api.deepseek.com/v1/chat/completions")
        XCTAssertEqual(ThirdPartyProvider.chatCompletionsURL(base: "https://api.deepseek.com/v1/")?.absoluteString,
                       "https://api.deepseek.com/v1/chat/completions")
        XCTAssertEqual(ThirdPartyProvider.chatCompletionsURL(base: " https://api.openai.com/v1/chat/completions ")?.absoluteString,
                       "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(ThirdPartyProvider.chatCompletionsURL(base: "https://example.com/openai/v1?api-version=2024")?.absoluteString,
                       "https://example.com/openai/v1/chat/completions?api-version=2024")
        XCTAssertEqual(ThirdPartyProvider.chatCompletionsURL(base: "https://example.com/v1/chat/completions/?api-version=2024")?.absoluteString,
                       "https://example.com/v1/chat/completions?api-version=2024")
        XCTAssertEqual(ThirdPartyProvider.chatCompletionsURL(base: "https://example.com")?.absoluteString,
                       "https://example.com/chat/completions")
        XCTAssertNil(ThirdPartyProvider.chatCompletionsURL(base: ""))
        XCTAssertNil(ThirdPartyProvider.chatCompletionsURL(base: "not a url"))
        XCTAssertNil(ThirdPartyProvider.chatCompletionsURL(base: "ftp://example.com/v1"))
    }

    func testSuccessStatusAcceptsAny2xx() {
        XCTAssertTrue(ThirdPartyProvider.isSuccess(status: 200))
        XCTAssertTrue(ThirdPartyProvider.isSuccess(status: 201))
        XCTAssertTrue(ThirdPartyProvider.isSuccess(status: 204))
        XCTAssertFalse(ThirdPartyProvider.isSuccess(status: 199))
        XCTAssertFalse(ThirdPartyProvider.isSuccess(status: 301))
        XCTAssertFalse(ThirdPartyProvider.isSuccess(status: 400))
        XCTAssertFalse(ThirdPartyProvider.isSuccess(status: 500))
    }

    func testThinkingBlocksAreStripped() {
        let open = "<" + "think" + ">"
        let close = "<" + "/" + "think" + ">"
        let reply = "Before " + open + "hidden reasoning" + close + " after"
        XCTAssertEqual(ThirdPartyProvider.strippingThinking(reply), "Before  after")
        XCTAssertEqual(ThirdPartyProvider.strippingThinking("Plain answer"), "Plain answer")
    }

    func testOpenAIMessagesKeepRolesAndConvertImages() {
        let messages: [[String: Any]] = [
            ["role": "system", "content": "Be brief."],
            ["role": "user", "content": "What is this?", "images": ["AAAA"]]
        ]
        let converted = ThirdPartyProvider.openAIMessages(from: messages)
        XCTAssertEqual(converted.count, 2)
        XCTAssertEqual(converted[0]["role"] as? String, "system")
        XCTAssertEqual(converted[0]["content"] as? String, "Be brief.")
        let parts = converted[1]["content"] as? [[String: Any]]
        XCTAssertEqual(parts?.count, 2)
        XCTAssertEqual(parts?[0]["type"] as? String, "text")
        let image = parts?[1]["image_url"] as? [String: String]
        XCTAssertEqual(image?["url"], "data:image/jpeg;base64,AAAA")
    }

    func testErrorParsing() {
        let json: [String: Any] = ["error": ["message": "Invalid API key", "type": "auth"]]
        XCTAssertEqual(ThirdPartyProvider.errorMessage(fromJSON: json), "Invalid API key")
        XCTAssertEqual(ThirdPartyProvider.errorMessage(fromJSON: ["error": "Quota exceeded"]), "Quota exceeded")
        let nse = ThirdPartyProvider.error(status: 401, body: Data("{\"error\":{\"message\":\"Invalid API key\"}}".utf8))
        XCTAssertTrue(nse.localizedDescription.contains("401"))
        XCTAssertTrue(nse.localizedDescription.contains("Invalid API key"))
    }

    func testAllowedToolsKeepsOnlyConnectorWhitelist() {
        let schemas: [[String: Any]] = [
            ["type": "function", "function": ["name": "run_command"]],
            ["type": "function", "function": ["name": "reminders_list"]],
            ["type": "function", "function": ["name": "notes_add"]],
            ["type": "function", "function": ["name": "vault_add"]],
            ["type": "function", "function": ["name": "applescript"]],
            ["type": "function", "function": ["name": "mail_read"]],
            ["type": "function", "function": ["name": "write_file"]]
        ]
        let names = ThirdPartyProvider.allowedTools(from: schemas).compactMap {
            ($0["function"] as? [String: Any])?["name"] as? String
        }
        XCTAssertEqual(names, ["reminders_list", "notes_add", "vault_add"])
    }

    func testOpenAIMessagesPairsToolCallsAndResults() throws {
        let messages: [[String: Any]] = [
            ["role": "user", "content": "Add a reminder"],
            ["role": "assistant", "content": "", "tool_calls": [["function": ["name": "reminders_add", "arguments": ["title": "Buy milk"]]]]],
            ["role": "tool", "tool_name": "reminders_add", "content": "Added."],
            ["role": "assistant", "tool_calls": [["id": "abc123", "function": ["name": "notes_read", "arguments": "{\"title\":\"Ideas\"}"]]]],
            ["role": "tool", "tool_name": "notes_read", "content": "Note body"]
        ]
        let converted = ThirdPartyProvider.openAIMessages(from: messages)
        XCTAssertEqual(converted.count, 5)
        let calls = try XCTUnwrap(converted[1]["tool_calls"] as? [[String: Any]])
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls[0]["id"] as? String, "call_1")
        XCTAssertEqual(calls[0]["type"] as? String, "function")
        let function = try XCTUnwrap(calls[0]["function"] as? [String: Any])
        XCTAssertEqual(function["name"] as? String, "reminders_add")
        let arguments = try XCTUnwrap(function["arguments"] as? String)
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(arguments.utf8)) as? [String: Any])
        XCTAssertEqual(parsed["title"] as? String, "Buy milk")
        XCTAssertEqual(converted[1]["content"] as? String, "")
        XCTAssertEqual(converted[2]["role"] as? String, "tool")
        XCTAssertEqual(converted[2]["tool_call_id"] as? String, "call_1")
        XCTAssertEqual(converted[2]["content"] as? String, "Added.")
        let second = try XCTUnwrap(converted[3]["tool_calls"] as? [[String: Any]])
        XCTAssertEqual(second.first?["id"] as? String, "abc123")
        XCTAssertEqual(converted[3]["content"] as? String, "")
        XCTAssertEqual(converted[4]["tool_call_id"] as? String, "abc123")
    }

    func testStreamParsing() throws {
        let payload = try XCTUnwrap(ThirdPartyProvider.ssePayload(from: "data: {\"choices\":[{\"delta\":{\"content\":\"Hel\"}}]}"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any])
        XCTAssertEqual(ThirdPartyProvider.deltaContent(fromJSON: json), "Hel")
        XCTAssertNil(ThirdPartyProvider.ssePayload(from: ": keep-alive"))
        XCTAssertNil(ThirdPartyProvider.deltaContent(fromJSON: ["choices": [["delta": ["reasoning_content": "hm"]]]]))
        XCTAssertEqual(ThirdPartyProvider.completionContent(fromJSON: ["choices": [["message": ["content": "Done"]]]]), "Done")
    }
}
