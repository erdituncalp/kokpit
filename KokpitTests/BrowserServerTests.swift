import Darwin
import Foundation
import Testing
@testable import Kokpit

/// Claude'un arka plana aldığı konuşma Kokpit kapanınca da sürer; yeniden açılan Kokpit'e eski adresi ve anahtarıyla bağlanır.
@MainActor
struct BrowserServerTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "kokpit-mcp-\(UUID().uuidString)")

    private struct Config: Decodable, Equatable {
        struct Server: Decodable, Equatable { let url: String, headers: [String: String] }
        let mcpServers: [String: Server]
        var server: Server { mcpServers["kokpit-browser"]! }
        var port: UInt16 { UInt16(URL(string: server.url)!.port!) }
    }

    private func open(restoring sessions: Set<UUID> = []) throws -> MCPServer {
        try MCPServer(directory: root, restoring: sessions) { _, _, _, _ in .text("tamam") }
    }

    private func config(_ path: String?) throws -> Config {
        try JSONDecoder().decode(Config.self, from: Data(contentsOf: URL(filePath: #require(path))))
    }

    /// Gerçek ağ isteği: sunucu o adreste dinliyor ve anahtarı kabul ediyor mu?
    private func status(_ config: Config) async -> Int? {
        var request = URLRequest(url: URL(string: config.server.url)!, timeoutInterval: 2)
        request.httpMethod = "POST"
        request.httpBody = Data(#"{"jsonrpc":"2.0","id":1,"method":"ping"}"#.utf8)
        for (name, value) in config.server.headers { request.setValue(value, forHTTPHeaderField: name) }
        return ((try? await URLSession(configuration: .ephemeral).data(for: request))?.1 as? HTTPURLResponse)?.statusCode
    }

    private func isEventually(_ expected: Int?, _ config: Config) async -> Bool {
        for _ in 0..<40 {
            if await status(config) == expected { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    @Test func arkaPlandakiKonusmaYenidenAcilanKokpiteBaglanir() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let session = UUID(), account = UUID()
        let first = try open()
        let path = try #require(first.writeConfig(for: session, account: account))
        let old = try config(path)
        #expect(await isEventually(200, old))
        first.stop()
        #expect(await isEventually(nil, old))
        // Claude konuşmayı Kokpit kapalıyken yeniden başlatırsa ayar dosyası yerinde olmalı.
        #expect(try config(path) == old)

        let second = try open(restoring: [session])
        defer { second.stop() }
        #expect(await isEventually(200, old))
        #expect(second.writeConfig(for: session, account: account) == path)
        #expect(try config(path) == old)
    }

    @Test func kapaliSekmeninVeEskiHesabinAnahtariGeriGelmez() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let closed = UUID(), gone = UUID(), moved = UUID(), account = UUID()
        let first = try open()
        let closedPath = first.writeConfig(for: closed, account: account), gonePath = first.writeConfig(for: gone, account: account)
        let movedPath = first.writeConfig(for: moved, account: account)
        let old = try [closedPath, gonePath, movedPath].map { try config($0) }
        first.revoke(closed)
        first.stop()
        #expect(await isEventually(nil, old[0]))

        let second = try open(restoring: [closed, moved])
        defer { second.stop() }
        #expect(await isEventually(200, old[2]))
        #expect(await status(old[0]) == 401)
        #expect(await status(old[1]) == 401)
        #expect(try !FileManager.default.fileExists(atPath: #require(gonePath)))
        #expect(second.writeConfig(for: moved, account: UUID()) == movedPath)
        #expect(await status(old[2]) == 401)
        #expect(try await status(config(movedPath)) == 200)
    }

    @Test func kapiyiBaskasiAldiysaAnahtarlarYenilenir() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let session = UUID(), account = UUID()
        let first = try open()
        let path = first.writeConfig(for: session, account: account)
        let old = try config(path)
        first.stop()
        #expect(await isEventually(nil, old))

        let other = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(other) }
        var reuse: Int32 = 1
        setsockopt(other, SOL_SOCKET, SO_REUSEADDR, &reuse, 4)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = old.port.bigEndian
        address.sin_addr.s_addr = INADDR_ANY
        let size = socklen_t(MemoryLayout<sockaddr_in>.size)
        #expect(withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(other, $0, size) } } == 0)
        #expect(listen(other, 4) == 0)

        let second = try open(restoring: [session])
        defer { second.stop() }
        let new = try config(path)
        #expect(new.port != old.port)
        #expect(new.server.headers["Authorization"] != old.server.headers["Authorization"])
        #expect(await isEventually(200, new))
    }

    @Test func anahtarDosyalariYalnizcaKullanicininOkumasinaAcik() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let server = try open()
        defer { server.stop() }
        let path = try #require(server.writeConfig(for: UUID(), account: UUID()))
        for file in [path, root.appending(path: "browser-server.json").path] {
            #expect(try FileManager.default.attributesOfItem(atPath: file)[.posixPermissions] as? Int == 0o600)
        }
        #expect(try FileManager.default.attributesOfItem(atPath: root.path)[.posixPermissions] as? Int == 0o700)
    }

    @Test func ortakKlasorTekUygulamanindir() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let workspace = root.appending(path: "workspace.json"), own = root.appending(path: "run/1")
        let shared = RuntimeDirectory.claimShared(beside: workspace, fallback: own)
        #expect(shared.path.hasSuffix("/run/shared"))
        #expect(RuntimeDirectory.claimShared(beside: workspace, fallback: own) == own)
        RuntimeDirectory.removeStale(in: root.appending(path: "run"))
        #expect(FileManager.default.fileExists(atPath: shared.path))
    }
}
