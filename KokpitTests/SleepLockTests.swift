import Foundation
import Testing
@testable import Kokpit

/// Gerçek `pmset`, `sudo` ve `osascript` yerine durumu bir dosyada tutan sahte betikler: testler Mac'in uyku ayarına dokunmaz.
@MainActor
struct SleepLockTests {
    let folder: URL
    let tools: SleepLock.Tools

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "sleeplock-\(UUID().uuidString)")
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let state = folder.appending(path: "state").path
        func script(_ name: String, _ body: String) throws -> String {
            let url = folder.appending(path: name)
            try ("#!/bin/zsh\n" + body).write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            return url.path
        }
        try "0".write(toFile: state, atomically: true, encoding: .utf8)
        let pmset = try script("pmset", """
        if [[ "$1" == "-g" ]]; then print "System-wide power settings:\\n SleepDisabled\\t\\t$(cat \(state))\\nCurrently in use:\\n standby 1"
        elif [[ "$1 $2" == "-a disablesleep" ]]; then print -n "$3" > \(state)
        else exit 2; fi
        """)
        // Parolasız izin yoksa sudo -n hata verir; dosya bunu belirler.
        let sudo = try script("sudo", """
        [[ -f \(folder.path)/nosudo ]] && { print "a password is required" >&2; exit 1 }
        [[ "$1" == "-n" ]] && shift
        exec "$@"
        """)
        // Parola penceresi: "cancel" dosyası varsa kullanıcı vazgeçmiş gibi davranır, yoksa komutu çalıştırır.
        let osascript = try script("osascript", """
        print -r -- "$2" > \(folder.path)/prompted
        [[ -f \(folder.path)/cancel ]] && { print "execution error: User canceled. (-128)" >&2; exit 1 }
        command=${${2#do shell script \\"}%%\\"*}
        eval "$command"
        """)
        tools = SleepLock.Tools(pmset: pmset, sudo: sudo, osascript: osascript)
    }

    private func write(_ value: String) throws {
        try value.write(to: folder.appending(path: "state"), atomically: true, encoding: .utf8)
    }

    private func mark(_ name: String) throws {
        try Data().write(to: folder.appending(path: name))
    }

    @Test func pmsetCiktisindanDurumOkunur() {
        #expect(SleepLock.parse("System-wide power settings:\n SleepDisabled\t\t1\n") == true)
        #expect(SleepLock.parse(" SleepDisabled\t\t0\n hibernatemode 3") == false)
        #expect(SleepLock.parse("Currently in use:\n standby 1") == nil)
    }

    @Test func parolasizIzinleAcilipKapanir() async throws {
        let lock = SleepLock(tools: tools)
        await lock.refresh()
        #expect(lock.isOn == false)
        await lock.set(true)
        #expect(lock.isOn == true)
        #expect(lock.failure == nil)
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "prompted").path))
        await lock.set(false)
        #expect(lock.isOn == false)
    }

    @Test func izinYoksaParolaSorulurVazgecilirseAyarDegismez() async throws {
        try mark("nosudo")
        let lock = SleepLock(tools: tools)
        await lock.set(true)
        #expect(lock.isOn == true)
        #expect(lock.failure == nil)
        let prompt = try String(contentsOf: folder.appending(path: "prompted"), encoding: .utf8)
        #expect(prompt.contains("with administrator privileges"))

        try mark("cancel")
        await lock.set(false)
        #expect(lock.isOn == true)
        #expect(lock.failure == "İptal edildi; ayar değişmedi.")
    }

    /// Kısayol ayarı Kokpit'in dışından değiştirir; izleme döngüsü bunu kendiliğinden görür.
    @Test func disaridanYapilanDegisiklikGorulur() async throws {
        let lock = SleepLock(tools: tools)
        lock.start()
        defer { lock.stop() }
        let deadline = ContinuousClock.now + .seconds(10)
        while lock.isOn != false && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(lock.isOn == false)
        try write("1")
        while lock.isOn != true && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(lock.isOn == true)
    }

    @Test func pmsetCalismazsaDurumBilinmez() async {
        let lock = SleepLock(tools: SleepLock.Tools(pmset: folder.appending(path: "yok").path))
        await lock.refresh()
        #expect(lock.isOn == nil)
    }
}
