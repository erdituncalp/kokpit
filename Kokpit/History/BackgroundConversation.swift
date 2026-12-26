import Darwin
import Foundation

/// Claude Code'un arka plana aldığı konuşmalar. Kokpit kapanınca da sürerler; Claude süren bir konuşmayı `--resume` ile
/// ikinci kez açmaz, `claude attach <iş kimliği>` ister. Hiçbir şey yazmaz.
enum BackgroundConversation {
    /// Claude Code'un hesap klasöründeki `sessions/<süreç>.json` kaydı.
    private struct Record: Decodable {
        let pid: Int32
        let kind: String
        let sessionId: String
        let jobId: String?
        let procStart: String?
    }

    /// Konuşma arka planda sürüyorsa iş kimliği.
    static func job(of conversationID: String, configDir: String?, home: URL = FileManager.default.homeDirectoryForCurrentUser,
                    started: (Int32) -> Date? = processStart) -> String? {
        let base = configDir.map { URL(filePath: $0) } ?? home.appending(path: ".claude")
        let files = (try? FileManager.default.contentsOfDirectory(at: base.appending(path: "sessions"), includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file), let record = try? JSONDecoder().decode(Record.self, from: data),
                  record.kind == "bg", record.sessionId.lowercased() == conversationID.lowercased(),
                  let job = record.jobId, isJobID(job), isRunning(record, started: started) else { continue }
            return job
        }
        return nil
    }

    /// Kayıt, süreç zorla kapanınca geride kalabilir ve numarası başka bir programa geçmiş olabilir; başlangıç anı da tutmalı.
    private static func isRunning(_ record: Record, started: (Int32) -> Date?) -> Bool {
        guard let actual = started(record.pid), let text = record.procStart, let expected = startFormat.date(from: text) else { return false }
        return abs(actual.timeIntervalSince(expected)) < 2
    }

    /// Kimlik komut satırına geçer; "-" ile başlayan bir değer seçenek sanılırdı.
    private static func isJobID(_ text: String) -> Bool {
        !text.isEmpty && !text.hasPrefix("-") && text.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-") }
    }

    private static let startFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter
    }()

    static func processStart(_ pid: Int32) -> Date? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard pid > 0, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec))
    }
}
