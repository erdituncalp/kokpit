import Foundation

/// Yeni hesap için yapılandırma klasörü kurar. Var olan hiçbir şeyi değiştirmez ya da silmez.
enum AccountProvisioner {
    enum Failure: Error, Equatable {
        case invalidName
        case alreadyExists(String)
        case io(String)
    }

    /// Ana hesapla paylaşılan öğeler; yeni klasörde bunlara sembolik bağ kurulur.
    static let sharedItems = ["settings.json", "CLAUDE.md", "skills", "plugins", "agents", "commands", "keybindings.json"]

    static func availableItems(home: URL) -> [String] {
        let main = home.appending(path: ".claude")
        return sharedItems.filter { FileManager.default.fileExists(atPath: main.appending(path: $0).path) }
    }

    static func slug(_ name: String) -> String {
        let folded = name
            .replacingOccurrences(of: "ı", with: "i")
            .replacingOccurrences(of: "İ", with: "i")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
        let mapped = folded.unicodeScalars.map { scalar -> Character in
            let isAllowed = (scalar.value >= 97 && scalar.value <= 122) || (scalar.value >= 48 && scalar.value <= 57)
            return isAllowed ? Character(scalar) : "-"
        }
        return String(mapped).split(separator: "-", omittingEmptySubsequences: true).joined(separator: "-")
    }

    /// `home/.claude-<ad>` klasörünü oluşturur ve yolunu döner.
    static func createDirectory(named name: String, home: URL, shareSettings: Bool) throws(Failure) -> String {
        let slug = slug(name)
        guard !slug.isEmpty else { throw .invalidName }
        let directory = home.appending(path: ".claude-\(slug)")
        let path = directory.path(percentEncoded: false)
        let files = FileManager.default
        guard !files.fileExists(atPath: path) else { throw .alreadyExists(path) }
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            if shareSettings {
                let main = home.appending(path: ".claude")
                for item in availableItems(home: home) {
                    let source = main.appending(path: item)
                    try files.createSymbolicLink(at: directory.appending(path: item), withDestinationURL: source)
                }
            }
        } catch {
            throw .io(error.localizedDescription)
        }
        return path
    }
}
