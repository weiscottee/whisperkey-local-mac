import SwiftUI

struct SettingsView: View {
    @State private var selectedShortcut: KeyMonitor.ShortcutKey = {
        if let raw = UserDefaults.standard.string(forKey: "whisperkey_shortcut"),
           let key = KeyMonitor.ShortcutKey(rawValue: raw) {
            return key
        }
        return .rightOption
    }()

    @State private var selectedToggle: KeyMonitor.ToggleKey = {
        if let raw = UserDefaults.standard.string(forKey: "whisperkey_toggle"),
           let key = KeyMonitor.ToggleKey(rawValue: raw) {
            return key
        }
        return .rightOptSpace
    }()

    var body: some View {
        VStack(spacing: 16) {
            Text("WhisperKey 设置")
                .font(.title2)
                .padding(.bottom, 4)

            // Hold-to-record shortcut
            GroupBox("按住录音") {
                HStack {
                    Text("快捷键：")
                    Picker("", selection: $selectedShortcut) {
                        ForEach(KeyMonitor.ShortcutKey.allCases) { key in
                            Text(key.rawValue).tag(key)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 160)
                    .onChange(of: selectedShortcut) { newValue in
                        UserDefaults.standard.set(newValue.rawValue, forKey: "whisperkey_shortcut")
                    }
                }
                .padding(.vertical, 4)
                Text("按住开始录音，松开自动转写粘贴")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }

            // Toggle mode shortcut
            GroupBox("切换录音") {
                HStack {
                    Text("快捷键：")
                    Picker("", selection: $selectedToggle) {
                        ForEach(KeyMonitor.ToggleKey.allCases) { key in
                            Text(key.rawValue).tag(key)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 160)
                    .onChange(of: selectedToggle) { newValue in
                        UserDefaults.standard.set(newValue.rawValue, forKey: "whisperkey_toggle")
                    }
                }
                .padding(.vertical, 4)
                Text("按一次开始录音，再按一次停止并转写")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
        }
        .padding(30)
        .frame(width: 380, height: 300)
    }
}
