import Foundation
import Network
import Testing
@testable import Kokpit

/// Telefon bağlantısı: Mac kapıyı gerçekten açıyor mu, telefon bağlanamayınca doğru nedeni mi buluyor.
@MainActor
struct ConnectionTests {
    /// Tailscale.app'in programı gibi davranır: komut satırından çağrıldığını ortamdan anlamazsa pencere açmaya kalkar,
    /// durum yerine bir uyarı yazar ve yine de başarıyla çıkar.
    @Test func tailscaleDocktanAcilanKokpitteDeKomutSatiriOlarakCalisir() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "kokpit-tailscale-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tool = folder.appending(path: "Tailscale")
        try Data("""
        #!/usr/bin/perl
        if ($ENV{TERM} || $ENV{SHLVL} || $ENV{TAILSCALE_BE_CLI}) { print '{"BackendState":"Running","Self":{"Online":true,"TailscaleIPs":["100.101.102.103"]}}' }
        else { print "The Tailscale GUI failed to start: Another instance is already running." }
        """.utf8).write(to: tool)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)

        // Dock'tan açılan uygulamanın ortamında ne TERM ne SHLVL vardır.
        let dock = ["HOME": folder.path, "PATH": "/usr/bin:/bin"]
        let status = try #require(RemoteNetwork.output(of: tool.path, ["status", "--json"], environment: dock))
        #expect(RemoteNetwork.verifiedAddress(status: status, tunnelAddresses: ["100.101.102.103"]) == "100.101.102.103")
    }

    /// Adres Mac'te yokken sistem dinleyiciyi kapatmaz, bekletir. Açık sayılsaydı adres dönünce yeniden dinlenmezdi.
    @Test func adresiOlmayanDinleyiciAcikSayilmaz() async throws {
        let missing = "100.99.98.97"
        let token = RemoteToken.generate()
        let store = WorkspaceStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "kokpit-test-\(UUID().uuidString)/workspace.json"))
        let server = RemoteServer(store: store, usage: UsageMonitor(), token: token)
        let desk = PairingDesk(grant: PairingRequest.Grant(host: missing, port: 47615, token: token), approver: { _, _ in {} })
        defer {
            server.stop()
            desk.stop()
        }
        try server.listen(host: missing, port: try freeLoopbackPort())
        try desk.listen(host: missing, port: try freeLoopbackPort())
        for _ in 0..<60 where server.isListening(on: missing) || desk.isListening { try await Task.sleep(for: .milliseconds(50)) }
        #expect(!server.isListening(on: missing))
        #expect(!desk.isListening)

        // Adresi olan dinleyici açık kalır.
        try server.listen(host: "127.0.0.1", port: try freeLoopbackPort())
        try await Task.sleep(for: .milliseconds(300))
        #expect(server.isListening(on: "127.0.0.1"))
    }

    @Test func vekilMaceBaglanamazsaNedenMactir() async throws {
        let proxy = try FakeProxy(replies: true)
        defer { proxy.stop() }
        let ending = await ending(of: RemoteSocket(host: "100.101.102.103", port: 47615, token: RemoteToken.generate(), proxy: try await proxy.configuration()))
        #expect(ConnectionProblem(ending, embedded: true, macIsOnline: true) == .kokpitClosed)
        #expect(ConnectionProblem(ending, embedded: true, macIsOnline: false) == .macOffline)
    }

    @Test func vekilOlduyseNedenUygulamadakiTailscaledir() async throws {
        let token = RemoteToken.generate()
        // Bağlantıyı yanıtsız kapatan vekil ve hiç dinlemeyen kapı.
        let proxy = try FakeProxy(replies: false)
        defer { proxy.stop() }
        let closing = await ending(of: RemoteSocket(host: "100.101.102.103", port: 47615, token: token, proxy: try await proxy.configuration()))
        let gone = await ending(of: RemoteSocket(host: "100.101.102.103", port: 47615, token: token, proxy: FakeProxy.configuration(port: try freeLoopbackPort())))
        for ending in [closing, gone] {
            #expect(ConnectionProblem(ending, embedded: true, macIsOnline: true) == .tailnetDown)
            #expect(ConnectionProblem(ending, embedded: true, macIsOnline: false) == .tailnetDown)
        }
    }

    @Test func dogrudanBaglantidaKapaliKapiVeFarkliAnahtarAyrilir() async throws {
        let closed = await ending(of: RemoteSocket(host: "127.0.0.1", port: try freeLoopbackPort(), token: RemoteToken.generate()))
        #expect(ConnectionProblem(closed, embedded: false, macIsOnline: false) == .kokpitClosed)

        let store = WorkspaceStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "kokpit-test-\(UUID().uuidString)/workspace.json"))
        let token = RemoteToken.generate()
        let server = RemoteServer(store: store, usage: UsageMonitor(), token: token)
        defer { server.stop() }
        let port = try freeLoopbackPort()
        try server.listen(host: "127.0.0.1", port: port)
        try await Task.sleep(for: .milliseconds(300))
        #expect(await ending(of: RemoteSocket(host: "127.0.0.1", port: port, token: RemoteToken.generate())) == .keyMismatch)

        // Kurulduktan sonra kapanan bağlantı "kurulamadı" sayılmaz.
        let phone = RemoteSocket(host: "127.0.0.1", port: port, token: token)
        phone.onReady = { server.stop() }
        #expect(await ending(of: phone) == .dropped)
    }

    @Test func suresiDolanBaglantidaMacinAgdaOlupOlmadigiSoylenir() {
        #expect(ConnectionProblem(nil, embedded: true, macIsOnline: false) == .macOffline)
        #expect(ConnectionProblem(nil, embedded: true, macIsOnline: true) == .noAnswer)
        // Telefondaki Tailscale uygulaması Mac'in durumunu Kokpit'e bildirmez.
        #expect(ConnectionProblem(nil, embedded: false, macIsOnline: false) == .noAnswer)
        #expect(ConnectionProblem(.failed(.posix(.EHOSTUNREACH)), embedded: false, macIsOnline: false) == .noRoute)
        // Sıfırlanan bağlantıyı vekil de Mac de kesmiş olabilir; vekil boşuna yeniden başlatılmaz.
        #expect(ConnectionProblem(.failed(.posix(.ECONNRESET)), embedded: true, macIsOnline: true) == .noAnswer)
        #expect(ConnectionProblem(.dropped, embedded: true, macIsOnline: false) == .dropped)
    }

    private func ending(of socket: RemoteSocket) async -> RemoteSocket.Ending? {
        var result: RemoteSocket.Ending?
        socket.onClose = { result = $0 }
        socket.start()
        for _ in 0..<100 where result == nil { try? await Task.sleep(for: .milliseconds(50)) }
        socket.close()
        return result
    }
}

/// Uygulamadaki Tailscale'in yerel SOCKS5 vekili yerine geçer: ya "bağlanamadım" der ya da yanıtsız kapatır.
@MainActor
private final class FakeProxy {
    private let listener: NWListener
    private var connections: [NWConnection] = []

    init(replies: Bool) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated {
                self?.connections.append(connection)
                connection.start(queue: .main)
                guard replies else {
                    connection.receive(minimumIncompleteLength: 1, maximumLength: 512) { _, _, _, _ in connection.cancel() }
                    return
                }
                // Selamlama → parola iste; parola → kabul; bağlantı isteği → genel hata (1).
                Self.answer(connection, with: [Data([5, 2]), Data([1, 0]), Data([5, 1, 0, 1, 0, 0, 0, 0, 0, 0])])
            }
        }
        listener.start(queue: .main)
    }

    private nonisolated static func answer(_ connection: NWConnection, with replies: [Data]) {
        guard let reply = replies.first else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 512) { data, _, _, error in
            guard data?.isEmpty == false, error == nil else { return }
            connection.send(content: reply, completion: .contentProcessed { _ in })
            answer(connection, with: Array(replies.dropFirst()))
        }
    }

    func configuration() async throws -> ProxyConfiguration {
        for _ in 0..<100 where (listener.port?.rawValue ?? 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        return Self.configuration(port: try #require(listener.port?.rawValue))
    }

    static func configuration(port: UInt16) -> ProxyConfiguration {
        let proxy = ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!))
        proxy.applyCredential(username: "tsnet", password: "deneme")
        return proxy
    }

    func stop() {
        listener.cancel()
        connections.forEach { $0.cancel() }
    }
}
