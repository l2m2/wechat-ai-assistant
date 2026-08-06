# GLM 多模态接入 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把 `SuggestionView` 里的假建议换成真实的 GLM-4.6V-Flash 多模态调用——归一化聊天截图 + 场景提示词 → 3 条中文回复建议。

**Architecture:** 新增四个单元：`SuggestionParser`（纯逻辑，切分响应）、`SuggestionRequestBuilder`（纯逻辑，拼 OpenAI 兼容请求体 + 图片编码）、`KeychainStore`（钥匙串存取 key）、`GLMClient`（网络）。`SuggestionView` 把它们与已有截图管线串起来，并新增一个只填 key 的设置面板。请求为阻塞式，每个 style 出一条建议。

**Tech Stack:** Swift 5.9 / SwiftPM、SwiftUI + AppKit、URLSession、Security.framework、ScreenCaptureKit（已有）。

## Global Constraints

- 平台：macOS 14+（`.macOS(.v14)`）；swift-tools-version 5.9。
- 代码注释用英文；对话与提交 subject 用中文。
- Conventional Commits：type/scope 小写英文，subject 中文 ≤72 字符；commit footer 固定加 `Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`。
- 纯逻辑用 `swift test` 验证；涉及钥匙串/真实网络/GUI 的部分由用户跑打包 `.app` 手工验证。
- **不写**会真实联网或产生费用的自动化测试。
- 模型名、baseURL、提示词**写死在代码常量**，不做 UI 可配置。
- key 只存 macOS 钥匙串，不落明文文件、不进 git。
- GLM 兼容端点：`https://open.bigmodel.cn/api/paas/v4/chat/completions`；模型常量 `glm-4v-flash`（免费 flash 视觉模型；实现前用户确认 BigModel 文档当前的确切模型 id，如为 `glm-4.6v-flash` 则改此常量）。

---

## File Structure

- Create `Sources/WeChatAIAssistant/SuggestionParser.swift` — 把模型返回文本切成 `[String]`。
- Create `Sources/WeChatAIAssistant/SuggestionRequestBuilder.swift` — OpenAI 兼容请求体类型 + 按场景拼消息 + CGImage→data URL 编码。
- Create `Sources/WeChatAIAssistant/KeychainStore.swift` — 读/写/删钥匙串里的 GLM key。
- Create `Sources/WeChatAIAssistant/GLMClient.swift` — POST 请求、解析响应、抛可读错误。
- Create `Sources/WeChatAIAssistant/SettingsView.swift` — 只填 key 的设置面板。
- Modify `Sources/WeChatAIAssistant/SuggestionView.swift` — `generateFake` → `generateReal`，接入设置入口与错误提示。
- Create `Tests/WeChatAIAssistantTests/SuggestionParserTests.swift`。
- Create `Tests/WeChatAIAssistantTests/SuggestionRequestBuilderTests.swift`。

---

## Task 1: SuggestionParser（纯逻辑）

**Files:**
- Create: `Sources/WeChatAIAssistant/SuggestionParser.swift`
- Test: `Tests/WeChatAIAssistantTests/SuggestionParserTests.swift`

**Interfaces:**
- Consumes: 无。
- Produces:
  - `enum SuggestionParser`
  - `static let delimiter = "|||"`
  - `static func parse(_ text: String) -> [String]` — 按 `delimiter` 切分，逐条 trim 首尾空白/换行，丢弃空串；同时剥掉每条开头可能出现的序号前缀（如 `1. ` / `1、`）。

- [ ] **Step 1: 写失败测试**

```swift
import XCTest
@testable import WeChatAIAssistant

final class SuggestionParserTests: XCTestCase {
    func testSplitsOnDelimiter() {
        let out = SuggestionParser.parse("你好呀|||最近怎么样|||改天约饭")
        XCTAssertEqual(out, ["你好呀", "最近怎么样", "改天约饭"])
    }

    func testTrimsAndDropsEmpty() {
        let out = SuggestionParser.parse("  你好呀 ||| ||| 改天约饭\n")
        XCTAssertEqual(out, ["你好呀", "改天约饭"])
    }

    func testStripsLeadingNumbering() {
        let out = SuggestionParser.parse("1. 你好呀|||2、改天约饭")
        XCTAssertEqual(out, ["你好呀", "改天约饭"])
    }

    func testEmptyInputYieldsEmpty() {
        XCTAssertEqual(SuggestionParser.parse("   "), [])
    }
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `swift test --filter SuggestionParserTests`
Expected: 编译失败 / `SuggestionParser` 未定义。

- [ ] **Step 3: 最小实现**

```swift
import Foundation

// Parse the model's raw reply text into individual suggestions.
// The prompt asks the model to separate suggestions with `delimiter`.
enum SuggestionParser {
    static let delimiter = "|||"

    static func parse(_ text: String) -> [String] {
        text.components(separatedBy: delimiter)
            .map { stripLeadingNumber($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.isEmpty }
    }

    // Remove a leading "1. " / "1、" style ordinal the model may add despite instructions.
    private static func stripLeadingNumber(_ s: String) -> String {
        guard let range = s.range(of: #"^\s*\d+\s*[.、)]\s*"#, options: .regularExpression) else { return s }
        return String(s[range.upperBound...])
    }
}
```

- [ ] **Step 4: 跑测试确认通过**

Run: `swift test --filter SuggestionParserTests`
Expected: PASS（4 个）。

- [ ] **Step 5: 提交**

```bash
git add Sources/WeChatAIAssistant/SuggestionParser.swift Tests/WeChatAIAssistantTests/SuggestionParserTests.swift
git commit -m "feat(llm): 新增建议解析器按分隔符切分模型输出

模型按 ||| 分隔各条建议，解析器负责切分、去空白、
剥掉可能残留的序号前缀，得到干净的 [String]。

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 2: SuggestionRequestBuilder（纯逻辑 + 图片编码）

**Files:**
- Create: `Sources/WeChatAIAssistant/SuggestionRequestBuilder.swift`
- Test: `Tests/WeChatAIAssistantTests/SuggestionRequestBuilderTests.swift`

**Interfaces:**
- Consumes: `ChatScene`（`id/title/category/styles`）、`SuggestionParser.delimiter`。
- Produces（供 Task 4 GLMClient 使用）：
  - `struct ChatCompletionRequest: Encodable { let model: String; let messages: [ChatMessage]; let temperature: Double }`
  - `struct ChatMessage: Encodable { let role: String; let content: [ContentPart] }`
  - `enum ContentPart: Encodable { case text(String); case imageURL(String) }` — 自定义编码为 `{"type":"text","text":...}` 与 `{"type":"image_url","image_url":{"url":...}}`
  - `enum SuggestionRequestBuilder`
  - `static let model = "glm-4v-flash"`
  - `static func systemPrompt() -> String`
  - `static func build(scene: ChatScene, imageDataURL: String) -> ChatCompletionRequest`
  - `static func imageDataURL(from image: CGImage) -> String?` — CGImage → PNG → `data:image/png;base64,...`

- [ ] **Step 1: 写失败测试**

```swift
import XCTest
@testable import WeChatAIAssistant

final class SuggestionRequestBuilderTests: XCTestCase {
    private var scene: ChatScene {
        ChatScene(id: "t", title: "客户/甲方沟通", category: .work, styles: ["正式", "委婉", "简短干练"])
    }

    func testRequestUsesFlashModel() {
        let req = SuggestionRequestBuilder.build(scene: scene, imageDataURL: "data:image/png;base64,AAAA")
        XCTAssertEqual(req.model, "glm-4v-flash")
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
```

- [ ] **Step 2: 跑测试确认失败**

Run: `swift test --filter SuggestionRequestBuilderTests`
Expected: 编译失败 / 类型未定义。

- [ ] **Step 3: 最小实现**

```swift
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
    static let model = "glm-4v-flash"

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
```

- [ ] **Step 4: 跑测试确认通过**

Run: `swift test --filter SuggestionRequestBuilderTests`
Expected: PASS（6 个）。

- [ ] **Step 5: 提交**

```bash
git add Sources/WeChatAIAssistant/SuggestionRequestBuilder.swift Tests/WeChatAIAssistantTests/SuggestionRequestBuilderTests.swift
git commit -m "feat(llm): 新增请求构造器拼场景提示词与图片

定义 OpenAI 兼容请求类型，按选中场景拼 system/user 提示词
（每个 style 一条、用 ||| 分隔），并把 CGImage 编码为
base64 data URL 放进 image_url 内容块。

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 3: KeychainStore（钥匙串，手工验证）

**Files:**
- Create: `Sources/WeChatAIAssistant/KeychainStore.swift`

**Interfaces:**
- Consumes: 无。
- Produces（供 Task 5、Task 4 调用侧使用）：
  - `enum KeychainStore`
  - `static func save(_ key: String) throws`
  - `static func read() -> String?`
  - `static func delete() throws`
  - `enum KeychainError: Error { case unexpectedStatus(OSStatus) }`

- [ ] **Step 1: 实现**

```swift
import Foundation
import Security

// Stores the GLM API key in the macOS login keychain.
// Why keychain: the key can be abused to bill the user's account, so it must
// not land in a plaintext file or git. Service/account are fixed constants.
enum KeychainStore {
    enum KeychainError: Error { case unexpectedStatus(OSStatus) }

    private static let service = "com.l2m2.wechat-ai-assistant"
    private static let account = "glm-api-key"

    static func save(_ key: String) throws {
        try delete()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(key.utf8),
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
    }

    static func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
```

- [ ] **Step 2: 编译**

Run: `swift build`
Expected: Build complete。

- [ ] **Step 3: 提交**

```bash
git add Sources/WeChatAIAssistant/KeychainStore.swift
git commit -m "feat(llm): 新增钥匙串存取 GLM API Key

key 可盗刷账号，改存 macOS 钥匙串而非明文文件；
提供 save/read/delete，service/account 固定常量。

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

> 钥匙串真实存取在 Task 6 随 `.app` 一起手工验证。

---

## Task 4: GLMClient（网络，手工验证）

**Files:**
- Create: `Sources/WeChatAIAssistant/GLMClient.swift`

**Interfaces:**
- Consumes: `ChatCompletionRequest`（Task 2）。
- Produces（供 Task 5）：
  - `enum GLMClient`
  - `static func complete(_ request: ChatCompletionRequest, apiKey: String) async throws -> String` — 返回助手文本内容
  - `enum ClientError: Error, LocalizedError { case unauthorized, rateLimited, http(Int), transport(Error), emptyResponse }`，`errorDescription` 为中文

- [ ] **Step 1: 实现**

```swift
import Foundation

// Calls GLM's OpenAI-compatible chat-completions endpoint and returns the
// assistant message text. Errors are mapped to human-readable Chinese messages.
enum GLMClient {
    enum ClientError: Error, LocalizedError {
        case unauthorized
        case rateLimited
        case http(Int)
        case transport(Error)
        case emptyResponse

        var errorDescription: String? {
            switch self {
            case .unauthorized: return "API Key 无效"
            case .rateLimited:  return "请求过于频繁或额度已用尽"
            case let .http(code): return "服务返回错误（HTTP \(code)）"
            case let .transport(err): return "网络请求失败：\(err.localizedDescription)"
            case .emptyResponse: return "模型没有返回可用建议，请重试"
            }
        }
    }

    private static let endpoint = URL(string: "https://open.bigmodel.cn/api/paas/v4/chat/completions")!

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
            case 429:       throw ClientError.rateLimited
            default:        throw ClientError.http(http.statusCode)
            }
        }

        guard
            let decoded = try? JSONDecoder().decode(Response.self, from: data),
            let text = decoded.choices.first?.message.content,
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw ClientError.emptyResponse
        }
        return text
    }
}
```

- [ ] **Step 2: 编译**

Run: `swift build`
Expected: Build complete。

- [ ] **Step 3: 提交**

```bash
git add Sources/WeChatAIAssistant/GLMClient.swift
git commit -m "feat(llm): 新增 GLM 兼容端点客户端

POST 到 BigModel 兼容端点、带 Bearer key，解析 choices 文本；
401/429/其它 HTTP/网络/空响应各映射成可读中文错误。

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

> 真实网络调用在 Task 6 随 `.app` 一起手工验证。

---

## Task 5: 设置面板 + SuggestionView 接真实生成（GUI，手工验证）

**Files:**
- Create: `Sources/WeChatAIAssistant/SettingsView.swift`
- Modify: `Sources/WeChatAIAssistant/SuggestionView.swift`

**Interfaces:**
- Consumes: `KeychainStore`、`WeChatLocator`、`WindowCapturer`、`ImageNormalizer`、`SuggestionRequestBuilder`、`GLMClient`、`SuggestionParser`。
- Produces: 无（终端 UI）。

- [ ] **Step 1: 写设置面板**

`SettingsView.swift`：一个 `SecureField` 输入 key + 保存 + 清除；保存写钥匙串。

```swift
import SwiftUI

// Minimal settings: just the GLM API key. Stored in the keychain on save.
struct SettingsView: View {
    @State private var keyInput: String = KeychainStore.read() ?? ""
    @State private var status: String = ""
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("设置").font(.title3).bold()
            Text("GLM API Key").font(.subheadline).foregroundStyle(.secondary)
            SecureField("粘贴你的 GLM API Key", text: $keyInput)
                .textFieldStyle(.roundedBorder)
            if !status.isEmpty {
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("保存") {
                    do { try KeychainStore.save(keyInput); status = "已保存" }
                    catch { status = "保存失败：\(error.localizedDescription)" }
                }
                Button("清除") {
                    do { try KeychainStore.delete(); keyInput = ""; status = "已清除" }
                    catch { status = "清除失败：\(error.localizedDescription)" }
                }
                Spacer()
                Button("完成") { onClose() }
            }
        }
        .padding()
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
    }
}
```

- [ ] **Step 2: 改 SuggestionView——加设置入口与状态**

在 `SuggestionView` 顶部标题行右侧加一个齿轮按钮，`@State private var showSettings = false` 控制 `.sheet`；退出按钮那行左侧加设置入口亦可。示意（在标题 `Text("微信 AI 回复助手")` 那行改为 HStack）：

```swift
HStack {
    Text("微信 AI 回复助手").font(.title3).bold()
    Spacer()
    Button { showSettings = true } label: {
        Image(systemName: "gearshape")
    }
    .buttonStyle(.plain)
}
```

并在 `body` 尾部（`.fixedSize` 之前）挂上：

```swift
.sheet(isPresented: $showSettings) {
    SettingsView(onClose: { showSettings = false })
}
```

新增状态：`@State private var isGenerating = false`。

- [ ] **Step 3: 用 generateReal 替换 generateFake**

把 `Button("生成回复建议") { generateFake() }` 改为调用 `generateReal()`，并在生成中禁用按钮显示进度：

```swift
Button {
    generateReal()
} label: {
    if isGenerating { ProgressView().controlSize(.small) } else { Text("生成回复建议") }
}
.disabled(isGenerating)
```

替换 `generateFake()`（连同它调用的 `captureChatPane()`）为：

```swift
// Real pipeline: check key -> locate WeChat -> screenshot -> normalize ->
// build request -> call GLM -> parse -> show. No fake data anymore.
private func generateReal() {
    guard let apiKey = KeychainStore.read(), !apiKey.isEmpty else {
        captureStatus = "请先在设置里填写 GLM API Key"
        showSettings = true
        return
    }
    guard let win = WeChatLocator.mainWindow() else {
        captureStatus = "未找到微信窗口（微信在运行吗？）"
        return
    }
    let scene = selectedScene
    isGenerating = true
    captureStatus = "生成中…"
    copiedIndex = nil
    Task {
        do {
            let raw = try await WindowCapturer.capture(windowID: win.id)
            let normalized = ImageNormalizer.normalize(raw, targetLongEdge: 1100) ?? raw
            guard let dataURL = SuggestionRequestBuilder.imageDataURL(from: normalized) else {
                await finish(status: "截图编码失败")
                return
            }
            let request = SuggestionRequestBuilder.build(scene: scene, imageDataURL: dataURL)
            let text = try await GLMClient.complete(request, apiKey: apiKey)
            let parsed = SuggestionParser.parse(text)
            await MainActor.run {
                if parsed.isEmpty {
                    captureStatus = "模型没有返回可用建议，请重试"
                } else {
                    suggestions = parsed
                    captureStatus = ""
                }
                isGenerating = false
            }
        } catch {
            await finish(status: "生成失败：\(error.localizedDescription)")
        }
    }
}

@MainActor
private func finish(status: String) {
    captureStatus = status
    isGenerating = false
}
```

> 说明：`error.localizedDescription` 对 `GLMClient.ClientError` 会显示我们定义的中文 `errorDescription`。删除旧的 `generateFake()` 与 `captureChatPane()`，保留 `selectedScene`、`suggestions`、`copiedIndex`、`captureStatus` 等已有状态与建议列表 UI（点选复制不变）。

- [ ] **Step 4: 编译**

Run: `swift build`
Expected: Build complete。

- [ ] **Step 5: 提交**

```bash
git add Sources/WeChatAIAssistant/SettingsView.swift Sources/WeChatAIAssistant/SuggestionView.swift
git commit -m "feat(llm): 接入真实生成并新增填 key 设置面板

生成按钮改走真实链路：校验 key→截图→归一化→调 GLM→解析→展示，
生成中显示进度并禁用按钮；未填 key 引导打开设置。
新增 SettingsView：SecureField 录入 key 存钥匙串。

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 6: 整体手工验证 + 重新打包

**Files:** 无代码改动（除非验证暴露 bug）。

- [ ] **Step 1: 全量构建与单测**

Run: `swift build && swift test`
Expected: Build complete；纯逻辑测试全绿。

- [ ] **Step 2: 确认模型 id**

打开 BigModel 文档，确认免费 flash 视觉模型的确切 id。若不是 `glm-4v-flash`，改 `SuggestionRequestBuilder.model` 常量后重跑 Step 1。

- [ ] **Step 3: 重新打包**

Run: `./Scripts/build-app.sh`
Expected: `done: .../WeChatAIAssistant.app`。

- [ ] **Step 4: 用户手工验证（由用户执行并反馈）**

1. `open ./WeChatAIAssistant.app`，菜单栏点开面板。
2. 点齿轮 → 填入 GLM key → 保存 → 完成。
3. 打开一个真实微信聊天窗口，选场景，点「生成回复建议」。
4. 预期：转圈后出 3 条符合该场景语气的中文建议；点某条复制成功。
5. 反向验证错误路径：清除 key 后再点生成 → 应提示"请先在设置里填写 GLM API Key"并弹设置。

- [ ] **Step 5: 若验证通过，无额外提交**（代码已在前序任务提交）。验证暴露的 bug 就地修复并按 Conventional Commits 提交。

---

## Self-Review

- **Spec coverage:** 选型/写死常量（Global Constraints + Task 2/4 常量）✅；钥匙串 key（Task 3、Task 5 设置面板）✅；四单元划分（Task 1–4）✅；数据流串联（Task 5 `generateReal`）✅；每个 style 一条 + 分隔符提示词（Task 2 `systemPrompt`/`build`，Task 1 解析）✅；阻塞式 + 进度（Task 5）✅；错误处理表（Task 4 `ClientError` + Task 5 各分支）✅；测试策略——纯逻辑单测（Task 1/2）、手工验证（Task 3/4/6）、不写联网测试 ✅；不在本期范围（无流式、无 UI 可配置、无多厂商代码）✅。
- **Placeholder scan:** 无 TODO/TBD；模型 id 常量给了具体值并在 Task 6 Step 2 明确核对动作。
- **Type consistency:** `ChatCompletionRequest`/`ChatMessage`/`ContentPart`/`SuggestionRequestBuilder.build`/`GLMClient.complete`/`SuggestionParser.parse`/`KeychainStore.{save,read,delete}` 在定义与调用处签名一致。
