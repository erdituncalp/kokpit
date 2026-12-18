import SwiftUI

/// Kod bloklarını renklendirir: yorum, dize, sayı, anahtar sözcük, tür adı. Dile özel tam bir ayrıştırıcı değildir;
/// yaygın dillerin ortak kurallarıyla çalışır ve tanımadığı dilde metni olduğu gibi bırakır.
enum SyntaxHighlighter {
    enum Kind: Equatable, Sendable { case plain, comment, string, number, keyword, type, variable, added, removed, meta }

    struct Token: Equatable, Sendable {
        var kind: Kind
        var text: String
    }

    private struct Rules {
        var keywords: Set<String>
        var lineComments: [String] = ["//"]
        var blockComment: (open: String, close: String)? = ("/*", "*/")
        var quotes: Set<Character> = ["\"", "'"]
        var capitalTypes = true
        var caseInsensitive = false
        var dollarVariables = false
        var keysBeforeColon = false
    }

    private static let cLike: Set<String> = ["if", "else", "for", "while", "do", "switch", "case", "default", "break", "continue", "return", "func", "function", "let", "var",
        "const", "class", "struct", "enum", "protocol", "interface", "extension", "import", "export", "from", "package", "public", "private", "fileprivate", "internal",
        "protected", "static", "final", "override", "init", "deinit", "self", "this", "super", "nil", "null", "undefined", "true", "false", "try", "catch", "throw", "throws",
        "finally", "async", "await", "guard", "defer", "in", "is", "as", "new", "delete", "typeof", "instanceof", "void", "int", "long", "short", "float", "double", "char",
        "bool", "boolean", "string", "any", "some", "where", "typealias", "type", "namespace", "using", "val", "fun", "when", "object", "companion", "data", "sealed",
        "abstract", "implements", "extends", "yield", "go", "chan", "map", "range", "select", "fn", "mut", "impl", "trait", "pub", "use", "mod", "crate", "match", "loop",
        "unsafe", "dyn", "ref", "move", "actor", "nonisolated", "mutating", "inout", "lazy", "weak", "unowned", "indirect", "repeat", "fallthrough", "required",
        "convenience", "open", "operator", "subscript", "associatedtype", "rethrows", "consume", "borrowing", "sizeof", "unsigned", "signed", "auto", "template",
        "typename", "virtual", "constexpr", "nullptr", "late", "with", "mixin", "get", "set", "of", "readonly", "declare", "keyof", "satisfies"]

    private static func rules(for language: String) -> Rules? {
        switch language.lowercased() {
        case "swift", "rust", "rs":
            return Rules(keywords: cLike, quotes: ["\""])
        case "js", "javascript", "jsx", "ts", "typescript", "tsx", "mjs", "cjs", "go", "golang":
            return Rules(keywords: cLike, quotes: ["\"", "'", "`"])
        case "java", "kotlin", "kt", "c", "cpp", "c++", "h", "hpp", "objc", "objective-c", "cs", "csharp", "c#", "dart", "scala", "php", "groovy", "gradle":
            return Rules(keywords: cLike)
        case "python", "py":
            return Rules(keywords: ["def", "class", "if", "elif", "else", "for", "while", "return", "import", "from", "as", "try", "except", "finally", "raise", "with",
                "lambda", "yield", "pass", "break", "continue", "in", "is", "not", "and", "or", "None", "True", "False", "global", "nonlocal", "assert", "async", "await",
                "del", "self", "match", "case"], lineComments: ["#"], blockComment: nil)
        case "ruby", "rb":
            return Rules(keywords: ["def", "class", "module", "if", "elsif", "else", "unless", "end", "do", "while", "until", "for", "in", "return", "yield", "begin",
                "rescue", "ensure", "raise", "require", "include", "nil", "true", "false", "self", "then", "case", "when", "and", "or", "not", "puts"],
                         lineComments: ["#"], blockComment: nil)
        case "bash", "sh", "zsh", "shell", "console", "fish":
            return Rules(keywords: ["if", "then", "else", "elif", "fi", "for", "while", "until", "do", "done", "case", "esac", "in", "function", "return", "exit", "export",
                "local", "readonly", "source", "alias", "unset", "set", "echo", "cd", "sudo", "true", "false"], lineComments: ["#"], blockComment: nil,
                         quotes: ["\"", "'", "`"], capitalTypes: false, dollarVariables: true)
        case "sql", "sqlite", "postgres", "postgresql", "mysql":
            return Rules(keywords: ["select", "from", "where", "and", "or", "not", "insert", "into", "values", "update", "set", "delete", "create", "table", "alter", "drop",
                "index", "view", "join", "left", "right", "inner", "outer", "full", "cross", "on", "as", "group", "by", "order", "having", "limit", "offset", "union", "all",
                "distinct", "null", "is", "in", "like", "between", "exists", "case", "when", "then", "else", "end", "primary", "key", "foreign", "references", "default",
                "unique", "constraint", "begin", "commit", "rollback", "with", "returning", "asc", "desc", "true", "false", "if", "integer", "text", "real", "blob",
                "varchar", "boolean", "timestamp", "count", "sum", "avg", "min", "max"], lineComments: ["--"], capitalTypes: false, caseInsensitive: true)
        case "json", "jsonc", "json5":
            return Rules(keywords: ["true", "false", "null"], quotes: ["\""], capitalTypes: false, keysBeforeColon: true)
        case "yaml", "yml", "toml", "ini", "conf", "dockerfile", "makefile", "make", "properties", "env":
            return Rules(keywords: ["true", "false", "null", "yes", "no", "on", "off", "FROM", "RUN", "CMD", "COPY", "ADD", "ENV", "ARG", "WORKDIR", "EXPOSE", "ENTRYPOINT",
                "USER", "VOLUME", "LABEL"], lineComments: ["#"], blockComment: nil, capitalTypes: false, dollarVariables: true)
        default:
            return nil
        }
    }

    static func tokens(_ code: String, language: String?) -> [Token] {
        guard let language, !language.isEmpty else { return [Token(kind: .plain, text: code)] }
        if ["diff", "patch"].contains(language.lowercased()) { return diff(code) }
        guard let rules = rules(for: language) else { return [Token(kind: .plain, text: code)] }
        let chars = Array(code)
        var tokens: [Token] = []
        var plain = ""
        func emit(_ kind: Kind, _ text: String) {
            if kind == .plain {
                plain += text
                return
            }
            if !plain.isEmpty {
                tokens.append(Token(kind: .plain, text: plain))
                plain = ""
            }
            tokens.append(Token(kind: kind, text: text))
        }
        func starts(_ prefix: String, at index: Int) -> Bool {
            let wanted = Array(prefix)
            return index + wanted.count <= chars.count && Array(chars[index..<(index + wanted.count)]) == wanted
        }
        func isWord(_ character: Character) -> Bool { character.isLetter || character.isNumber || character == "_" }
        var index = 0
        while index < chars.count {
            let character = chars[index]
            if let block = rules.blockComment, starts(block.open, at: index) {
                var end = index + block.open.count
                while end < chars.count, !starts(block.close, at: end) { end += 1 }
                end = min(end + block.close.count, chars.count)
                emit(.comment, String(chars[index..<end]))
                index = end
            } else if rules.lineComments.contains(where: { starts($0, at: index) }), character != "#" || index == 0 || !isWord(chars[index - 1]) {
                var end = index
                while end < chars.count, chars[end] != "\n" { end += 1 }
                emit(.comment, String(chars[index..<end]))
                index = end
            } else if rules.quotes.contains(character) {
                var end = index + 1
                while end < chars.count, chars[end] != character, chars[end] != "\n" || character == "`" {
                    end += chars[end] == "\\" ? 2 : 1
                }
                end = min(end + 1, chars.count)
                var kind = Kind.string
                if rules.keysBeforeColon {
                    var after = end
                    while after < chars.count, chars[after] == " " { after += 1 }
                    if after < chars.count, chars[after] == ":" { kind = .type }
                }
                emit(kind, String(chars[index..<end]))
                index = end
            } else if rules.dollarVariables, character == "$", index + 1 < chars.count, isWord(chars[index + 1]) || chars[index + 1] == "{" {
                var end = index + 1
                if chars[end] == "{" {
                    while end < chars.count, chars[end] != "}", chars[end] != "\n" { end += 1 }
                    end = min(end + 1, chars.count)
                } else {
                    while end < chars.count, isWord(chars[end]) { end += 1 }
                }
                emit(.variable, String(chars[index..<end]))
                index = end
            } else if character.isNumber, index == 0 || !isWord(chars[index - 1]) {
                var end = index
                while end < chars.count, isWord(chars[end]) || (chars[end] == "." && end + 1 < chars.count && chars[end + 1].isNumber) { end += 1 }
                emit(.number, String(chars[index..<end]))
                index = end
            } else if character.isLetter || character == "_" {
                var end = index
                while end < chars.count, isWord(chars[end]) { end += 1 }
                let word = String(chars[index..<end])
                if rules.keywords.contains(rules.caseInsensitive ? word.lowercased() : word) {
                    emit(.keyword, word)
                } else if rules.capitalTypes, character.isUppercase, word.count > 1 {
                    emit(.type, word)
                } else {
                    emit(.plain, word)
                }
                index = end
            } else {
                emit(.plain, String(character))
                index += 1
            }
        }
        if !plain.isEmpty { tokens.append(Token(kind: .plain, text: plain)) }
        return tokens
    }

    private static func diff(_ code: String) -> [Token] {
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.enumerated().map { offset, line in
            let kind: Kind = line.hasPrefix("@@") || line.hasPrefix("diff ") || line.hasPrefix("index ") || line.hasPrefix("+++") || line.hasPrefix("---") ? .meta
                : line.hasPrefix("+") ? .added : line.hasPrefix("-") ? .removed : .plain
            return Token(kind: kind, text: String(line) + (offset < lines.count - 1 ? "\n" : ""))
        }
    }

    /// Yalnızca sistem renkleri kullanılır; açık ve koyu görünümde kendiliğinden uyum sağlarlar.
    static func color(for kind: Kind) -> Color? {
        switch kind {
        case .plain: nil
        case .comment, .meta: .secondary
        case .string: .orange
        case .number: .purple
        case .keyword: .pink
        case .type: .teal
        case .variable: .cyan
        case .added: .green
        case .removed: .red
        }
    }

    @MainActor private static var cache: [Int: AttributedString] = [:]

    /// Renklendirilmiş metin. Çok uzun kod renklendirilmez; sonuçlar bellekte tutulur.
    @MainActor static func highlight(_ code: String, language: String?) -> AttributedString {
        guard let language, code.count <= 20_000 else { return AttributedString(code) }
        var hasher = Hasher()
        hasher.combine(language)
        hasher.combine(code)
        let key = hasher.finalize()
        if let cached = cache[key] { return cached }
        var result = AttributedString()
        for token in tokens(code, language: language) {
            var part = AttributedString(token.text)
            if let color = color(for: token.kind) { part.foregroundColor = color }
            result.append(part)
        }
        if cache.count > 400 { cache.removeAll() }
        cache[key] = result
        return result
    }
}
