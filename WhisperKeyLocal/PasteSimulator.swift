import Foundation
import CoreGraphics
import AppKit
import UserNotifications

enum PasteSimulator {

    private static let log = ErrorLogger.shared

    /// Pastes `text` at the current cursor position while preserving the user's clipboard.
    ///
    /// Flow:
    /// 1. Backup current clipboard
    /// 2. Write transcribed text to clipboard
    /// 3. Simulate Cmd+V
    /// 4. After 0.3 s restore the original clipboard
    static func pasteWithRestore(_ text: String) {
        let backup = ClipboardHelper.backupClipboard()
        log.info("Clipboard backed up (\(backup.items.count) items)", module: "PasteSimulator")

        ClipboardHelper.copy(text)
        log.info("Transcribed text written to clipboard (\(text.count) chars)", module: "PasteSimulator")

        // Simulate Cmd+V after a short delay so the clipboard data is ready
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            simulateCmdV()
            log.info("Cmd+V simulated", module: "PasteSimulator")

            // Restore original clipboard after paste has been consumed
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                ClipboardHelper.restoreClipboard(backup)
                log.info("Clipboard restored", module: "PasteSimulator")
            }
        }
    }

    /// Legacy paste (no clipboard management). Used by history item tap.
    static func paste() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            simulateCmdV()
            log.debug("Cmd+V simulated (legacy paste)", module: "PasteSimulator")
        }
    }

    // MARK: - Private

    private static func simulateCmdV() {
        let src = CGEventSource(stateID: .combinedSessionState)

        guard let keyDown = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: true),
              let keyUp   = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: false) else {
            log.error("Failed to create CGEvent for Cmd+V", module: "PasteSimulator")
            showPasteFailedNotification()
            return
        }

        keyDown.flags = .maskCommand
        keyDown.post(tap: .cgSessionEventTap)

        keyUp.flags = .maskCommand
        keyUp.post(tap: .cgSessionEventTap)
    }

    private static func showPasteFailedNotification() {
        let content = UNMutableNotificationContent()
        content.title = "粘贴失败"
        content.body = "无法模拟 Cmd+V，请手动粘贴 (Cmd+V)"
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
