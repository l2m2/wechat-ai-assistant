# Mac 微信AI回复助手 —— 技术方案（截图 + 多模态大模型）

> 本方案取代原「方案二（Accessibility API）」。AX 路线已实测否决，原因见文末
> 「已否决方案」。结论一句话：**微信 4.x 主窗口自绘，AX 读不到聊天内容、也写不了输入框**。

## 整体架构

```
微信窗口(WeChat.app)
      ↓ ScreenCaptureKit 按 windowID 截图（可跨 Space/遮挡）
[截图模块] 截当前聊天窗口 → 裁到聊天区 → 适当降分辨率(省 token)
      ↓
[多模态模块] 把截图 + 所选场景 prompt 发给带视觉的大模型：
            模型直接读懂对话(靠气泡颜色/左右分我方·对方、自动忽略侧边栏)
            并按场景风格生成 3-5 条回复建议
      ↓
[展示模块] 菜单栏悬浮窗展示建议
      ↓ 用户点选
[写入模块] 建议写入剪贴板 → 用户在微信输入框 Cmd+V → 手动确认发送
```

技术栈：Swift + AppKit（菜单栏 App）+ ScreenCaptureKit + 多模态 LLM HTTP API。

**触发模型：按需（拉），不轮询（推）。** 用户在悬浮窗选好场景、点「生成」的那一刻，
才截图 + 调模型。理由见「实时变化的坑与对策」。

---

## 权限前提

- **屏幕录制（Screen Recording）**：ScreenCaptureKit 截图必需。首次运行触发系统授权，
  用户需在「系统设置 → 隐私与安全性 → 屏幕录制」里打开本 App。
- 不再需要「辅助功能」权限（AX 方案才要，已弃用）。

---

## 第一步：截取微信窗口（ScreenCaptureKit）

macOS 15 上 `CGWindowListCreateImage` 已被移除、`screencapture -l` 也不可靠，
**必须用 ScreenCaptureKit**。按 windowID 截，能截到被遮挡/在其它 Space 的窗口
（最小化到 Dock 的窗口可能截不到，需容错）。

### 1.1 找微信窗口 id 与位置

用 `CGWindowListCopyWindowInfo` 拿窗口列表，按 `kCGWindowOwnerName`（"WeChat"/"微信"）
+ `layer==0` + 面积最大，定位主窗口，取其 `windowID` 和 `bounds`。

### 1.2 截图

```swift
import ScreenCaptureKit
import AppKit

func captureWeChat(windowID: CGWindowID) async throws -> CGImage {
    let content = try await SCShareableContent.current
    guard let win = content.windows.first(where: { $0.windowID == windowID }) else {
        throw NSError(domain: "wechat", code: 3)   // 窗口没找到（可能最小化了）
    }
    let filter = SCContentFilter(desktopIndependentWindow: win)
    let cfg = SCStreamConfiguration()
    // 省 token：不用 2x Retina，1x 甚至更低，文字清晰即可
    cfg.width = Int(win.frame.width)
    cfg.height = Int(win.frame.height)
    return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
}
```

### 1.3 输入归一化（省 token + 去噪 + 与窗口大小解耦）

**核心原则：截完不要直接发，先归一化成固定规格再发。** token 成本由"发出去的像素数"
决定，而非窗口大小——所以不能让"用户全屏 / 拉大窗口"直接推高成本。三步：

1. **裁到聊天区**：按宽度比例裁掉左侧会话列表（侧栏宽度大致固定），去噪 + 省 token。
2. **只裁最近消息区**（可选，更省）：接话只需最近上下文，可进一步裁到底部含最后 N 轮
   对话的区域，不发整个聊天历史区的大片留白。
3. **缩放到固定目标尺寸**：长边压到 ~1000–1200px（文字仍清晰即可），无论原窗口多大，
   最终都发同一规格。裁剪/缩放用 `CGImage` 的 `cropping(to:)` + 重绘。

这样用户全屏还是小窗，发出去的都差不多，**token 成本基本恒定，且预算都花在有用的聊天
文字上**。

> 为什么必须归一化：
> - **像素正比型模型（如 Qwen-VL）**：全屏 = 更多像素 = 更多 token，直接更贵。
> - **先缩放封顶型模型（如 Claude）**：全屏 token 不涨，但字被压小 → 识别精度下降。
> - 全屏还是"双重浪费"：大片留白 + 更宽侧栏，有效聊天文字占比更低。
> 实测：不裁的话，模型会连侧边栏（公众号、其它群名）一起读进来当噪音；裁+缩后又准又省。

---

## 第二步：调多模态大模型生成建议

把裁好的截图（base64）+ 场景 prompt 发给**带视觉的**模型。模型一步到位：
读懂对话结构（自动分我方/对方、忽略残留 UI）→ 按场景风格产出建议。

- 模型选型：**通义千问 Qwen-VL**（中文好、便宜，自用首选）；备选 GLM-4V / Claude / GPT-4o。
  注意：原计划的 `deepseek-chat` 是纯文本，用不了，必须换视觉模型。
- prompt 按「当前场景」取模板（场景清单见 `README.md`）。示意：

```
这是一张微信聊天窗口截图。请：
1. 只看聊天对话区，忽略左侧会话列表等界面元素。
2. 绿色/右侧气泡是"我"发的，灰色/左侧气泡是"对方"发的。
3. 若最后一条是"我"发的，说明暂时无需回复，请直接说明。
当前沟通场景：{场景标题}。
请根据对话，生成 {N} 条回复建议，风格分别为：{风格维度}。
只输出 JSON 数组：["建议1","建议2",...]
```

Token 量级参考：一张裁剪后的聊天截图约 500–1500 token（比 OCR 文本的 ~200 多，
但绝对成本极低，自用可忽略；详见架构决策 spec）。

---

## 第三步：展示与写入

### 3.1 菜单栏悬浮窗

`NSStatusItem` 菜单栏图标 → 点击弹 `NSPopover`，SwiftUI 写：顶部**场景选择器**
（工作/社交两组 + 通用兜底）+「生成」按钮 + 建议列表。

### 3.2 写入建议（剪贴板 + 模拟 Cmd+V）

AX 写不了输入框，改用系统级粘贴——对自绘输入框有效：

```swift
func pasteToWeChat(_ text: String) {
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.setString(text, forType: .string)

    let src = CGEventSource(stateID: .hidSystemState)
    let down = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: true) // V
    down?.flags = .maskCommand
    let up = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: false)
    up?.flags = .maskCommand
    down?.post(tap: .cghidEventTap)
    up?.post(tap: .cghidEventTap)
}
```

用户在微信输入框聚焦状态下，点选建议即粘贴进去，回车由用户手动按（保留最后确认权）。

> 模拟按键需要「辅助功能」权限吗？`CGEvent.post` 发送系统事件通常需要辅助功能授权。
> 若不想再要一个权限，退一步：只把建议写进剪贴板，由用户自己 Cmd+V（少一步自动化，
> 但零额外权限）。二者取舍在实现时定。

---

## 按需触发的最小流程

1. 用户在微信打开某聊天，**滚动到对话底部**（确保最新消息可见）
2. 点开菜单栏悬浮窗，选场景 → 点「生成」
3. App 截微信窗口 → 裁聊天区 → 调多模态模型
4. 悬浮窗展示 3-5 条建议（标注"基于 HH:MM 的对话" + 「重新生成」）
5. 用户点选一条 → 剪贴板 → 微信输入框 Cmd+V → 手动发送

---

## 实时变化的坑与对策

聊天在实时变化时，读屏类助手的主要风险。核心解法：**按需触发 + 快照绑定 + 人工确认**。

| # | 坑 | 对策 |
|---|---|---|
| 1 | 轮询自动生成 → 费钱/撞限流/给自己消息瞎生成 | **不轮询**，用户点「生成」才截图调模型 |
| 2 | 快照过期：截图后对方又发新消息 | 生成那刻才截图；结果标时间 + 给「重新生成」 |
| 3 | 异步竞态：调模型期间聊天变了 | 建议绑定该快照；用户粘贴前看的是实时聊天，人工兜底 |
| 4 | 只截可见区：用户翻了历史就截到旧消息 | 约定/提示"生成前滚到对话底部" |
| 5 | 最后一条是我方 → 生成回复无意义 | 让模型判断"最后一条是否对方"，不是则提示无需回复 |
| 6 | 窗口最小化 → 截不到 | 截图失败友好提示"请显示微信窗口" |
| 7 | 重复点击 → 重复调用浪费 | 缓存上次截图指纹/最后一条消息，未变则复用结果 |

---

## 已否决方案

### 方案二：Accessibility API（AXUIElement）—— 实测否决

原计划用 AX 读聊天气泡、写输入框。**2026-08-04 在微信 4.1.12（build 269341）实测**
（`AXIsProcessTrusted=true` 有权限下）：

- 微信主窗口 `AXWindow` 底下只有 3 个红绿灯按钮 + 2 个空 `AXGroup`，再无内容
- 整棵 AX 树 195 个节点，**全是 macOS 菜单栏**（AXMenuItem 等），**0 个 AXStaticText、
  0 个输入框**，连 focused element 都取不到
- 结论：微信 4.x 主窗口自绘，对 AX 完全不透明——**读写两头都走不通**

教训：读屏方案在动手前，务必先实测目标 App 的 AX 树可读性；新版微信不要再尝试 AX。

### 本地聊天数据库解密 —— 可行但对本用途不划算

2026 年现状调研结论（针对微信 4.x）：

- **加密**：SQLCipher 4（AES-256-CBC + PBKDF2-HMAC-SHA512，256000 次迭代），WCDB 层，
  聊天/图片/联系人拆在约 26 个加密 db 文件里。
- **密钥不落盘**：仅在微信运行时驻留进程内存，格式 `x'<64hex 密钥><32hex 盐>'`（80 hex 字符）。
- **解密路径**（原理公开）：扫描微信进程内存匹配密钥格式 → 用 db 首页 HMAC 校验 → 标准
  SQLCipher 4 解密 → 解析 WCDB 表结构。社区已有开源工具做到 4.x 全流程（含实时监听）。

**Mac 上真正的难点不在解密算法，而在拿到内存里的密钥：**

1. 微信是 hardened runtime + 公证签名 App，读它进程内存被 macOS 挡，实操**通常需要关闭
   SIP**（`csrutil disable`）——这会削弱整台 Mac 的安全性，是实打实的代价。
2. **极度脆弱**：2025 年 8 月微信更新后导出工具一度全部失效，属"更新即失效"的军备竞赛，
   长期维护成本高；且 Intel/ARM、各小版本内存偏移不同。
3. 账号风险比 Hook/协议方案低（只读本地、不碰服务器），但读内存/逆向仍违反 TOS。

**为什么否决（对"回复建议"这个用途）**：DB 能拿全量历史，但本工具只需当前对话最近一段，
截图正好够；用不上的"全量"优势，却要背上"关 SIP + 追版本"的重担，不划算。

> **例外**：若产品愿景转向「跨所有会话检索/总结/分析聊天历史」，那种要全量结构化数据的
> 场景，DB 解密的收益才配得上代价，届时可重新评估。

### 其它否决

- **个人微信 Hook/协议方案**（Wechaty 等）：账号封禁风险高，不可控。

---

## 已知风险与限制

- **多模态 token 成本**：比纯文本高（一张图 ~500–1500 token），自用可忽略；若高频大规模
  再考虑 OCR + 文本模型优化。
- **截图把聊天内容传云端**：和"把聊天文本传云端"性质一样，自用 Demo 可接受，不对外分发。
- **微信改版**：界面大改可能影响"裁聊天区"的比例假设，需重新校准裁剪区域（但比 AX 树
  路径脆弱性低——多模态对布局变化更鲁棒）。
- **模拟按键/剪贴板写入**：可能需辅助功能权限；不想要则退化为纯剪贴板、用户手动粘贴。
