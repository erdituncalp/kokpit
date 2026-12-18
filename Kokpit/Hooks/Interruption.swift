import Foundation

/// Kullanıcının Esc ile kestiği turlar. Claude Code bu durumda hook çalıştırmaz; tek iz konuşma kaydındaki satırdır.
/// Okunmazsa sekme "çalışıyor" görünmeye devam eder.
enum Interruption {
    static let marker = "[Request interrupted by user"

    /// Kaydın son iletisi kesinti satırıysa onun tarihi. Yalnızca dosyanın sonu okunur.
    static func last(in file: URL, tail: Int = 64 * 1024) -> Date? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        let start = size > UInt64(tail) ? size - UInt64(tail) : 0
        guard (try? handle.seek(toOffset: start)) != nil, let data = try? handle.readToEnd() else { return nil }
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n").reversed() {
            if line.contains(#""isSidechain":true"#) { continue }
            guard line.contains(#""type":"assistant""#) || line.contains(#""type":"user""#) else { continue }
            guard line.contains(marker), let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  object["type"] as? String == "user", isMarker((object["message"] as? [String: Any])?["content"]),
                  let stamp = object["timestamp"] as? String else { return nil }
            return (try? Date(stamp, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)))
                ?? (try? Date(stamp, strategy: .iso8601))
        }
        return nil
    }

    private static func isMarker(_ content: Any?) -> Bool {
        if let text = content as? String { return text.hasPrefix(marker) }
        return (content as? [[String: Any]])?.contains { ($0["text"] as? String)?.hasPrefix(marker) == true } ?? false
    }
}
