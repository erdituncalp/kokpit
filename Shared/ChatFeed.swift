import Foundation
import Observation

/// Bir sekmenin konuşması: Mac'ten gelen parçalar gösterime hazır halde tutulur.
@MainActor
@Observable
final class ChatFeed {
    enum State: Equatable { case loading, ready, missing }

    struct Entry: Identifiable {
        let id: Int
        let role: ChatItem.Role
        let raw: String
        /// Yanıt ve özet için çizime hazır bloklar.
        var blocks: [MarkdownBlock] = []
        /// Araç çağrısı için: kimliği, tamamı ve (geldiyse) çıktısı.
        var toolID: String?
        var detail: String?
        var result: String?
        var isError = false
    }

    private(set) var entries: [Entry] = []
    private(set) var state = State.loading
    /// Konuşmanın başı sığmadı.
    private(set) var truncated = false
    @ObservationIgnored private var nextID = 0

    func apply(_ items: [ChatItem], reset: Bool, truncated: Bool, available: Bool) {
        if reset {
            entries = []
            self.truncated = truncated
        }
        state = available ? .ready : .missing
        for item in items {
            if item.role == .result {
                // Çıktı kendi satırını açmaz; ait olduğu araç çağrısına eklenir.
                guard let id = item.id, let index = entries.lastIndex(where: { $0.toolID == id }) else { continue }
                entries[index].result = item.text
                entries[index].isError = item.isError == true
                continue
            }
            nextID += 1
            entries.append(Entry(id: nextID, role: item.role, raw: item.text,
                                 blocks: item.role == .assistant || item.role == .summary ? Markdown.parse(item.text) : [],
                                 toolID: item.id, detail: item.detail))
        }
    }
}
