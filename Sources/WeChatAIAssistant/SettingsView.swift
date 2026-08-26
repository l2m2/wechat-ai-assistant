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
                // Clear removes a stored key; secondary action, kept to the side.
                Button("清除") {
                    do { try KeychainStore.delete(); keyInput = ""; status = "已清除" }
                    catch { status = "清除失败：\(error.localizedDescription)" }
                }
                Spacer()
                // Escape hatch: leave without touching what's stored. Bound to Esc
                // because a sheet ignores clicks outside itself.
                Button("取消") { onClose() }
                    .keyboardShortcut(.cancelAction)
                // Primary action: save the key and dismiss in one step. Stay open
                // on failure so the error is visible.
                Button("保存并关闭") {
                    do { try KeychainStore.save(keyInput); onClose() }
                    catch { status = "保存失败：\(error.localizedDescription)" }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
    }
}
