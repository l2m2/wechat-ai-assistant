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
