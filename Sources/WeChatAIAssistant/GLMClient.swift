import Foundation

// Calls GLM's OpenAI-compatible chat-completions endpoint and returns the
// assistant message text. Errors are mapped to human-readable Chinese messages.
enum GLMClient {
    enum ClientError: Error, LocalizedError {
        case unauthorized
        case rateLimited(String)
        case http(Int, String)
        case transport(Error)
        case decodeFailed(Error)
        case emptyResponse

        var errorDescription: String? {
            switch self {
            case .unauthorized: return "API Key 无效"
            case let .rateLimited(body): return "请求过于频繁或额度已用尽：\(body)"
            case let .http(code, body): return "服务返回错误（HTTP \(code)）：\(body)"
            case let .transport(err): return "网络请求失败：\(err.localizedDescription)"
            case let .decodeFailed(err): return "无法解析模型响应：\(err.localizedDescription)"
            case .emptyResponse: return "模型没有返回可用建议，请重试"
            }
        }
    }

    private static let endpoint = URL(string: "https://open.bigmodel.cn/api/paas/v4/chat/completions")!

    // Trimmed, length-capped snippet of an error response body so the reason
    // GLM returns (rate limit vs quota exhausted, bad param, etc.) is visible.
    private static func bodySnippet(_ data: Data) -> String {
        let raw = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return String(raw.prefix(300))
    }

    private struct Response: Decodable {
        struct Choice: Decodable { let message: Message }
        struct Message: Decodable { let content: String }
        let choices: [Choice]
    }

    static func complete(_ request: ChatCompletionRequest, apiKey: String) async throws -> String {
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONEncoder().encode(request)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw ClientError.transport(error)
        }

        if let http = response as? HTTPURLResponse {
            switch http.statusCode {
            case 200..<300: break
            case 401:       throw ClientError.unauthorized
            case 429:       throw ClientError.rateLimited(bodySnippet(data))
            default:        throw ClientError.http(http.statusCode, bodySnippet(data))
            }
        }

        let decoded: Response
        do {
            decoded = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw ClientError.decodeFailed(error)
        }

        guard
            let text = decoded.choices.first?.message.content,
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw ClientError.emptyResponse
        }
        return text
    }
}
