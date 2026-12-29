import AppKit

/// Terminal çıktısındaki bir dosya yolu: `src/a.swift:42`, `./a.swift:42:7`, `~/x.txt`, `file:///…`.
struct FileLink: Equatable, Sendable {
    var path: String
    var line: Int?

    /// Yolu çözer; yalnızca gerçekten var olan bir dosyaysa döner. Göreli yol sekmenin klasörüne göre çözülür.
    static func resolve(_ link: String, directory: String, home: String = NSHomeDirectory(),
                        exists: (String) -> Bool = { path in
                            var isDirectory: ObjCBool = false
                            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue
                        }) -> FileLink? {
        var text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("file://") {
            guard let url = URL(string: text), url.isFileURL else { return nil }
            text = url.path(percentEncoded: false)
        } else if text.contains("://") {
            return nil
        }
        guard !text.isEmpty else { return nil }
        // Sondaki `:satır` ve `:satır:sütun` ayrılır; yalnızca rakamsa.
        var line: Int?
        var parts = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        var numbers: [Int] = []
        while parts.count > 1, numbers.count < 2, let last = parts.last, let number = Int(last), number >= 0 {
            numbers.append(number)
            parts.removeLast()
        }
        // Sonda boş parça kalırsa ("a.swift:") o da atılır.
        if parts.count > 1, parts.last == "" { parts.removeLast() }
        line = numbers.last
        var path = parts.joined(separator: ":")
        if path == "~" || path.hasPrefix("~/") {
            path = home + path.dropFirst(1)
        } else if !path.hasPrefix("/") {
            path = directory + "/" + path
        }
        path = URL(filePath: path).standardizedFileURL.path(percentEncoded: false)
        return exists(path) ? FileLink(path: path, line: line.flatMap { $0 > 0 ? $0 : nil }) : nil
    }

    /// Dosyayı seçili editörde, biliniyorsa satırında açar. Editör açılamazsa sistemin varsayılan uygulamasına düşer.
    @MainActor
    func open(with editor: Editor) {
        let file = URL(filePath: path)
        switch editor {
        case .system:
            NSWorkspace.shared.open(file)
        case .xcode:
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/xed")
            process.arguments = (line.map { ["--line", "\($0)"] } ?? []) + [path]
            if (try? process.run()) == nil { NSWorkspace.shared.open(file) }
        case .vscode, .cursor, .zed:
            if let url = editorURL(scheme: editor.rawValue), NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
                NSWorkspace.shared.open(url)
            } else {
                NSWorkspace.shared.open(file)
            }
        }
    }

    /// Dosyayı sistemin bu tür için seçtiği uygulamanın adı (resim için Önizleme); bulunamazsa nil.
    @MainActor
    var defaultAppName: String? {
        guard let app = NSWorkspace.shared.urlForApplication(toOpen: URL(filePath: path)) else { return nil }
        return FileManager.default.displayName(atPath: app.path(percentEncoded: false)).replacing(/\.app$/, with: "")
    }

    /// Klasöre göre yol, satır numarasıyla (`src/a.swift:42`); dosya klasörün içinde değilse nil.
    func relativePath(to directory: String) -> String? {
        guard !directory.isEmpty else { return nil }
        let base = URL(filePath: directory).standardizedFileURL.path(percentEncoded: false)
        let prefix = base.hasSuffix("/") ? base : base + "/"
        guard path.hasPrefix(prefix), path.count > prefix.count else { return nil }
        return String(path.dropFirst(prefix.count)) + (line.map { ":\($0)" } ?? "")
    }

    /// `vscode://file/<yol>:<satır>` biçimi; Cursor ve Zed aynı biçimi kullanır.
    func editorURL(scheme: String) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "file"
        components.path = path + (line.map { ":\($0)" } ?? "")
        return components.url
    }
}
