import SwiftUI

/// The view shown when clicking the menu bar icon.
struct StatusView: View {
    @ObservedObject private var history = HistoryManager.shared
    @State private var selectedShortcut: KeyMonitor.ShortcutKey = {
        if let raw = UserDefaults.standard.string(forKey: "whisperkey_shortcut"),
           let key = KeyMonitor.ShortcutKey(rawValue: raw) { return key }
        return .rightOption
    }()
    @State private var customPrompt: String = UserDefaults.standard.string(forKey: "whisperkey_prompt") ?? ""

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack {
                Image(systemName: "mic.fill")
                    .foregroundColor(.accentColor)
                Text("WhisperKey")
                    .font(.headline)
                Spacer()
            }
            .padding(.bottom, 4)

            // Instructions
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label("按住快捷键说话，松开自动粘贴", systemImage: "command")
                    Label("切换键：长录音（复制到剪贴板）", systemImage: "toggle.power")
                }
                .font(.caption)
                .foregroundColor(.secondary)
                Spacer()
            }

            Divider()

            // History
            if history.items.isEmpty {
                Spacer()
                Text("暂无历史记录")
                    .foregroundColor(.secondary)
                    .font(.caption)
                Spacer()
            } else {
                HStack {
                    Text("历史记录")
                        .font(.subheadline).bold()
                    Spacer()
                    Button("清除") { history.clear() }
                        .font(.caption)
                        .buttonStyle(.plain)
                        .foregroundColor(.red)
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(history.items.enumerated()), id: \.offset) { _, item in
                            Text(item)
                                .font(.system(.body, design: .rounded))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.gray.opacity(0.1))
                                .cornerRadius(6)
                                .onTapGesture {
                                    ClipboardHelper.copy(item)
                                    PasteSimulator.paste()
                                }
                        }
                    }
                }
            }

            Divider()

            // Custom prompt
            VStack(alignment: .leading, spacing: 4) {
                Text("自定义词汇")
                    .font(.caption).bold()
                TextEditor(text: $customPrompt)
                    .font(.system(.caption, design: .monospaced))
                    .frame(height: 50)
                    .border(Color.gray.opacity(0.3))
                    .onChange(of: customPrompt) { newValue in
                        UserDefaults.standard.set(newValue, forKey: "whisperkey_prompt")
                    }
                Text("容易识别错的词，逗号分隔")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Divider()

            // Shortcut picker
            HStack {
                Text("快捷键")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Picker("", selection: $selectedShortcut) {
                    ForEach(KeyMonitor.ShortcutKey.allCases) { key in
                        Text(key.rawValue).tag(key)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 150)
                .onChange(of: selectedShortcut) { newValue in
                    UserDefaults.standard.set(newValue.rawValue, forKey: "whisperkey_shortcut")
                }
            }

            Divider()

            // Bottom actions
            HStack {
                Button("查看日志") {
                    NSWorkspace.shared.selectFile(
                        ErrorLogger.shared.logFileURL.path,
                        inFileViewerRootedAtPath: ErrorLogger.shared.logFileURL.deletingLastPathComponent().path
                    )
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundColor(.accentColor)

                Spacer()

                Button("退出 WhisperKey") {
                    NSApplication.shared.terminate(nil)
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(width: 320, height: 500)
    }
}
