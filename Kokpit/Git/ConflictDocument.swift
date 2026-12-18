import Foundation

/// Çakışma işaretleri taşıyan bir dosyanın parçaları: düz metin ve iki taraflı çakışma blokları.
struct ConflictDocument: Equatable, Sendable {
    struct Hunk: Equatable, Sendable {
        var ours: [String]
        var theirs: [String]
        /// İşaret satırlarındaki adlar (ör. `HEAD`, dal adı ya da commit).
        var oursLabel: String
        var theirsLabel: String

        /// Blok Windows satır sonu (CRLF) kullanıyor mu; düzenlenen satırlar aynı sonla yazılır.
        var usesCRLF: Bool { (ours + theirs).contains { $0.hasSuffix("\r") } }

        /// Satırın düzenlenecek hali: satır sonundaki `\r` gösterilmez.
        static func bare(_ line: String) -> String { line.hasSuffix("\r") ? String(line.dropLast()) : line }

        /// Seçime ve düzenlemelere göre bu bloğun yerine geçecek satırlar.
        func lines(for choice: Choice) -> [String] {
            let ending = usesCRLF ? "\r" : ""
            if let custom = choice.custom {
                return custom.isEmpty ? [] : custom.components(separatedBy: "\n").map { $0 + ending }
            }
            func side(_ lines: [String], _ selected: Set<Int>, _ edits: [Int: String]) -> [String] {
                lines.indices.filter(selected.contains).map { index in edits[index].map { $0 + ending } ?? lines[index] }
            }
            return side(ours, choice.ours, choice.oursEdits) + side(theirs, choice.theirs, choice.theirsEdits)
        }
    }

    enum Segment: Equatable, Sendable {
        case text([String])
        case conflict(Hunk)
    }

    /// Bir blok için seçilen satırlar. Sonuçta önce bu taraftan, sonra gelen taraftan seçilenler yer alır.
    struct Choice: Equatable, Sendable {
        var ours: Set<Int> = []
        var theirs: Set<Int> = []
        /// Yerinde düzenlenen satırların yeni metni (satır sonu olmadan).
        var oursEdits: [Int: String] = [:]
        var theirsEdits: [Int: String] = [:]
        /// Bloğun sonucu serbestçe yazıldıysa o metin; doluysa seçimlerin yerine geçer.
        var custom: String?
        /// Kullanıcı bu blok için karar verdi mi (hiç satır seçmemek de bir karardır).
        var decided = false
    }

    var segments: [Segment]

    var hunks: [Hunk] {
        segments.compactMap { if case .conflict(let hunk) = $0 { hunk } else { nil } }
    }

    /// Metni ayrıştırır. Çakışma bloğu yoksa ya da işaretler bozuksa (kapanmamış blok) `nil` döner.
    /// diff3 biçimindeki ortak ata bölümü (`|||||||`) atlanır.
    static func parse(_ text: String) -> ConflictDocument? {
        enum State { case text, ours, base, theirs }
        var segments: [Segment] = []
        var plain: [String] = []
        var hunk = Hunk(ours: [], theirs: [], oursLabel: "", theirsLabel: "")
        var state = State.text
        for line in text.components(separatedBy: "\n") {
            let bare = line.hasSuffix("\r") ? String(line.dropLast()) : line
            switch state {
            case .text:
                if bare.hasPrefix("<<<<<<< ") {
                    if !plain.isEmpty { segments.append(.text(plain)); plain = [] }
                    hunk = Hunk(ours: [], theirs: [], oursLabel: String(bare.dropFirst(8)), theirsLabel: "")
                    state = .ours
                } else {
                    plain.append(line)
                }
            case .ours:
                if bare.hasPrefix("||||||| ") || bare == "|||||||" {
                    state = .base
                } else if bare == "=======" {
                    state = .theirs
                } else {
                    hunk.ours.append(line)
                }
            case .base:
                if bare == "=======" { state = .theirs }
            case .theirs:
                if bare.hasPrefix(">>>>>>> ") {
                    hunk.theirsLabel = String(bare.dropFirst(8))
                    segments.append(.conflict(hunk))
                    state = .text
                } else {
                    hunk.theirs.append(line)
                }
            }
        }
        guard state == .text else { return nil }
        if !plain.isEmpty { segments.append(.text(plain)) }
        let document = ConflictDocument(segments: segments)
        return document.hunks.isEmpty ? nil : document
    }

    /// Seçimlere göre çakışmasız metni üretir. Karar verilmemiş blok varsa `nil` döner.
    func resolved(_ choices: [Choice]) -> String? {
        guard choices.count == hunks.count, choices.allSatisfy(\.decided) else { return nil }
        var lines: [String] = []
        var index = 0
        for segment in segments {
            switch segment {
            case .text(let text):
                lines += text
            case .conflict(let hunk):
                let choice = choices[index]
                index += 1
                lines += hunk.lines(for: choice)
            }
        }
        return lines.joined(separator: "\n")
    }
}
