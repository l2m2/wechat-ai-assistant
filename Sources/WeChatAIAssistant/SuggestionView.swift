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
    }
}
