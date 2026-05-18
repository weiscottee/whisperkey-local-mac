import Foundation

/// Local logging system for WhisperKey.
/// Writes structured logs to ~/Library/Logs/WhisperKey/whisperkey.log
/// with automatic rotation (5 MB max, keeps 3 files).
final class ErrorLogger {
    static let shared = ErrorLogger()

    enum Level: String {
        case debug = "DEBUG"
        case info  = "INFO"
        case warn  = "WARN"
        case error = "ERROR"
    }

    private let logDir: URL
    private let logFile: URL
    private let maxFileSize: UInt64 = 5 * 1024 * 1024 // 5 MB
    private let maxRotatedFiles = 3
    private let queue = DispatchQueue(label: "com.whisperkey.logger", qos: .utility)
    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        logDir = home.appendingPathComponent("Library/Logs/WhisperKey")
        logFile = logDir.appendingPathComponent("whisperkey.log")

        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
    }

    // MARK: - Public API

    func debug(_ message: String, module: String = "App") {
        log(.debug, module: module, message: message)
    }

    func info(_ message: String, module: String = "App") {
        log(.info, module: module, message: message)
    }

    func warn(_ message: String, module: String = "App") {
        log(.warn, module: module, message: message)
    }

    func error(_ message: String, module: String = "App") {
        log(.error, module: module, message: message)
    }

    /// Returns the URL of the current log file (for opening in Finder / Console.app).
    var logFileURL: URL { logFile }

    // MARK: - Internal

    private func log(_ level: Level, module: String, message: String) {
        let timestamp = dateFormatter.string(from: Date())
        let line = "[\(timestamp)] [\(level.rawValue)] [\(module)] \(message)\n"

        #if DEBUG
        // Also print to Xcode console during development
        print(line, terminator: "")
        #endif

        queue.async { [weak self] in
            guard let self else { return }
            self.rotateIfNeeded()
            self.appendToFile(line)
        }
    }

    private func appendToFile(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }

        if FileManager.default.fileExists(atPath: logFile.path) {
            if let handle = try? FileHandle(forWritingTo: logFile) {
                handle.seekToEndOfFile()
                handle.write(data)
                handle.closeFile()
            }
        } else {
            try? data.write(to: logFile, options: .atomic)
        }
    }

    private func rotateIfNeeded() {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: logFile.path),
              let size = attrs[.size] as? UInt64,
              size >= maxFileSize else { return }

        let fm = FileManager.default

        // Remove oldest if at limit
        let oldest = logDir.appendingPathComponent("whisperkey.\(maxRotatedFiles).log")
        try? fm.removeItem(at: oldest)

        // Shift existing rotated files
        for i in stride(from: maxRotatedFiles - 1, through: 1, by: -1) {
            let src = logDir.appendingPathComponent("whisperkey.\(i).log")
            let dst = logDir.appendingPathComponent("whisperkey.\(i + 1).log")
            try? fm.moveItem(at: src, to: dst)
        }

        // Rotate current → .1
        let rotated = logDir.appendingPathComponent("whisperkey.1.log")
        try? fm.moveItem(at: logFile, to: rotated)
    }
}
