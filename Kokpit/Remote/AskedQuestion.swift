import Foundation

/// Claude'un seçenekli sorusu (AskUserQuestion), konuşma kaydında yazdığı haliyle. Ekrandan okunan metinde sekme
/// başlıkları, kesik satırlar ve yarım yazılar karıştığı için kart bundan çizilir; ekran yalnızca hangi sorunun açık
/// olduğunu söyler.
struct AskedQuestion: Equatable, Sendable {
    struct Option: Equatable, Sendable {
        var label: String
        var detail: String?
    }

    var text: String
    var header: String?
    var options: [Option]
    var isMultiple = false

    /// Kaydın sonundaki, henüz yanıtlanmamış soru çağrısının soruları.
    static func pending(in file: URL, tail: Int = 256 * 1024) -> [AskedQuestion] {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return [] }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return [] }
        let start = size > UInt64(tail) ? size - UInt64(tail) : 0
        guard (try? handle.seek(toOffset: start)) != nil, let data = try? handle.readToEnd() else { return [] }
        var answered: Set<String> = []
        for line in data.split(separator: 0x0A).reversed() {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any], object["isSidechain"] as? Bool != true,
                  let content = (object["message"] as? [String: Any])?["content"] as? [[String: Any]] else { continue }
            for item in content.reversed() {
                if item["type"] as? String == "tool_result", let id = item["tool_use_id"] as? String { answered.insert(id) }
                guard item["type"] as? String == "tool_use", item["name"] as? String == "AskUserQuestion" else { continue }
                if let id = item["id"] as? String, answered.contains(id) { return [] }
                return parse(item["input"] as? [String: Any] ?? [:])
            }
        }
        return []
    }

    static func parse(_ input: [String: Any]) -> [AskedQuestion] {
        (input["questions"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let text = raw["question"] as? String else { return nil }
            let options = (raw["options"] as? [[String: Any]] ?? []).compactMap { option in
                (option["label"] as? String).map { Option(label: $0, detail: (option["description"] as? String).flatMap { $0.isEmpty ? nil : $0 }) }
            }
            return options.isEmpty ? nil : AskedQuestion(text: text, header: raw["header"] as? String, options: options, isMultiple: raw["multiSelect"] as? Bool ?? false)
        }
    }

    /// Ekrandan okunan soruyu kayıttaki karşılığıyla değiştirir. Ekrandaki seçenekler kayıttakilerle örtüşmüyorsa (ör.
    /// "Yanıtları gönder" adımı) ekrandan okunan olduğu gibi kalır: düğmeler yanlış tuşa bağlanmasın.
    static func merge(_ questions: [AskedQuestion], into prompt: RemotePrompt) -> RemotePrompt {
        func compact(_ text: String) -> String { text.filter { !$0.isWhitespace } }
        let screen = compact(prompt.text)
        for (index, question) in questions.enumerated() where prompt.options.count >= question.options.count {
            guard screen.contains(compact(question.text)) else { continue }
            let matches = zip(prompt.options, question.options).allSatisfy { shown, asked in
                let shown = compact(shown.label).trimmingCharacters(in: ["…"]), asked = compact(asked.label)
                return !shown.isEmpty && (asked.hasPrefix(shown) || shown.hasPrefix(asked))
            }
            guard matches else { continue }
            var result = prompt
            result.text = question.text
            result.header = question.header
            result.step = index + 1
            result.steps = questions.count
            result.isMultiple = question.isMultiple ? true : nil
            for (position, option) in question.options.enumerated() {
                result.options[position].label = option.label
                result.options[position].detail = option.detail
            }
            // Kayıttaki seçeneklerden hemen sonraki satır, kullanıcının kendi yanıtını yazdığı satırdır.
            if prompt.options.indices.contains(question.options.count) { result.customKey = prompt.options[question.options.count].key }
            return result
        }
        return prompt
    }
}
