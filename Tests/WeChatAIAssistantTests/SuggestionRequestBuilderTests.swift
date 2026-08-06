import XCTest
@testable import WeChatAIAssistant

final class SuggestionRequestBuilderTests: XCTestCase {
    private var scene: ChatScene {
        ChatScene(id: "t", title: "客户/甲方沟通", category: .work, styles: ["正式", "委婉", "简短干练"])
    }

    func testRequestUsesFlashModel() {
        let req = SuggestionRequestBuilder.build(scene: scene, imageDataURL: "data:image/png;base64,AAAA")
        XCTAssertEqual(req.model, "glm-4.6v-flash")
    }

    func testMessagesAreSystemThenUser() {
        let req = SuggestionRequestBuilder.build(scene: scene, imageDataURL: "data:image/png;base64,AAAA")
        XCTAssertEqual(req.messages.count, 2)
        XCTAssertEqual(req.messages[0].role, "system")
        XCTAssertEqual(req.messages[1].role, "user")
    }

    func testUserTextMentionsSceneTitleAndAllStyles() {
        let req = SuggestionRequestBuilder.build(scene: scene, imageDataURL: "data:image/png;base64,AAAA")
        let texts = req.messages[1].content.compactMap { part -> String? in
            if case let .text(t) = part { return t } else { return nil }
        }
        let joined = texts.joined()
        XCTAssertTrue(joined.contains("客户/甲方沟通"))
        for style in scene.styles {
            XCTAssertTrue(joined.contains(style), "user text should mention style \(style)")
        }
    }

    func testUserContentCarriesImageURL() {
        let url = "data:image/png;base64,AAAA"
        let req = SuggestionRequestBuilder.build(scene: scene, imageDataURL: url)
        let hasImage = req.messages[1].content.contains { part in
            if case let .imageURL(u) = part { return u == url } else { return false }
        }
        XCTAssertTrue(hasImage)
    }

    func testSystemPromptMentionsDelimiter() {
        XCTAssertTrue(SuggestionRequestBuilder.systemPrompt().contains(SuggestionParser.delimiter))
    }

    func testContentPartEncodesOpenAIShape() throws {
        let data = try JSONEncoder().encode(ContentPart.imageURL("data:xyz"))
        let json = String(data: data, encoding: .utf8)!
        XCTAssertTrue(json.contains("\"type\":\"image_url\""))
        XCTAssertTrue(json.contains("\"image_url\""))
        XCTAssertTrue(json.contains("data:xyz"))
    }
}
