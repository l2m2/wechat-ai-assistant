import CoreGraphics
import Foundation
#if canImport(AppKit)
import AppKit
#endif

// OpenAI-compatible chat-completion request types (GLM speaks this dialect).
struct ChatCompletionRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double
}

struct ChatMessage: Encodable {
    let role: String
    let content: [ContentPart]
}

// A content part is either text or an image reference. Custom encoding matches
// the OpenAI multimodal shape that GLM's compatible endpoint expects.
enum ContentPart: Encodable {
    case text(String)
    case imageURL(String)

    private enum CodingKeys: String, CodingKey { case type, text, image_url }
    private struct ImageURL: Encodable { let url: String }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .text(t):
            try c.encode("text", forKey: .type)
            try c.encode(t, forKey: .text)
        case let .imageURL(u):
            try c.encode("image_url", forKey: .type)
            try c.encode(ImageURL(url: u), forKey: .image_url)
        }
    }
}

enum SuggestionRequestBuilder {
    static let model = "glm-4.6v-flash"

    static func systemPrompt() -> String {
        """
        你是帮用户想微信回复的助手。用户会给你一张微信聊天截图和几种语气。
        规则：
        - 只针对截图里聊天对方发来的最近消息作答，不要回复用户自己发的内容。
        - 每种语气各给出一条回复，语气顺序与用户给定的一致。
        - 用中文，口语化、自然、每条一句话，不要解释、不要加编号。
        - 各条之间只用 \(SuggestionParser.delimiter) 分隔，不要有其它分隔符或多余文字。
        """
    }

    static func build(scene: ChatScene, imageDataURL: String) -> ChatCompletionRequest {
        let stylesLine = scene.styles.joined(separator: "、")
        let userText =
            "场景：\(scene.title)。请按这几种语气各给一条回复：\(stylesLine)。"
        let user = ChatMessage(role: "user", content: [
            .text(userText),
            .imageURL(imageDataURL),
        ])
        let system = ChatMessage(role: "system", content: [.text(systemPrompt())])
        return ChatCompletionRequest(model: model, messages: [system, user], temperature: 0.8)
    }

    // Encode a CGImage as a PNG data URL for the image_url content part.
    static func imageDataURL(from image: CGImage) -> String? {
        #if canImport(AppKit)
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            return nil
        }
        return "data:image/png;base64,\(png.base64EncodedString())"
        #else
        return nil
        #endif
    }
}
