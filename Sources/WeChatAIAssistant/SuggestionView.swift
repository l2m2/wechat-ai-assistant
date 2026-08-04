import SwiftUI
import AppKit

struct SuggestionView: View {
    @State private var selectedSceneID: String = "general"
    @State private var suggestions: [String] = []
    @State private var copiedIndex: Int? = nil
    @State private var captureStatus: String = ""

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

            if !captureStatus.isEmpty {
                Text(captureStatus).font(.caption).foregroundStyle(.secondary)
            }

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
                            if copiedIndex == index {
                                Text("已复制").font(.caption).foregroundStyle(.green)
                            }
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
        captureChatPane()
    }

    // Capture pipeline: locate WeChat -> screenshot -> normalize -> save debug PNG.
    // No LLM yet; the normalized image is what will later be sent to the model.
    private func captureChatPane() {
        guard let win = WeChatLocator.mainWindow() else {
            captureStatus = "未找到微信窗口（微信在运行吗？）"
            return
        }
        captureStatus = "截图中…"
        Task {
            do {
                let raw = try await WindowCapturer.capture(windowID: win.id)
                let normalized = ImageNormalizer.normalize(raw, targetLongEdge: 1100) ?? raw
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("wechat_capture.png")
                guard let png = NSBitmapImageRep(cgImage: normalized)
                    .representation(using: .png, properties: [:]) else {
                    await MainActor.run { captureStatus = "PNG 编码失败" }
                    return
                }
                try png.write(to: url)
                await MainActor.run {
                    captureStatus = "已存归一化截图: \(url.path)"
                }
            } catch {
                await MainActor.run {
                    captureStatus = "截图失败: \(error.localizedDescription)"
                }
            }
        }
    }
}
