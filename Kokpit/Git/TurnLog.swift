import Foundation
import Observation

/// Bir istemin gönderildiği andaki çalışma kopyası.
struct Turn: Identifiable, Equatable, Sendable {
    var id: Int
    var date: Date
    /// O andaki dosyaların git ağacı kimliği.
    var tree: String
}

/// Claude sekmelerinde her istemden önce alınan anlık görüntüler: "bu turda ne değişti" ve "bu turu geri al" için.
/// Yalnızca bellekte tutulur; uygulama kapanınca liste sıfırlanır.
@MainActor
@Observable
final class TurnLog {
    static let limit = 30
    private(set) var turns: [Session.ID: [Turn]] = [:]
    private var counters: [Session.ID: Int] = [:]

    func record(sessionID: Session.ID, directory: String, date: Date = Date()) async {
        guard let tree = await GitService.snapshot(in: directory) else { return }
        append(tree, for: sessionID, date: date)
    }

    func append(_ tree: String, for sessionID: Session.ID, date: Date = Date()) {
        counters[sessionID, default: 0] += 1
        var list = turns[sessionID, default: []]
        list.append(Turn(id: counters[sessionID, default: 1], date: date, tree: tree))
        turns[sessionID] = Array(list.suffix(Self.limit))
    }

    /// Verilen tur ve sonrakiler listeden çıkar (o tura geri dönüldüğünde).
    func truncate(_ sessionID: Session.ID, from turnID: Int) {
        turns[sessionID]?.removeAll { $0.id >= turnID }
    }

    func forget(_ sessionID: Session.ID) {
        turns[sessionID] = nil
        counters[sessionID] = nil
    }

    /// Turun karşılaştırma aralığı: kendi anlık görüntüsünden bir sonraki tura; son turda `to` boştur (şu an).
    func range(of turnID: Int, in sessionID: Session.ID) -> (from: String, to: String?)? {
        guard let list = turns[sessionID], let index = list.firstIndex(where: { $0.id == turnID }) else { return nil }
        return (list[index].tree, list.indices.contains(index + 1) ? list[index + 1].tree : nil)
    }
}
