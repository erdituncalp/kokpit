import Darwin
import Foundation

/// Claude Code /usage ekranı kendi hesap kaydını yeniler. Terminal çıktısı
/// ayrıştırılmaz, hiçbir tuş gönderilmez ve Kokpit oturum anahtarını okumaz.
enum LiveLimits {
    static let preference = "liveUsageEnabled"
    static let interval: TimeInterval = 300

    enum Failure: String, Sendable {
        case missingCLI = "Claude Code bulunamadı."
        case login = "Bu hesapla Claude Code’a giriş yap."
        case project = "Bu hesapla Kokpit’te güvendiğin bir projede Claude Code’u aç."
        case unavailable = "Ölçüm yenilenemedi. Claude Code’da /usage komutunu kontrol et."
    }

    static func trustedDirectory(_ root: [String: Any], paths: [String]) -> String? {
        guard let projects = root["projects"] as? [String: [String: Any]] else { return nil }
        return paths.first { path in
            projects[path]?["hasTrustDialogAccepted"] as? Bool == true &&
                FileManager.default.fileExists(atPath: path)
        }
    }

    static func refresh(configDir: String?, home: URL, paths: [String]) async -> Failure? {
        let file = (configDir.map { URL(filePath: $0) } ?? home).appending(path: ".claude.json")
        guard let data = try? Data(contentsOf: file),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let owner = (root["oauthAccount"] as? [String: Any])?["accountUuid"] as? String,
              !owner.isEmpty else { return .login }
        guard let directory = trustedDirectory(root, paths: paths) else { return .project }
        let bins = [home.appending(path: ".local/bin").path, "/opt/homebrew/bin", "/usr/local/bin"]
        guard let executable = bins.map({ $0 + "/claude" }).first(where: FileManager.default.isExecutableFile(atPath:)) else {
            return .missingCLI
        }
        var environment = ["HOME": home.path, "TERM": "xterm-256color", "USER": NSUserName(),
                           "PATH": (bins + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")]
        environment["CLAUDE_CONFIG_DIR"] = configDir
        let previous = LimitSnapshot.parse(root)?.fetchedAt
        return await run(executable: executable, environment: environment, directory: directory) {
            let local = AccountIdentity.localUsage(configDir: configDir, home: home)
            guard local.owner == owner else { return .login }
            guard let snapshot = local.limit, snapshot.fetchedAt > (previous ?? .distantPast),
                  snapshot.fetchedAt <= Date(), snapshot.peak(at: Date()) != nil else { return .unavailable }
            return nil
        }
    }

    /// /usage etkileşimli bir komut. Ayrı bir terminal kullanarak açık
    /// sekmelerin girişine, ekranına ve çalışan görevlerine dokunmayız.
    private static func run(executable: String, environment: [String: String], directory: String,
                            check: () -> Failure?) async -> Failure? {
        var master: Int32 = -1, slave: Int32 = -1
        var size = winsize(ws_row: 42, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&master, &slave, nil, nil, &size) == 0 else { return .unavailable }
        let output = FileHandle(fileDescriptor: master, closeOnDealloc: true)
        let tty = FileHandle(fileDescriptor: slave, closeOnDealloc: true)
        defer { try? tty.close(); try? output.close() }
        guard fcntl(master, F_SETFL, O_NONBLOCK) != -1 else { return .unavailable }
        let process = Process()
        process.executableURL = URL(filePath: executable)
        process.arguments = ["--safe-mode", "/usage"]
        process.environment = environment
        process.currentDirectoryURL = URL(filePath: directory)
        process.standardInput = tty
        process.standardOutput = tty
        process.standardError = tty
        guard !Task.isCancelled else { return .unavailable }
        do { try process.run() } catch { return .unavailable }
        defer {
            if process.isRunning { process.terminate() }
        }
        var buffer = [UInt8](repeating: 0, count: 16384)
        let deadline = ContinuousClock.now + .seconds(15)
        var nextCheck = ContinuousClock.now + .seconds(1)
        while !Task.isCancelled && process.isRunning && ContinuousClock.now < deadline {
            // Tamponu boşalt, ekran metnini saklama.
            while !Task.isCancelled && ContinuousClock.now < deadline && read(master, &buffer, buffer.count) > 0 {}
            if ContinuousClock.now >= nextCheck {
                let result = check()
                if result != .unavailable { return result }
                nextCheck = .now + .milliseconds(500)
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return check()
    }
}
