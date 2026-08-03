# 微信AI聊天回复助手

## 产品定位

面向个人社交/约会场景的"聊天回复助手"——用户遇到不知道怎么接话的微信聊天，
把上下文丢给它，AI 给出几条不同风格的回复建议，用户挑一条发出去。

当前阶段：**个人自用 Demo**，暂不考虑对外产品化涉及的合规/审核问题
（详见 `docs/product-notes.md` 中关于产品化路径的讨论）。

## 核心流程

1. 读取当前微信聊天窗口的上下文（我方 + 对方消息）
2. AI 分析语境（暧昧期/冷场/已确定关系/初次破冰等），生成 3-5 条不同风格建议
3. 用户选一条 → 自动填入/粘贴到微信输入框 → 手动确认发送

## 技术路线选型

| 阶段 | 平台 | 方案 |
|---|---|---|
| 自用 Demo | macOS | Accessibility API（AXUIElement）读取聊天窗口 + 写入输入框 |
| 备选 | macOS | 剪贴板监听 + 菜单栏悬浮窗（AX方案不通时的退路） |
| 未来若产品化 | Windows | UI Automation (UIA) API，思路与 Mac AX 对应 |

**不采用**的路线及原因：
- 个人微信 Hook/协议方案（Wechaty等）：账号被封风险高，2C产品不可控，仅适合企业自控账号场景
- 本地聊天数据库解密读取：涉及逆向加密机制，维护成本和账号风险都偏高

## 项目结构

```
wechat-ai-assistant/
├── README.md                          本文件
├── docs/
│   ├── mac-ax-technical-plan.md       Mac方案二完整技术方案+代码框架
│   └── product-notes.md               产品/合规/成本讨论纪要
└── src/                                （待创建）实际代码
```

## 下一步

1. 用 Xcode 自带的 Accessibility Inspector 探查微信 UI 树结构，确认聊天气泡文本可读
2. 按 `docs/mac-ax-technical-plan.md` 跑通最小读取+写入流程
3. 接入 LLM API（建议 DeepSeek，成本低、中文效果好）生成建议
