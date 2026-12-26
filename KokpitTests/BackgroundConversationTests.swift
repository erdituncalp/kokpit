import Foundation
import Testing
@testable import Kokpit

/// Arka planda süren konuşmanın sekmesi boş kabukla açılmaz; konuşmaya bağlanır.
struct BackgroundConversationTests {
    private let account = FileManager.default.temporaryDirectory.appending(path: "kokpit-arka-plan-\(UUID().uuidString)")
    private let id = "0f3b2c1d-aaaa-4bbb-8ccc-123456789abc"
    /// Claude'un yazdığı biçim: UTC, saniyeye yuvarlı.
    private let start = "Sat Dec 26 11:45:48 2026", moment = Date(timeIntervalSince1970: 1_798_285_548)

    private func write(_ name: String = "42", kind: String = "bg", session: String? = nil, job: String? = "0f3b2c1d", start: String? = nil, pid: Int = 42) throws {
        var record: [String: Any] = ["pid": pid, "kind": kind, "sessionId": session ?? id, "procStart": start ?? self.start, "status": "idle"]
        record["jobId"] = job
        let folder = account.appending(path: "sessions")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: record).write(to: folder.appending(path: "\(name).json"))
    }

    private func job(started: Date?) -> String? {
        BackgroundConversation.job(of: id, configDir: account.path) { $0 == 42 ? started : nil }
    }

    @Test func surenKonusmaninIsKimligiBulunur() throws {
        defer { try? FileManager.default.removeItem(at: account) }
        #expect(job(started: moment) == nil)
        try write("41", session: "baska-konusma", job: "baska")
        try Data("bozuk".utf8).write(to: account.appending(path: "sessions/40.json"))
        #expect(job(started: moment) == nil)
        try write()
        #expect(job(started: moment.addingTimeInterval(0.6)) == "0f3b2c1d")
    }

    @Test func bitmisYaDaBaskaSurecinKaydiSayilmaz() throws {
        defer { try? FileManager.default.removeItem(at: account) }
        try write()
        #expect(job(started: nil) == nil)
        #expect(job(started: moment.addingTimeInterval(3600)) == nil)
        try write(kind: "interactive")
        #expect(job(started: moment) == nil)
        for bad in ["--help", "a b", "x';ls", ""] {
            try write(job: bad)
            #expect(job(started: moment) == nil)
        }
        try write(job: nil)
        #expect(job(started: moment) == nil)
    }

    @Test func gercekSurecinBaslangiciOkunur() throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sleep")
        process.arguments = ["20"]
        try process.run()
        let started = try #require(BackgroundConversation.processStart(process.processIdentifier))
        #expect(abs(started.timeIntervalSinceNow) < 5)
        process.terminate()
        process.waitUntilExit()
        #expect(BackgroundConversation.processStart(process.processIdentifier) == nil)
    }

    @Test func yalnizcaSurdurulecekKonusmayaBaglanilir() {
        #expect(ClaudeLaunch.resume(id: id).attachingToBackground { $0 == id ? "0f3b2c1d" : nil } == .attach(job: "0f3b2c1d"))
        #expect(ClaudeLaunch.resume(id: id).attachingToBackground { _ in nil } == .resume(id: id))
        #expect(ClaudeLaunch.fresh(id: id).attachingToBackground { _ in "x" } == .fresh(id: id))
        #expect(ProcessEnvironment.arguments(for: .claude, shell: "/bin/zsh", settingsPath: "/h.json", launch: .attach(job: "0f3b2c1d"), mcpConfigPath: "/m.json").last
            == "command claude attach '0f3b2c1d'; exec '/bin/zsh' -l -i")
    }
}
