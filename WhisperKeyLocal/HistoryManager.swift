import Foundation

class HistoryManager: ObservableObject {
    static let shared = HistoryManager()

    private let key = "whisperkey_history"
    private let maxItems = 100

    @Published var items: [String] = []

    /// Local text file for all transcriptions
    let historyFile: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/WhisperKey")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("transcriptions.txt")
    }()

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            items = decoded
        }
    }

    func add(_ text: String) {
        items.insert(text, at: 0)
        if items.count > maxItems { items = Array(items.prefix(maxItems)) }
        save()
        appendToFile(text)
    }

    func clear() {
        items.removeAll()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func appendToFile(_ text: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let timestamp = formatter.string(from: Date())
        let line = "[\(timestamp)] \(text)\n"

        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: historyFile.path) {
                if let handle = try? FileHandle(forWritingTo: historyFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            } else {
                try? data.write(to: historyFile)
            }
        }
    }
}
