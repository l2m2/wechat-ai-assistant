# 菜单栏骨架 + 截图链路（不接 LLM）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 用 Swift Package Manager 搭一个 macOS 菜单栏 App，能选场景、点「生成」后截取并归一化微信窗口、展示（假）建议、点选建议写入剪贴板——LLM 暂不接。

**Architecture:** 单个 SPM 可执行 target，NSApplication(.accessory) + NSStatusItem + NSPopover 承载 SwiftUI 界面。纯数据/逻辑（场景目录、裁剪矩形计算）拆成独立文件并用 `swift test` 覆盖；截图用 ScreenCaptureKit，窗口定位用 CGWindowListCopyWindowInfo。

**Tech Stack:** Swift 5.9 语言模式 / SwiftPM / AppKit / SwiftUI / ScreenCaptureKit / CoreGraphics。

## Global Constraints

- 平台：macOS 14+（ScreenCaptureKit `SCScreenshotManager` 需要）。`Package.swift` 用 `swift-tools-version:5.9`，`platforms: [.macOS(.v14)]`。
- 代码注释一律 **English**；commit 遵循 Conventional Commits，subject 用中文、整行 ≤72 字符。
- **测试执行现实**：开发者的自动化环境与用户 GUI 会话隔离，**截图/菜单栏/剪贴板/权限**相关步骤无法在该环境运行，由**用户本机 `swift run` 手动验证**并反馈；**纯逻辑**单元用 `swift test` 自动验证。每个 Task 标注属于哪种。
- 不接任何 LLM；建议列表用固定假数据占位。
- 包根放在仓库根目录：`Package.swift` + `Sources/WeChatAIAssistant/` + `Tests/WeChatAIAssistantTests/`。

---

### Task 1: SPM 骨架 + 最小菜单栏 App

**验证方式：手动（用户 `swift run`）**

**Files:**
- Create: `Package.swift`
- Create: `Sources/WeChatAIAssistant/App.swift`
- Create: `Sources/WeChatAIAssistant/AppDelegate.swift`
- Create: `.gitignore`

**Interfaces:**
- Produces: `AppDelegate`（NSApplicationDelegate，持有 `statusItem`/`popover`）；可执行入口 `App.main()`。

- [ ] **Step 1: 写 `.gitignore`**

```
.build/
.swiftpm/
*.xcodeproj
DerivedData/
```

- [ ] **Step 2: 写 `Package.swift`**

```swift
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WeChatAIAssistant",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "WeChatAIAssistant",
            path: "Sources/WeChatAIAssistant"
        ),
        .testTarget(
            name: "WeChatAIAssistantTests",
            dependencies: ["WeChatAIAssistant"],
            path: "Tests/WeChatAIAssistantTests"
        ),
    ]
)
```

- [ ] **Step 3: 写入口 `App.swift`**

注意：用 `@main` 时文件不能叫 `main.swift`。

```swift
import AppKit

// Entry point. Menu-bar-only app: no dock icon, no main window.
@main
enum App {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
```

- [ ] **Step 4: 写 `AppDelegate.swift`（状态栏图标 + 空 popover）**

```swift
import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.title = "💬"
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.target = self

        popover.contentSize = NSSize(width: 340, height: 460)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(
            rootView: Text("WeChat AI Assistant").padding()
        )
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
```

- [ ] **Step 5: 手动验证（用户执行）**

Run: `swift run`
Expected: 菜单栏右上出现 💬 图标；点它弹出写着 "WeChat AI Assistant" 的小窗；再点关闭。终端无报错。

- [ ] **Step 6: Commit**

```bash
git add Package.swift Sources .gitignore
git commit -m "feat(app): 搭建 SwiftPM 菜单栏 App 骨架"
```

---

### Task 2: 场景目录（纯数据 + 单元测试）

**验证方式：自动（`swift test`）**

**Files:**
- Create: `Sources/WeChatAIAssistant/Scene.swift`
- Test: `Tests/WeChatAIAssistantTests/SceneCatalogTests.swift`

**Interfaces:**
- Produces:
  - `struct ChatScene: Identifiable, Hashable { let id: String; let title: String; let category: SceneCategory; let styles: [String] }`
  - `enum SceneCategory: String { case work = "工作"; case social = "社交"; case general = "通用" }`
  - `enum SceneCatalog { static let all: [ChatScene]; static func grouped() -> [(SceneCategory, [ChatScene])] }`

- [ ] **Step 1: 写失败测试 `SceneCatalogTests.swift`**

```swift
import XCTest
@testable import WeChatAIAssistant

final class SceneCatalogTests: XCTestCase {
    func testCatalogHasNineScenesPlusGeneral() {
        XCTAssertEqual(SceneCatalog.all.count, 10)
    }

    func testWorkClientStyles() {
        let s = SceneCatalog.all.first { $0.id == "work.client" }
        XCTAssertEqual(s?.styles, ["正式", "委婉", "简短干练"])
    }

    func testGroupedOrderIsWorkSocialGeneral() {
        let cats = SceneCatalog.grouped().map { $0.0 }
        XCTAssertEqual(cats, [.work, .social, .general])
    }

    func testGroupedCounts() {
        let dict = Dictionary(uniqueKeysWithValues: SceneCatalog.grouped().map { ($0.0, $0.1.count) })
        XCTAssertEqual(dict[.work], 5)
        XCTAssertEqual(dict[.social], 4)
        XCTAssertEqual(dict[.general], 1)
    }
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `swift test --filter SceneCatalogTests`
Expected: 编译失败（`ChatScene`/`SceneCatalog` 未定义）。

- [ ] **Step 3: 写实现 `Scene.swift`**

```swift
import Foundation

enum SceneCategory: String {
    case work = "工作"
    case social = "社交"
    case general = "通用"
}

struct ChatScene: Identifiable, Hashable {
    let id: String
    let title: String
    let category: SceneCategory
    let styles: [String]
}

enum SceneCatalog {
    // Scene list mirrors README「预设场景」. Each scene binds default style dimensions.
    static let all: [ChatScene] = [
        ChatScene(id: "work.client",  title: "客户/甲方沟通",   category: .work, styles: ["正式", "委婉", "简短干练"]),
        ChatScene(id: "work.peer",    title: "同事协作",         category: .work, styles: ["友好", "直接", "简短"]),
        ChatScene(id: "work.report",  title: "汇报请示",         category: .work, styles: ["正式", "谦逊", "要点式"]),
        ChatScene(id: "work.decline", title: "拒绝/婉拒",        category: .work, styles: ["委婉", "坚定", "给台阶"]),
        ChatScene(id: "work.followup",title: "催办/跟进",        category: .work, styles: ["客气", "中性", "稍强硬"]),
        ChatScene(id: "social.icebreak", title: "初识/破冰",     category: .social, styles: ["轻松", "好奇", "幽默"]),
        ChatScene(id: "social.flirt",    title: "暧昧期",        category: .social, styles: ["暧昧", "真诚", "幽默"]),
        ChatScene(id: "social.revive",   title: "冷场救场",      category: .social, styles: ["换话题", "调侃", "走心"]),
        ChatScene(id: "social.daily",    title: "日常关系维护",  category: .social, styles: ["自然", "关心", "简短"]),
        ChatScene(id: "general",         title: "通用",          category: .general, styles: ["幽默", "真诚", "简短"]),
    ]

    static func grouped() -> [(SceneCategory, [ChatScene])] {
        let order: [SceneCategory] = [.work, .social, .general]
        return order.map { cat in (cat, all.filter { $0.category == cat }) }
    }
}
```

- [ ] **Step 4: 跑测试确认通过**

Run: `swift test --filter SceneCatalogTests`
Expected: 4 个用例全部 PASS。

- [ ] **Step 5: Commit**

```bash
git add Sources/WeChatAIAssistant/Scene.swift Tests
git commit -m "feat(scene): 加入 9+1 预设场景目录及单元测试"
```

---

### Task 3: 悬浮窗界面（场景选择 + 假建议 + 点选复制）

**验证方式：手动（用户 `swift run`）**

**Files:**
- Create: `Sources/WeChatAIAssistant/Clipboard.swift`
- Create: `Sources/WeChatAIAssistant/SuggestionView.swift`
- Modify: `Sources/WeChatAIAssistant/AppDelegate.swift`（换 rootView 为 `SuggestionView`）

**Interfaces:**
- Consumes: `SceneCatalog`（Task 2）。
- Produces:
  - `enum Clipboard { static func copy(_ text: String) }`
  - `struct SuggestionView: View`（内部 fake 生成逻辑，暂不依赖截图/LLM）。

- [ ] **Step 1: 写 `Clipboard.swift`**

```swift
import AppKit

enum Clipboard {
    static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }
}
```

- [ ] **Step 2: 写 `SuggestionView.swift`**

```swift
import SwiftUI

struct SuggestionView: View {
    @State private var selectedSceneID: String = "general"
    @State private var suggestions: [String] = []
    @State private var copiedIndex: Int? = nil

    private var selectedScene: ChatScene {
        SceneCatalog.all.first { $0.id == selectedSceneID } ?? SceneCatalog.all.last!
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("微信 AI 回复助手").font(.headline)

            Picker("场景", selection: $selectedSceneID) {
                ForEach(SceneCatalog.grouped(), id: \.0) { group in
                    Section(header: Text(group.0.rawValue)) {
                        ForEach(group.1) { scene in
                            Text(scene.title).tag(scene.id)
                        }
                    }
                }
            }
            .pickerStyle(.menu)

            Button("生成") { generateFake() }

            if suggestions.isEmpty {
                Text("选好场景后点「生成」").foregroundStyle(.secondary)
            } else {
                ForEach(Array(suggestions.enumerated()), id: \.offset) { index, text in
                    Button {
                        Clipboard.copy(text)
                        copiedIndex = index
                    } label: {
                        HStack {
                            Text(text).multilineTextAlignment(.leading)
                            Spacer()
                            if copiedIndex == index { Text("已复制").font(.caption).foregroundStyle(.green) }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
        .padding()
        .frame(width: 340, height: 460, alignment: .topLeading)
    }

    // Placeholder generation: one fake suggestion per style. Real LLM comes later.
    private func generateFake() {
        copiedIndex = nil
        suggestions = selectedScene.styles.map { style in
            "【\(style)】这是「\(selectedScene.title)」场景下的示例建议。"
        }
    }
}
```

- [ ] **Step 3: 改 `AppDelegate.swift` 的 rootView**

把 Task 1 里那行 `rootView: Text("WeChat AI Assistant").padding()` 改为：

```swift
        popover.contentViewController = NSHostingController(rootView: SuggestionView())
```

- [ ] **Step 4: 手动验证（用户执行）**

Run: `swift run`
Expected: 点 💬 弹窗；顶部下拉能看到「工作/社交/通用」分组共 10 个场景；选一个 → 点「生成」→ 出现 3 条带【风格】前缀的假建议；点某条右侧显示「已复制」，粘贴到别处能得到该条文字。

- [ ] **Step 5: Commit**

```bash
git add Sources/WeChatAIAssistant
git commit -m "feat(ui): 悬浮窗加场景选择、假建议列表与点选复制"
```

---

### Task 4: 定位微信主窗口

**验证方式：手动（用户 `swift run`，需微信在运行）**

**Files:**
- Create: `Sources/WeChatAIAssistant/WeChatLocator.swift`

**Interfaces:**
- Produces:
  - `struct WeChatWindow { let id: CGWindowID; let bounds: CGRect }`
  - `enum WeChatLocator { static func mainWindow() -> WeChatWindow? }`
- 供 Task 5 消费（用 `id` 截图、`bounds` 归一化）。

- [ ] **Step 1: 写 `WeChatLocator.swift`**

```swift
import CoreGraphics
import Foundation

struct WeChatWindow {
    let id: CGWindowID
    let bounds: CGRect
}

enum WeChatLocator {
    // Pick the WeChat window with layer==0 and the largest area (the main chat window).
    static func mainWindow() -> WeChatWindow? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var best: WeChatWindow?
        var bestArea: CGFloat = -1
        for w in list {
            let owner = (w[kCGWindowOwnerName as String] as? String) ?? ""
            guard owner.contains("WeChat") || owner.contains("微信") else { continue }
            guard (w[kCGWindowLayer as String] as? Int) == 0 else { continue }
            guard let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let id = w[kCGWindowNumber as String] as? Int else { continue }
            let rect = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
            let area = rect.width * rect.height
            if area > bestArea {
                bestArea = area
                best = WeChatWindow(id: CGWindowID(id), bounds: rect)
            }
        }
        return best
    }
}
```

- [ ] **Step 2: 临时接到「生成」按钮打日志验证**

在 `SuggestionView.generateFake()` 开头临时加一行（验证后删）：

```swift
        if let win = WeChatLocator.mainWindow() {
            print("WeChat window id=\(win.id) bounds=\(win.bounds)")
        } else {
            print("WeChat window not found")
        }
```

- [ ] **Step 3: 手动验证（用户执行，先打开微信并进一个聊天）**

Run: `swift run`，点「生成」
Expected: 终端打印形如 `WeChat window id=10647 bounds=(x, y, 866.0, 675.0)`；关掉微信再点则打印 not found。

- [ ] **Step 4: 删掉 Step 2 的临时日志，Commit**

```bash
git add Sources/WeChatAIAssistant/WeChatLocator.swift Sources/WeChatAIAssistant/SuggestionView.swift
git commit -m "feat(capture): 用 CGWindowList 定位微信主窗口"
```

---

### Task 5: ScreenCaptureKit 截取微信窗口

**验证方式：手动（用户 `swift run`，需「屏幕录制」授权）**

**Files:**
- Create: `Sources/WeChatAIAssistant/WindowCapturer.swift`

**Interfaces:**
- Consumes: `WeChatWindow.id`（Task 4）。
- Produces: `enum WindowCapturer { static func capture(windowID: CGWindowID) async throws -> CGImage }`

- [ ] **Step 1: 写 `WindowCapturer.swift`**

```swift
import ScreenCaptureKit
import CoreGraphics

enum WindowCapturer {
    enum CaptureError: Error { case windowNotFound }

    // Capture a specific window by id (works across Spaces / occlusion).
    // Requires Screen Recording permission. 1x scale keeps token cost/legibility balanced.
    static func capture(windowID: CGWindowID) async throws -> CGImage {
        let content = try await SCShareableContent.current
        guard let win = content.windows.first(where: { $0.windowID == windowID }) else {
            throw CaptureError.windowNotFound
        }
        let filter = SCContentFilter(desktopIndependentWindow: win)
        let cfg = SCStreamConfiguration()
        cfg.width = Int(win.frame.width)
        cfg.height = Int(win.frame.height)
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
    }
}
```

- [ ] **Step 2: 临时接到「生成」验证——存 PNG 到临时目录**

把 `generateFake()` 改成 `async`（或用 `Task {}`）临时加：

```swift
        Task {
            guard let win = WeChatLocator.mainWindow() else { print("no wechat"); return }
            do {
                let cg = try await WindowCapturer.capture(windowID: win.id)
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("wechat_capture.png")
                let rep = NSBitmapImageRep(cgImage: cg)
                try rep.representation(using: .png, properties: [:])?.write(to: url)
                print("saved: \(url.path)")
            } catch { print("capture failed: \(error)") }
        }
```

（需要 `import AppKit` 已在别处；`NSBitmapImageRep` 来自 AppKit。验证后删除此临时块。）

- [ ] **Step 3: 手动验证（用户执行）**

Run: `swift run`，点「生成」；首次会弹「屏幕录制」授权 → 到系统设置打开本程序 → 重跑。
Expected: 终端打印 `saved: /var folders/.../wechat_capture.png`；打开该 PNG 是当前微信窗口的真实截图。

- [ ] **Step 4: 删临时块，Commit**

```bash
git add Sources/WeChatAIAssistant/WindowCapturer.swift Sources/WeChatAIAssistant/SuggestionView.swift
git commit -m "feat(capture): ScreenCaptureKit 按窗口 id 截取微信"
```

---

### Task 6: 输入归一化（裁聊天区 + 缩放）

**验证方式：裁剪矩形计算走 `swift test` 自动；成图效果用户手动看**

**Files:**
- Create: `Sources/WeChatAIAssistant/ImageNormalizer.swift`
- Test: `Tests/WeChatAIAssistantTests/CropRectTests.swift`

**Interfaces:**
- Consumes: `CGImage`（Task 5）。
- Produces:
  - `enum ImageNormalizer { static func chatPaneRect(imageWidth: Int, imageHeight: Int, sidebarRatio: CGFloat) -> CGRect; static func normalize(_ image: CGImage, targetLongEdge: Int) -> CGImage? }`

- [ ] **Step 1: 写失败测试 `CropRectTests.swift`**

```swift
import XCTest
import CoreGraphics
@testable import WeChatAIAssistant

final class CropRectTests: XCTestCase {
    func testChatPaneDropsLeftSidebar() {
        // 1000 wide, sidebar 30% -> chat pane starts at x=300, width=700
        let r = ImageNormalizer.chatPaneRect(imageWidth: 1000, imageHeight: 800, sidebarRatio: 0.3)
        XCTAssertEqual(r, CGRect(x: 300, y: 0, width: 700, height: 800))
    }
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `swift test --filter CropRectTests`
Expected: 编译失败（`ImageNormalizer` 未定义）。

- [ ] **Step 3: 写实现 `ImageNormalizer.swift`**

```swift
import CoreGraphics
import AppKit

enum ImageNormalizer {
    // Chat pane = full image minus the left conversation-list sidebar.
    static func chatPaneRect(imageWidth: Int, imageHeight: Int, sidebarRatio: CGFloat) -> CGRect {
        let x = (CGFloat(imageWidth) * sidebarRatio).rounded()
        return CGRect(x: x, y: 0, width: CGFloat(imageWidth) - x, height: CGFloat(imageHeight))
    }

    // Crop to chat pane then downscale so the long edge == targetLongEdge.
    static func normalize(_ image: CGImage, targetLongEdge: Int, sidebarRatio: CGFloat = 0.28) -> CGImage? {
        let crop = chatPaneRect(imageWidth: image.width, imageHeight: image.height, sidebarRatio: sidebarRatio)
        guard let cropped = image.cropping(to: crop) else { return nil }

        let longEdge = max(cropped.width, cropped.height)
        guard longEdge > targetLongEdge else { return cropped }
        let scale = CGFloat(targetLongEdge) / CGFloat(longEdge)
        let newW = Int(CGFloat(cropped.width) * scale)
        let newH = Int(CGFloat(cropped.height) * scale)

        guard let ctx = CGContext(
            data: nil, width: newW, height: newH,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: newW, height: newH))
        return ctx.makeImage()
    }
}
```

- [ ] **Step 4: 跑测试确认通过**

Run: `swift test --filter CropRectTests`
Expected: PASS。

- [ ] **Step 5: 把归一化接进截图临时验证块（用户手动看成图）**

临时在 Task 5 的存图前插入 `let cg = ImageNormalizer.normalize(cg, targetLongEdge: 1100) ?? cg`（验证后此整块随 LLM 接入时再清理）。

Run: `swift run` 点「生成」
Expected: 存出的 PNG 已去掉左侧会话列表、只剩聊天区，且长边约 1100px、文字清晰。

- [ ] **Step 6: Commit**

```bash
git add Sources/WeChatAIAssistant/ImageNormalizer.swift Tests/WeChatAIAssistantTests/CropRectTests.swift
git commit -m "feat(capture): 输入归一化——裁聊天区并缩放到固定长边"
```

---

## 里程碑完成标志

- 菜单栏 💬 → 悬浮窗选场景 → 点「生成」→ 截当前微信窗口 → 归一化 → 展示假建议 → 点选写入剪贴板，全链路通。
- `swift test` 全绿（场景目录 + 裁剪矩形）。
- LLM 尚未接入（下一个计划：把「生成」里的假数据换成多模态模型调用）。

## Self-Review 结论

- **Spec 覆盖**：定位/场景（2026-08-03 spec）→ Task 2/3；截图+归一化架构（2026-08-04 spec）→ Task 4/5/6；剪贴板写入 → Task 3。按需触发（点「生成」）贯穿 Task 3-6。LLM 明确留到下一计划，符合本次「不接模型」范围。
- **占位符**：无 TODO/TBD；每步含真实代码。
- **类型一致**：`ChatScene`/`SceneCatalog`/`WeChatWindow`/`WeChatLocator.mainWindow`/`WindowCapturer.capture`/`ImageNormalizer.normalize` 全程一致，前后引用对得上。
