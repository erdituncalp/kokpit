import Foundation

/// Terminal sekmelerinin son çıktısı. Uygulama yeniden açılınca salt okunur olarak geri gösterilir; süreç geri gelmez.
/// Dosyalar yalnızca bu Mac'te, kullanıcıya özel izinle durur ve sekme kapanınca silinir.
@MainActor
enum Scrollback {
    nonisolated static let maxLines = 1500

    static var directory: URL {
        WorkspaceStore.defaultFileURL.deletingLastPathComponent().appending(path: "scrollback")
    }

    static func file(for id: Session.ID, in directory: URL = directory) -> URL {
        directory.appending(path: "\(id.uuidString).txt")
    }

    /// Sondaki boş satırları atar ve son `maxLines` satırı bırakır.
    nonisolated static func trim(_ text: String, maxLines: Int = maxLines) -> String {
        // "\r\n" Swift'te tek karakterdir; satırlar her tür satır sonundan bölünür.
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { line in
            var line = line
            while line.last == " " { line.removeLast() }
            return line
        }
        while lines.last?.isEmpty == true { lines.removeLast() }
        return lines.suffix(maxLines).joined(separator: "\n")
    }

    static func save(_ text: String, for id: Session.ID, in directory: URL = directory) {
        let trimmed = trim(text)
        let file = file(for: id, in: directory)
        guard !trimmed.isEmpty else {
            remove(id, in: directory)
            return
        }
        try? PrivateFile.write(Data(trimmed.utf8), to: file, privateDirectory: true)
    }

    static func load(_ id: Session.ID, in directory: URL = directory) -> String? {
        guard let data = PrivateFile.read(file(for: id, in: directory)), !data.isEmpty else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func remove(_ id: Session.ID, in directory: URL = directory) {
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return }
        defer { close(fd) }
        unlinkat(fd, file(for: id, in: directory).lastPathComponent, 0)
    }

    @discardableResult
    static func removeAll(in directory: URL = directory) -> Bool {
        do {
            try FileManager.default.removeItem(at: directory)
            return true
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return true
        } catch { return false }
    }
}
