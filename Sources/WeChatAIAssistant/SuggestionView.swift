import SwiftUI
import AppKit

struct SuggestionView: View {
    @State private var selectedSceneID: String = "general"
    @State private var suggestions: [String] = []
    @State private var copiedIndex: Int? = nil
    @State private var captureStatus: String = ""
    @State private var showSettings = false
    @State private var isGenerating = false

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
            HStack {
                Text("微信 AI 回复助手").font(.title3).bold()
                Spacer()
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.plain)
            }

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

            Button {
                generateReal()
            } label: {
                if isGenerating { ProgressView().controlSize(.small) } else { Text("生成回复建议") }
            }
            .disabled(isGenerating)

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
        .sheet(isPresented: $showSettings) {
            SettingsView(onClose: { showSettings = false })
        }
    }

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
}
