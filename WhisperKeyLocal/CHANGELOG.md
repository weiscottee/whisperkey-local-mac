# WhisperKeyLocal 变更日志

## 2026-04-01 — 新增长录音模式 + Bug 修复

### 新功能：长录音（Toggle）模式

**需求背景：** 审阅 AI 文章时需要边看边说，持续数分钟，原有"按住即录"模式不适用。

**操作方式：**
- 右 Alt + 空格 → 开始长录音（屏幕底部中间显示麦克风+计时器）
- 再按右 Alt + 空格 → 停止 → 自动转写 → 复制到剪贴板 → 系统通知
- 最长 5 分钟，不会被静音自动打断
- 原有"按住右 Alt 说话"模式不变

**改动文件（6个）：**

| 文件 | 改动 |
|------|------|
| `KeyMonitor.swift` | 新增 keyDown 监听检测 Space，`onToggle` 回调，`spaceTriggeredToggle` 防冲突，`isARepeat` 过滤防双触发 |
| `AudioRecorder.swift` | `maxDuration` 改为可配置 var，新增 `silenceAutoStopEnabled`，新增 `onElapsedUpdate` 计时回调，`onTimeout` → `onAutoStop(reason)` |
| `RecordingIndicatorWindow.swift` | 重写 UI：麦克风图标+MM:SS 计时器+音量条，固定屏幕底部居中（不再跟光标） |
| `AppDelegate.swift` | `RecordingMode` 枚举，hold/longToggle 双流程，`cancelAndSwitchToToggle()` 处理同键冲突，通知迁移到 `UNUserNotificationCenter` |
| `PasteSimulator.swift` | `NSUserNotification`（已废弃）→ `UNUserNotificationCenter` |
| `StatusView.swift` | 操作说明加了长录音模式描述 |

---

### 中途踩的坑（按时间顺序）

#### 坑 1：改错项目！
- **现象：** 改了 `WhisperKey/`（用 OpenAI API 的旧版），不是 `WhisperKeyLocal/`（用本地 whisper server 的版本）
- **后果：** 启动了错误的 app，调用远程 API 导致速度变慢
- **教训：** **永远只改 WhisperKeyLocal**，bundle ID 是 `com.whisperkey.local`，构建路径 `build/Release/WhisperKey.app`

#### 坑 2：Toggle 的 device mask 在 keyDown 事件里不存在
- **现象：** 按修饰键+空格，toggle 完全不触发
- **原因：** `handleToggleKey` 用 `NX_DEVICERCTLKEYMASK` 等设备级 mask 检查 keyDown 事件的 modifierFlags。但 keyDown 事件**只包含高层级 flag**（`.control`/`.option`/`.command`），不包含设备级 mask
- **解法：** 改用 `event.modifierFlags.contains(.option)` 等高层级检查

#### 坑 3：Space 键重复导致秒停
- **现象：** 按修饰键+空格激活 toggle 后，如果 Space 有键盘重复，第二次 repeat 会立刻停止刚开始的长录音
- **解法：** `handleToggleKey` 加 `guard !event.isARepeat`

#### 坑 4：辅助功能权限 — keyDown 监听的前提
- **现象：** flagsChanged（修饰键）能收到，但 keyDown（空格）收不到，debug 日志完全空
- **原因：** macOS 的 global keyDown monitor **必须有辅助功能权限**，flagsChanged 不需要
- **解法：** 系统设置 → 隐私与安全性 → 辅助功能 → 打开 WhisperKey

#### 坑 5：每次重新编译都要重新授权
- **现象：** 刚授权好能用，重新 build 后又不行了
- **原因：** macOS 检测到二进制变化，自动撤销辅助功能权限
- **解法：** 每次 build 后去辅助功能设置把 WhisperKey 的开关关了再开

#### 坑 6：Option+Space 被系统输入法切换截走
- **现象：** 按右 Alt+空格，app 完全收不到 keyDown 事件
- **原因：** macOS 默认用 Option+Space 切换输入法，系统先消费了
- **解法：** 确保辅助功能权限已授权后 global monitor 可以收到事件（授权后不再被截）

#### 坑 7：UserDefaults 域名搞错
- **现象：** `defaults write` 修改 toggle 设置后不生效
- **原因：** 用了 `com.whisperkey.app`，实际 bundle ID 是 `com.whisperkey.local`
- **解法：** `defaults write com.whisperkey.local whisperkey_toggle "Right Option + Space"`

---

### 当前配置

| 项目 | 值 |
|------|-----|
| Bundle ID | `com.whisperkey.local` |
| 按住录音 | Right Option（右 Alt） |
| Toggle 长录音 | Right Option + Space（右 Alt + 空格） |
| 长录音上限 | 5 分钟（300 秒） |
| 转写服务 | 本地 whisper server `127.0.0.1:8178` |
| 构建路径 | `build/Release/WhisperKey.app` |
| 构建命令 | `xcodebuild -project WhisperKeyLocal.xcodeproj -target WhisperKey build` |
| 日志路径 | `~/Library/Logs/WhisperKey/whisperkey.log` |
