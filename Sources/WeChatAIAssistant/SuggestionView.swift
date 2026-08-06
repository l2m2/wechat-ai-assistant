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

    private func scenes(in category: SceneCategory) -> [ChatScene] {
        SceneCatalog.all.filter { $0.category == category }
    }

    private func sceneChip(_ scene: ChatScene) -> some View {
        let isSelected = scene.id == selectedSceneID
        return Button {
            selectedSceneID = scene.id
        } label: {
            Text(scene.title)
                .font(.subheadline)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
                .background(
                    isSelected ? Color.accentColor : Color.gray.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 6)
                )
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("微信 AI 回复助手").font(.title3).bold()

            // All scenes shown at once in 3 category columns (no tab switching).
            // The active scene is a filled highlight chip.
            HStack(alignment: .top, spacing: 8) {
                ForEach([SceneCategory.work, .social, .general], id: \.self) { category in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(category.rawValue)
                            .font(.subheadline).bold()
                            .foregroundStyle(.secondary)
                        ForEach(scenes(in: category)) { scene in
                            sceneChip(scene)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Button("生成回复建议") { generateFake() }

            if !captureStatus.isEmpty {
                Text(captureStatus).font(.caption).foregroundStyle(.secondary)
            }

            if suggestions.isEmpty {
                Text("选好场景后点「生成回复建议」").foregroundStyle(.secondary)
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

            Divider()
            HStack {
                Spacer()
                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Label("退出", systemImage: "power")
                        .font(.callout)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(width: 380, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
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
