import Foundation

/// Bekleyen Claude sekmesinin ekranından soruyu ve numaralı seçenekleri çıkarır; telefon bunları düğme olarak gösterir.
/// Yalnızca ekrandaki metne bakar; bir şey bulamazsa ekranın son satırlarını soru metni olarak verir.
enum PromptReader {
    static func read(screen: String, maxLines: Int = 14) -> RemotePrompt? {
        let lines = screen.split(separator: "\n", omittingEmptySubsequences: false).map(clean)
        guard lines.contains(where: { !$0.isEmpty }) else { return nil }

        // Seçenekler alttan yukarı aranır: en alttaki "1." ile başlayan numaralı liste sorunun seçenekleridir.
        var found: [(index: Int, option: RemotePrompt.Option)] = []
        var index = lines.count - 1
        while index >= 0 {
            if let option = option(in: lines[index]) {
                if let last = found.last, Int(option.key) != (Int(last.option.key) ?? 0) - 1 {
                    // Numara sırası bozuldu: başka bir liste; alttaki tamamlanmadıysa bu yenisi denenir.
                    found = []
                }
                found.append((index, option))
                if option.key == "1" { break }
            } else if let last = found.last, last.index - index > 4 {
                found = []
            }
            index -= 1
        }
        if found.last?.option.key == "1", found.count >= 2, let first = found.last {
            let ordered = Array(found.reversed())
            var options = ordered.map(\.option)
            // Seçeneklerin arasındaki satırlar üsttekinin açıklaması ya da taşan adıdır.
            for position in ordered.indices.dropLast() {
                let between = lines[(ordered[position].index + 1)..<ordered[position + 1].index].filter { !$0.isEmpty && !isRule($0) }
                if !between.isEmpty { options[position].detail = between.joined(separator: " ") }
            }
            let selected = ordered.first { lines[$0.index].first.map { "❯›>".contains($0) } ?? false }?.option.key
            var text: [String] = []
            var above = first.index - 1
            while above >= 0, text.count < maxLines, !isRule(lines[above]) {
                text.insert(lines[above], at: 0)
                above -= 1
            }
            return RemotePrompt(text: trimmed(text), options: options, selected: selected)
        }
        var rest = lines.filter { !isRule($0) }
        while rest.last?.isEmpty == true { rest.removeLast() }
        return RemotePrompt(text: trimmed(Array(rest.suffix(maxLines))))
    }

    /// Sekmenin şu an ekranında duran soru; sekme beklemiyorsa ya da terminali yoksa `nil`.
    @MainActor static func current(for sessionID: Session.ID, in store: WorkspaceStore) -> RemotePrompt? {
        guard case .waiting = store.status(of: sessionID), let view = TerminalPane.views[sessionID] else { return nil }
        let screen = String(decoding: view.getBufferAsData(kind: .active), as: UTF8.self)
        let rows = TerminalPane.sizes[sessionID]?.rows ?? 50
        return read(screen: screen.split(separator: "\n", omittingEmptySubsequences: false).suffix(rows).joined(separator: "\n"))
            .map { AskedQuestion.merge(store.questions[sessionID] ?? [], into: $0) }
    }

    /// "❯ 1. Evet" ya da "2. Hayır" biçimindeki satır.
    static func option(in line: String) -> RemotePrompt.Option? {
        var rest = Substring(line)
        if let first = rest.first, first == "❯" || first == ">" || first == "›" { rest = rest.dropFirst().drop { $0 == " " } }
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        guard (1...2).contains(digits.count), rest.dropFirst(digits.count).hasPrefix(". ") else { return nil }
        var label = rest.dropFirst(digits.count + 2).trimmingCharacters(in: .whitespaces)
        var isChecked: Bool?
        for (mark, value) in [("[ ]", false), ("[x]", true), ("[✔]", true), ("[✓]", true), ("☐", false), ("☒", true), ("☑", true)] where label.hasPrefix(mark) {
            label = label.dropFirst(mark.count).trimmingCharacters(in: .whitespaces)
            isChecked = value
            break
        }
        return label.isEmpty ? nil : RemotePrompt.Option(key: String(digits), label: label, isChecked: isChecked)
    }

    /// Çerçeve çizgileri ve kenar boşlukları atılır.
    private static func clean(_ line: Substring) -> String {
        line.trimmingCharacters(in: CharacterSet(charactersIn: " \r\0\u{00A0}│┃|╭╮╰╯"))
    }

    private static func isRule(_ line: String) -> Bool {
        line.count >= 3 && line.allSatisfy { "─━═-╌".contains($0) }
    }

    private static func trimmed(_ lines: [String]) -> String {
        var lines = lines
        while lines.first?.isEmpty == true { lines.removeFirst() }
        while lines.last?.isEmpty == true { lines.removeLast() }
        // Art arda boş satırlar teke iner.
        var result: [String] = []
        for line in lines where !(line.isEmpty && result.last?.isEmpty == true) { result.append(line) }
        return result.joined(separator: "\n")
    }
}
