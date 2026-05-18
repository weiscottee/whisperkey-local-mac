import Cocoa

class KeyMonitor {
    var onKeyDown: (() -> Void)?
    var onKeyUp: (() -> Void)?
    var onToggle: (() -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var isKeyDown = false
    private var spaceTriggeredToggle = false
    private let log = ErrorLogger.shared

    // MARK: - Configurable hold-to-record shortcut

    enum ShortcutKey: String, CaseIterable, Identifiable {
        case rightControl = "Right Control"
        case rightOption  = "Right Option"
        case rightCommand = "Right Command"
        case fn           = "Fn"

        var id: String { rawValue }

        var keyCode: UInt16 {
            switch self {
            case .rightControl: return 62
            case .rightOption:  return 61
            case .rightCommand: return 54
            case .fn:           return 63
            }
        }

        var deviceMask: UInt {
            switch self {
            case .rightControl: return UInt(NX_DEVICERCTLKEYMASK)
            case .rightOption:  return UInt(NX_DEVICERALTKEYMASK)
            case .rightCommand: return UInt(NX_DEVICERCMDKEYMASK)
            case .fn:           return 0
            }
        }
    }

    var shortcutKey: ShortcutKey {
        get {
            if let raw = UserDefaults.standard.string(forKey: "whisperkey_shortcut"),
               let key = ShortcutKey(rawValue: raw) {
                return key
            }
            return .rightOption
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "whisperkey_shortcut")
            log.info("Shortcut changed to \(newValue.rawValue)", module: "KeyMonitor")
        }
    }

    // MARK: - Configurable toggle shortcut

    enum ToggleKey: String, CaseIterable, Identifiable {
        case rightCmdSpace    = "Right Cmd + Space"
        case rightOptSpace    = "Right Option + Space"
        case rightCtrlSpace   = "Right Control + Space"
        case fnSpace          = "Fn + Space"

        var id: String { rawValue }

        /// The keyCode for the non-modifier key (Space = 49)
        var keyCode: UInt16 { 49 }

        /// The modifier mask to check
        var modifierMask: UInt {
            switch self {
            case .rightCmdSpace:  return UInt(NX_DEVICERCMDKEYMASK)
            case .rightOptSpace:  return UInt(NX_DEVICERALTKEYMASK)
            case .rightCtrlSpace: return UInt(NX_DEVICERCTLKEYMASK)
            case .fnSpace:        return 0 // special handling
            }
        }
    }

    var toggleKey: ToggleKey {
        get {
            if let raw = UserDefaults.standard.string(forKey: "whisperkey_toggle"),
               let key = ToggleKey(rawValue: raw) {
                return key
            }
            return .rightOptSpace
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "whisperkey_toggle")
            log.info("Toggle shortcut changed to \(newValue.rawValue)", module: "KeyMonitor")
        }
    }

    // MARK: - Recording state machine

    enum RecordingState {
        case idle, recording, processing
    }

    private(set) var state: RecordingState = .idle

    func transitionTo(_ newState: RecordingState) {
        log.debug("State: \(state) → \(newState)", module: "KeyMonitor")
        state = newState
    }

    // MARK: - Start / Stop

    func start() {
        log.info("KeyMonitor started, hold=\(shortcutKey.rawValue), toggle=\(toggleKey.rawValue)", module: "KeyMonitor")

        // Hold-to-record: modifier key monitor
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlags(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlags(event)
            return event
        }

        // Toggle mode: modifier + Space
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleToggleKey(event)
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleToggleKey(event)
            return event
        }
    }

    private func handleToggleKey(_ event: NSEvent) {
        let tk = toggleKey
        guard event.keyCode == tk.keyCode else { return }

        // Ignore key repeat — prevents accidental double-toggle
        guard !event.isARepeat else { return }

        // Use high-level modifier flags for keyDown events
        // (device-specific NX_DEVICE*KEYMASK is NOT present in keyDown events)
        let matched: Bool
        switch tk {
        case .rightCmdSpace:    matched = event.modifierFlags.contains(.command)
        case .rightOptSpace:    matched = event.modifierFlags.contains(.option)
        case .rightCtrlSpace:   matched = event.modifierFlags.contains(.control)
        case .fnSpace:          matched = event.modifierFlags.contains(.function)
        }

        guard matched else { return }

        log.info("Toggle shortcut pressed (\(tk.rawValue))", module: "KeyMonitor")
        spaceTriggeredToggle = true
        onToggle?()
    }

    private func handleFlags(_ event: NSEvent) {
        let key = shortcutKey

        guard event.keyCode == key.keyCode else { return }

        let pressed: Bool
        if key == .fn {
            pressed = event.modifierFlags.contains(.function)
        } else {
            let rawFlags = UInt(event.modifierFlags.rawValue)
            pressed = (rawFlags & key.deviceMask) != 0
        }

        if pressed && !isKeyDown {
            guard state == .idle else {
                log.warn("Key press ignored — currently in \(state) state", module: "KeyMonitor")
                return
            }
            isKeyDown = true
            spaceTriggeredToggle = false
            log.info("Shortcut key pressed", module: "KeyMonitor")
            onKeyDown?()
        } else if !pressed && isKeyDown {
            isKeyDown = false
            if spaceTriggeredToggle {
                log.info("Shortcut key released (toggle active, suppressing onKeyUp)", module: "KeyMonitor")
                spaceTriggeredToggle = false
            } else {
                log.info("Shortcut key released", module: "KeyMonitor")
                onKeyUp?()
            }
        }
    }

    func stop() {
        if let m = globalMonitor { NSEvent.removeMonitor(m) }
        if let m = localMonitor { NSEvent.removeMonitor(m) }
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m) }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m) }
        globalMonitor = nil
        localMonitor = nil
        globalKeyMonitor = nil
        localKeyMonitor = nil
        log.info("KeyMonitor stopped", module: "KeyMonitor")
    }

    deinit {
        stop()
    }
}
