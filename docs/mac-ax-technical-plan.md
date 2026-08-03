# Mac 微信AI回复助手 —— 方案二技术方案(Accessibility API)

## 整体架构

```
微信窗口(WeChat.app)
      ↓ AXUIElement 读取
[读取模块] 抓取当前聊天记录文本
      ↓
[解析模块] 按发言人切分上下文
      ↓
[LLM模块] 调用大模型API生成回复建议
      ↓
[展示模块] 菜单栏悬浮窗展示建议
      ↓ 用户点选
[写入模块] AXUIElement 写入微信输入框
      ↓ 用户手动确认发送
```

技术栈：Swift + AppKit（菜单栏 App）+ Accessibility API + 任意 LLM HTTP API。

---

## 第一步：探查微信的无障碍树结构（必须先做，决定方案能不能成立）

在写代码之前，先确认微信的聊天气泡和输入框是否能被 Accessibility API 读到。

1. 打开「系统设置 → 隐私与安全性 → 辅助功能」，把「Xcode」（或你写的 App）加入并授权。
2. 打开 Xcode → Open Developer Tool → **Accessibility Inspector**。
3. 打开微信，进入一个聊天窗口。
4. 用 Accessibility Inspector 的取色器点选聊天气泡文字、输入框，查看它们的：
   - `role`（如 `AXStaticText`、`AXTextArea`）
   - `value`（是否能读到文本内容）
   - 层级路径（从窗口 `AXWindow` 到具体控件要经过几层 `AXGroup`/`AXScrollArea`）

**这一步的产出**：一份"微信窗口 UI 层级地图"，后面代码里遍历 AX 树时按这个路径走。如果发现聊天气泡内容读不出来（比如微信用自绘的 Canvas 渲染消息导致没有语义化文本节点），方案二就走不通，需要退回方案一（剪贴板）。根据社区经验，Mac 微信客户端的输入框（`AXTextArea`）通常可读写，但历史消息气泡的可读性因版本而异，务必先用 Inspector 实测你当前安装的版本。

---

## 第二步：核心代码框架

### 2.1 获取微信窗口的 AXUIElement

```swift
import AppKit
import ApplicationServices

func getWeChatAXElement() -> AXUIElement? {
    let apps = NSWorkspace.shared.runningApplications
    guard let wechatApp = apps.first(where: { $0.bundleIdentifier == "com.tencent.xinWeChat" }) else {
        print("微信未运行")
        return nil
    }
    return AXUIElementCreateApplication(wechatApp.processIdentifier)
}
```

### 2.2 遍历 AX 树，读取聊天内容

```swift
func getAttribute(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
    var value: AnyObject?
    let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    return result == .success ? value : nil
}

func getChildren(_ element: AXUIElement) -> [AXUIElement] {
    guard let children = getAttribute(element, kAXChildrenAttribute) as? [AXUIElement] else {
        return []
    }
    return children
}

// 递归遍历，收集所有 AXStaticText 的 value
// 注意：实际路径需要根据第一步 Inspector 探查到的层级来精确定位，
// 这里是示意性的深度优先遍历，避免抓到无关UI文字（如菜单栏、侧边栏联系人列表）
func collectChatText(_ element: AXUIElement, depth: Int = 0, maxDepth: Int = 15) -> [String] {
    guard depth < maxDepth else { return [] }
    var texts: [String] = []

    if let role = getAttribute(element, kAXRoleAttribute) as? String,
       role == "AXStaticText",
       let value = getAttribute(element, kAXValueAttribute) as? String,
       !value.isEmpty {
        texts.append(value)
    }

    for child in getChildren(element) {
        texts.append(contentsOf: collectChatText(child, depth: depth + 1, maxDepth: maxDepth))
    }
    return texts
}
```

**关键难点**：光遍历所有 `AXStaticText` 会把联系人列表、菜单栏这些无关文字也抓进来。实际使用时需要：
1. 先定位到"当前聊天窗口"这个具体的 `AXGroup`/`AXScrollArea` 节点（第一步 Inspector 探查出的路径）
2. 只在这个子树里遍历，避免抓取无关内容
3. 区分"我发的"和"对方发的"——通常靠气泡在窗口里的左右位置（`AXPosition` 属性的 x 坐标）来判断，微信没有语义化的"说话人"标签

### 2.3 写入微信输入框

```swift
func setWeChatInputText(_ text: String, inputBox: AXUIElement) {
    let result = AXUIElementSetAttributeValue(
        inputBox,
        kAXValueAttribute as CFString,
        text as CFTypeRef
    )
    if result != .success {
        print("写入失败，可能是输入框不支持直接 setValue，需要改用模拟按键方式")
    }
}
```

如果 `AXUIElementSetAttributeValue` 对输入框不生效（有些自绘文本框不支持直接赋值），退路是用 `CGEvent` 模拟键盘输入，逐字符打字或者用剪贴板+模拟 Cmd+V：

```swift
func pasteViaClipboard(_ text: String) {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)

    // 模拟 Cmd+V
    let source = CGEventSource(stateID: .hidSystemState)
    let vDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
    vDown?.flags = .maskCommand
    let vUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
    vUp?.flags = .maskCommand
    vDown?.post(tap: .cghidEventTap)
    vUp?.post(tap: .cghidEventTap)
}
```

这个方式更稳，等于用系统级"粘贴"代替直接写 AX 属性，兼容性更好。

### 2.4 菜单栏悬浮窗（最简版）

用 `NSStatusItem` 做一个菜单栏图标，点击弹出一个 `NSPopover`，里面用 SwiftUI 写建议列表：

```swift
class StatusBarController {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.title = "💬"
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.target = self

        popover = NSPopover()
        popover.contentSize = NSSize(width: 320, height: 400)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: SuggestionListView())
    }

    @objc func togglePopover() {
        if let button = statusItem.button {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
}
```

### 2.5 调用 LLM 生成建议（按场景取模板）

回复风格由**用户选中的场景**决定。用一张「场景 → 风格维度」映射表，
`generateSuggestions` 增加一个 `scene` 入参，据此拼出对应的 prompt。
场景清单与风格维度见 `README.md`「预设场景」一节。

```swift
struct Scene {
    let key: String        // 如 "work.client"
    let title: String      // 如 "客户/甲方沟通"
    let styles: [String]   // 如 ["正式", "委婉", "简短干练"]
}

// 初版硬编码 9 个场景 + 一个「通用」兜底，实际清单见 README
let scenes: [Scene] = [
    Scene(key: "work.client", title: "客户/甲方沟通", styles: ["正式", "委婉", "简短干练"]),
    Scene(key: "work.peer",   title: "同事协作",       styles: ["友好", "直接", "简短"]),
    // …其余工作/社交场景照 README 补全
    Scene(key: "general",     title: "通用",           styles: ["幽默", "真诚", "简短"]),
]

func buildPrompt(context: [String], scene: Scene) -> String {
    let styleList = scene.styles.joined(separator: "、")
    return """
    以下是一段聊天记录（按时间顺序）：
    \(context.joined(separator: "\n"))

    当前沟通场景：\(scene.title)。
    请根据上下文，生成 \(scene.styles.count) 条回复建议，
    风格分别为：\(styleList)。
    只输出JSON数组格式：["建议1","建议2","建议3"]
    """
}

func generateSuggestions(context: [String], scene: Scene, completion: @escaping ([String]) -> Void) {
    let prompt = buildPrompt(context: context, scene: scene)

    var request = URLRequest(url: URL(string: "https://api.deepseek.com/v1/chat/completions")!)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer YOUR_API_KEY", forHTTPHeaderField: "Authorization")
    let body: [String: Any] = [
        "model": "deepseek-chat",
        "messages": [["role": "user", "content": prompt]]
    ]
    request.httpBody = try? JSONSerialization.data(withJSONObject: body)

    URLSession.shared.dataTask(with: request) { data, _, _ in
        // 解析 data，提取JSON数组，回调 completion
        // 略：标准 JSON 解析逻辑
    }.resume()
}
```

---

## 第三步：串联起来的最小可行流程

1. 用户点开菜单栏悬浮窗，在顶部场景选择器里选一个场景（工作/社交，或「通用」兜底）
2. 选中场景时读取当前聊天窗口文本，按需触发 `generateSuggestions(context:scene:)`
   （按需生成而非轮询，避免用户还没选场景就重复请求 AI）
3. 建议返回后更新菜单栏悬浮窗
4. 用户点选建议 → 调用 `pasteViaClipboard` 写入微信输入框 → 你按回车发送

---

## 已知风险与限制（自己用也要注意）

- **微信版本更新可能导致 AX 树结构变化**，需要重新用 Inspector 探查、调整遍历路径，属于长期维护成本。
- **轮询读取聊天窗口这个动作本身不涉及网络协议层面的异常行为**（不是在模拟登录、不是在调用微信服务端接口），本质上和"读屏软件/无障碍工具"是同一类行为，账号层面的风险远低于之前讨论的 Hook/协议方案。但仍建议只在自己的账号上用，不要对外分发（一旦分发给别人用、读取的是"别人和第三方"的聊天内容，就会牵涉到前面聊过的隐私合规问题）。
- **区分"我说的"和"对方说的"没有语义化标签**，需要靠气泡位置坐标判断，第一步探查时要重点确认这个坐标规律是否稳定。

---

## 建议的实际执行顺序

1. 先花30分钟用 Accessibility Inspector 探查清楚微信的 UI 树（决定方案二是否可行的关键一步，务必先做）
2. 如果聊天气泡文本可读 → 按上面框架写最小 Demo（先不做悬浮窗，用 Xcode 里打印日志验证"读取"和"写入"两个动作都能跑通）
3. 跑通后再加 LLM 调用和菜单栏UI
