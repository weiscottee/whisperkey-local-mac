import Cocoa
import SwiftUI
import Combine
import UserNotifications

enum RecordingMode {
    case hold        // Hold modifier key, release to stop → transcribe → paste
    case longToggle  // Modifier+Space to start, again to stop → transcribe → copy to clipboard
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarItem: NSStatusItem!
    var popover: NSPopover!
    var keyMonitor: KeyMonitor!
    var recorder: AudioRecorder!
    var cancellables = Set<AnyCancellable>()
    private var indicatorWindow: RecordingIndicatorWindow!
    private var currentMode: RecordingMode = .hold

    private let log = ErrorLogger.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        log.info("WhisperKey launched", module: "AppDelegate")

        // ── Accessibility permission check ──
        checkAccessibilityPermission()

        // ── Request notification permission ──
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error {
                self.log.warn("Notification permission error: \(error.localizedDescription)", module: "AppDelegate")
            } else {
                self.log.info("Notification permission: \(granted ? "granted" : "denied")", module: "AppDelegate")
            }
        }

        // ── Status bar icon ──
        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusBarItem.button {
            button.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "WhisperKey")
            button.action = #selector(togglePopover)
        }

        // ── Popover ──
        let popover = NSPopover()
        popover.contentSize = NSSize(width: 320, height: 400)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: StatusView())
        self.popover = popover

        // ── Recording indicator ──
        indicatorWindow = RecordingIndicatorWindow()

        // ── Audio recorder ──
        recorder = AudioRecorder()
        recorder.onAutoStop = { [weak self] reason in
            DispatchQueue.main.async {
                self?.stopAndTranscribe()
            }
        }
        recorder.onMeteringUpdate = { [weak self] db in
            self?.indicatorWindow.updateVolume(db)
        }
        recorder.onElapsedUpdate = { [weak self] seconds in
            DispatchQueue.main.async {
                self?.indicatorWindow.updateElapsed(seconds)
            }
        }

        // ── Global key monitor ──
        keyMonitor = KeyMonitor()
        keyMonitor.onKeyDown = { [weak self] in
            DispatchQueue.main.async {
                self?.startHoldRecording()
            }
        }
        keyMonitor.onKeyUp = { [weak self] in
            DispatchQueue.main.async {
                self?.stopAndTranscribe()
            }
        }
        keyMonitor.onToggle = { [weak self] in
            DispatchQueue.main.async {
                self?.handleToggle()
            }
        }
        keyMonitor.start()

        // Hide dock icon — this is a menu bar only app
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        log.info("WhisperKey terminating", module: "AppDelegate")
    }

    // MARK: - Accessibility Permission

    private func checkAccessibilityPermission() {
        let trusted = AXIsProcessTrustedWithOptions(
            [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): false] as CFDictionary
        )
        if trusted {
            log.info("Accessibility permission: granted", module: "AppDelegate")
        } else {
            log.warn("Accessibility permission: NOT granted", module: "AppDelegate")
            showAccessibilityAlert()
        }
    }

    private func showAccessibilityAlert() {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "需要辅助功能权限"
            alert.informativeText = "WhisperKey 需要「辅助功能」权限才能模拟粘贴操作。请在系统设置中授权。"
            alert.alertStyle = .warning
            alert.addButton(withTitle: "打开系统设置")
            alert.addButton(withTitle: "稍后")

            if alert.runModal() == .alertFirstButtonReturn {
                let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                NSWorkspace.shared.open(url)
            }
        }
    }

    // MARK: - Popover

    @objc func togglePopover() {
        guard let button = statusBarItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    // MARK: - Hold-to-record mode

    func startHoldRecording() {
        guard keyMonitor.state == .idle else {
            log.warn("startHoldRecording ignored — state is \(keyMonitor.state)", module: "AppDelegate")
            return
        }
        currentMode = .hold
        keyMonitor.transitionTo(.recording)
        updateIcon(recording: true)
        recorder.maxDuration = 120
        recorder.silenceAutoStopEnabled = true
        indicatorWindow.showAtBottomCenter()
        recorder.start()
    }

    // MARK: - Long toggle recording mode

    func startLongRecording() {
        currentMode = .longToggle
        keyMonitor.transitionTo(.recording)
        updateIcon(recording: true)
        recorder.maxDuration = 300
        recorder.silenceAutoStopEnabled = false
        indicatorWindow.showAtBottomCenter()
        recorder.start()
        log.info("Long recording started (5 min max)", module: "AppDelegate")
    }

    func cancelAndSwitchToToggle() {
        log.info("Cancelling hold recording, switching to long toggle mode", module: "AppDelegate")
        recorder.stop()
        if let url = recorder.recordedFileURL {
            try? FileManager.default.removeItem(at: url)
        }
        keyMonitor.transitionTo(.idle)
        updateIcon(recording: false)
        indicatorWindow.hide()
        startLongRecording()
    }

    func handleToggle() {
        switch keyMonitor.state {
        case .idle:
            startLongRecording()
        case .recording:
            if currentMode == .hold {
                cancelAndSwitchToToggle()
            } else {
                stopAndTranscribe()
            }
        case .processing:
            log.warn("Toggle ignored — currently processing", module: "AppDelegate")
        }
    }

    // MARK: - Stop & transcribe (shared by both modes)

    func stopAndTranscribe() {
        guard keyMonitor.state == .recording else {
            log.warn("stopAndTranscribe ignored — state is \(keyMonitor.state)", module: "AppDelegate")
            return
        }

        let mode = currentMode

        recorder.stop()
        updateIcon(recording: false)
        indicatorWindow.hide()

        guard let url = recorder.recordedFileURL else {
            log.warn("No recorded file URL", module: "AppDelegate")
            keyMonitor.transitionTo(.idle)
            return
        }

        if recorder.wasSilent {
            log.info("Skipping transcription — recording was silent", module: "AppDelegate")
            keyMonitor.transitionTo(.idle)
            return
        }

        keyMonitor.transitionTo(.processing)
        updateIcon(processing: true)

        Task {
            do {
                let prompt = UserDefaults.standard.string(forKey: "whisperkey_prompt")
                let text = try await WhisperService.transcribe(fileURL: url, prompt: prompt)
                await MainActor.run {
                    updateIcon(processing: false)
                    HistoryManager.shared.add(text)

                    switch mode {
                    case .hold:
                        PasteSimulator.pasteWithRestore(text)
                    case .longToggle:
                        ClipboardHelper.copy(text)
                        showNotification(title: "WhisperKey", body: "已复制到剪贴板（\(text.count)字）")
                    }

                    keyMonitor.transitionTo(.idle)
                }
            } catch {
                await MainActor.run {
                    updateIcon(processing: false)
                    keyMonitor.transitionTo(.idle)
                    log.error("Transcription failed: \(error.localizedDescription)", module: "AppDelegate")
                    showNotification(title: "识别失败", body: error.localizedDescription)
                }
            }
        }
    }

    func updateIcon(recording: Bool = false, processing: Bool = false) {
        let name: String
        if recording {
            name = "mic.circle.fill"
        } else if processing {
            name = "ellipsis.circle"
        } else {
            name = "mic.fill"
        }
        statusBarItem.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "WhisperKey")
    }

    func showNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                self.log.error("Failed to deliver notification: \(error.localizedDescription)", module: "AppDelegate")
            }
        }
    }
}
