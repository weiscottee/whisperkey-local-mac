import AppKit

enum ClipboardHelper {

    /// Represents a snapshot of all pasteboard items for backup / restore.
    struct Backup {
        let items: [[NSPasteboard.PasteboardType: Data]]
    }

    // MARK: - Backup & Restore

    /// Saves every item (and every type within each item) currently on the general pasteboard.
    static func backupClipboard() -> Backup {
        let pb = NSPasteboard.general
        var snapshot: [[NSPasteboard.PasteboardType: Data]] = []

        guard let items = pb.pasteboardItems else { return Backup(items: []) }

        for item in items {
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            snapshot.append(dict)
        }
        return Backup(items: snapshot)
    }

    /// Restores a previously saved backup to the general pasteboard.
    static func restoreClipboard(_ backup: Backup) {
        let pb = NSPasteboard.general
        pb.clearContents()

        for dict in backup.items {
            let item = NSPasteboardItem()
            for (type, data) in dict {
                item.setData(data, forType: type)
            }
            pb.writeObjects([item])
        }
    }

    // MARK: - Copy

    static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }
}
