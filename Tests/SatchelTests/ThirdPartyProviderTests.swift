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

    func testStreamParsing() throws {
        let payload = try XCTUnwrap(ThirdPartyProvider.ssePayload(from: "data: {\"choices\":[{\"delta\":{\"content\":\"Hel\"}}]}"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any])
        XCTAssertEqual(ThirdPartyProvider.deltaContent(fromJSON: json), "Hel")
        XCTAssertNil(ThirdPartyProvider.ssePayload(from: ": keep-alive"))
        XCTAssertNil(ThirdPartyProvider.deltaContent(fromJSON: ["choices": [["delta": ["reasoning_content": "hm"]]]]))
        XCTAssertEqual(ThirdPartyProvider.completionContent(fromJSON: ["choices": [["message": ["content": "Done"]]]]), "Done")
    }
}
