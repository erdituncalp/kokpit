import Foundation
import SwiftTerm

/// Claude Code'un giriş satırında soluk yazıyla gösterdiği önerilen istemi ekrandan okur. Öneri oturum kaydına
/// yazılmaz; yalnızca terminal ekranında durur. Kullanıcı yazmaya başladıysa (soluk olmayan yazı) öneri yok sayılır.
enum SuggestionReader {
    /// Ekrandaki bir hücre: yazısı ve soluk/ters çizilip çizilmediği.
    struct Cell: Equatable, Sendable {
        var text: String
        var isMuted = false
        /// Ters renkli hücre (Claude Code'un çizdiği imleç); soluk sayılmaz ama öneriyi de bozmaz.
        var isCursor = false
    }

    /// Giriş satırında görülen şey.
    enum Reading: Equatable, Sendable {
        /// Soluk yazıyla önerilen istem.
        case suggestion(String)
        /// Kullanıcının yazdığı (soluk olmayan) yazı.
        case typed
        /// Giriş satırı var ama boş (ya da yalnızca örnek ipucu gösteriyor).
        case empty
        /// Ekranda giriş satırı yok (soru, menü, başka bir ekran).
        case absent
    }

    static func read(rows: [[Cell]], maxLength: Int = 400) -> String? {
        if case .suggestion(let text) = reading(rows: rows, maxLength: maxLength) { return text }
        return nil
    }

    static func reading(rows: [[Cell]], maxLength: Int = 400) -> Reading {
        let texts = rows.map { $0.map(\.text).joined() }
        // Giriş satırı alttan aranır: "❯" ile başlar ve hemen üstünde ya da birkaç satır altında yatay çizgi (kutu kenarı)
        // vardır. Seçim menülerindeki "❯ 1. Evet" satırları numarayla başladığı için ayrılır.
        guard let start = texts.indices.reversed().first(where: { index in
            guard let first = marker(in: rows[index]) else { return false }
            let rest = rows[index][first...].map(\.text).joined().trimmingCharacters(in: .whitespaces)
            if let digit = rest.first, digit.isNumber, rest.drop(while: \.isNumber).hasPrefix(".") { return false }
            return (index > 0 && isEdge(texts[index - 1])) || texts[(index + 1)...].prefix(6).contains(where: isEdge)
        }), let first = marker(in: rows[start]) else { return .absent }
        var lines: [String] = []
        var index = start
        while index < rows.count, lines.count < 6, !isEdge(texts[index]) {
            // İlk satırda işaretten sonrası, devam satırlarında tamamı; kutu kenarları atılır.
            let cells = (index == start ? Array(rows[index][first...]) : rows[index]).filter { !"│┃".contains($0.text) }
            let visible = cells.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty && $0.text != "\0" }
            guard visible.allSatisfy({ $0.isMuted || $0.isCursor }) else { return .typed }
            let line = cells.map { $0.text == "\0" ? "" : $0.text }.joined().trimmingCharacters(in: .whitespaces)
            if line.isEmpty { break }
            lines.append(line)
            index += 1
        }
        let text = lines.joined(separator: " ")
        // Boş girişte gösterilen örnekler ("Try "…"") öneri değildir.
        guard text.count >= 2, text.count <= maxLength, !text.hasPrefix("Try \""), text.contains(where: \.isLetter) else { return .empty }
        return .suggestion(text)
    }

    /// Saklanan önerinin yeni okumadan sonraki hali: giriş satırı boşsa ya da yazı yazılmışsa öneri kalkmıştır; giriş
    /// satırı ekranda yoksa (geçici başka bir ekran) son görülen korunur, soru bekleniyorsa gösterilmez.
    static func next(cached: String?, reading: Reading, isWaiting: Bool) -> String? {
        switch reading {
        case .suggestion(let text): text
        case .typed, .empty: nil
        case .absent: isWaiting ? nil : cached
        }
    }

    /// "❯" işaretinden sonraki ilk hücrenin sırası.
    private static func marker(in row: [Cell]) -> Int? {
        guard let index = row.firstIndex(where: { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty && !"│┃\0".contains($0.text) }),
              row[index].text == "❯" || row[index].text == ">" else { return nil }
        return index + 1
    }

    private static func isEdge(_ line: String) -> Bool {
        // Çizginin içine yazı gömülmüş olabilir; satırın büyük kısmı çizgiyse kenardır.
        let visible = line.filter { !" \0╭╮╰╯".contains($0) }
        let rules = visible.filter { "─━═╌┄".contains($0) }.count
        return rules >= 8 && rules * 10 >= visible.count * 7
    }

    /// Soluk yazı: soluk stili ya da gri bir ön plan rengi.
    static func isMuted(_ attribute: Attribute) -> Bool {
        if attribute.style.contains(.dim) { return true }
        switch attribute.fg {
        case .ansi256(let code):
            return code == 8 || (236...252).contains(code)
        case .trueColor(let red, let green, let blue):
            let low = min(red, green, blue), high = max(red, green, blue)
            return high - low < 36 && (40...215).contains(Int(low) / 2 + Int(high) / 2)
        default:
            return false
        }
    }

    /// Sekmenin ekranındaki giriş satırını okur.
    @MainActor static func reading(of view: KokpitTerminalView, sessionID: Session.ID, note: String) -> Reading {
        guard let snapshot = view.terminalContentSnapshot(region: .viewport) else { return .absent }
        let result = reading(rows: snapshot.rows.map { row in
            row.cells.map { Cell(text: $0.text.isEmpty ? " " : $0.text, isMuted: isMuted($0.attribute), isCursor: $0.attribute.style.contains(.inverse)) }
        })
        if UserDefaults.standard.bool(forKey: "debugSuggestion") { dump(snapshot, result: "\(result)  \(note)", sessionID: sessionID) }
        return result
    }

    /// Tanılama (yalnızca `debugSuggestion` ayarı açıkken): ekranın son satırlarını ve yazı stillerini geçici bir dosyaya
    /// yazar; öneri okunamadığında giriş satırının gerçekte nasıl çizildiğini görmek için.
    @MainActor private static func dump(_ snapshot: TerminalContentSnapshot, result: String, sessionID: Session.ID) {
        var lines = ["sonuc: \(result)  boyut: \(snapshot.dimensions.cols)x\(snapshot.dimensions.rows)  imlec: \(snapshot.cursorRow),\(snapshot.cursorColumn)"]
        for row in snapshot.rows.suffix(14) {
            lines.append("| " + row.cells.map { $0.text.isEmpty ? " " : $0.text }.joined())
            // Aynı stildeki ardışık hücreler tek parça olarak yazılır.
            var runs: [String] = []
            var start = 0
            for index in 1...max(row.cells.count, 1) where index == row.cells.count || row.cells[index].attribute != row.cells[start].attribute {
                guard start < row.cells.count else { break }
                let text = row.cells[start..<index].map(\.text).joined()
                if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                    let attribute = row.cells[start].attribute
                    runs.append("[\(start)-\(index - 1) fg=\(attribute.fg) stil=\(attribute.style.rawValue) soluk=\(isMuted(attribute))]")
                }
                start = index
            }
            if !runs.isEmpty { lines.append("    " + runs.joined(separator: " ")) }
        }
        let file = FileManager.default.temporaryDirectory.appending(path: "kokpit-suggestion-\(sessionID.uuidString.prefix(8)).txt")
        try? Data(lines.joined(separator: "\n").utf8).write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path(percentEncoded: false))
    }
}
