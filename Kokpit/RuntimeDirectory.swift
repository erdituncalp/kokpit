import Foundation

/// Çalışma süresince gereken dosyalar: hook ayarı ve olayları, MCP ayarları, telefona akan terminal çıktısı.
/// Geçici klasörde tutulmaz: macOS orada üç gündür okunmayan dosyaları siler ve günlerce açık kalan uygulamanın
/// sekmeleri durum bildirmez olurdu.
enum RuntimeDirectory {
    static func make(beside workspace: URL, pid: Int32 = ProcessInfo.processInfo.processIdentifier) -> URL {
        let root = workspace.deletingLastPathComponent().appending(path: "run")
        removeStale(in: root)
        let directory = root.appending(path: "\(pid)")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return directory
    }

    /// Claude'a yolu verilen dosyaların (hook ve MCP ayarları) yeri. Açılışlar arasında aynı kalır: Claude'un arka plana
    /// aldığı konuşma Kokpit kapanınca da sürer ve yeniden başlarken aynı yolları okur.
    /// Klasör tek bir uygulamanındır; aynı çalışma alanını açan ikinci uygulama kendi `fallback` klasörünü kullanır.
    static func claimShared(beside workspace: URL, fallback: URL) -> URL {
        let directory = workspace.deletingLastPathComponent().appending(path: "run/shared")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Kilit süreç bitince kendiliğinden kalkar. Sekmelerde başlayan programlara geçmemesi için O_CLOEXEC.
        let lock = open(directory.appending(path: "lock").path(percentEncoded: false), O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard lock >= 0 else { return fallback }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            close(lock)
            return fallback
        }
        return directory
    }

    /// Kapanmış uygulamalardan kalan klasörleri siler. Yalnızca adı süreç numarası olan ve o süreci artık yaşamayanlar.
    static func removeStale(in root: URL) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false))) ?? [] {
            guard let pid = Int32(name), pid > 0, kill(pid, 0) != 0, errno == ESRCH else { continue }
            try? FileManager.default.removeItem(at: root.appending(path: name))
        }
    }
}
