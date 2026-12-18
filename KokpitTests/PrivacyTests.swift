import Foundation
import Testing
@testable import Kokpit

@MainActor
struct PrivacyTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "privacy-" + UUID().uuidString)
    private var workspace: URL { root.appending(path: "workspace.json") }

    @Test func privateFiles() throws {
        let fm = FileManager.default
        defer { try? fm.removeItem(at: root) }
        let store = WorkspaceStore(fileURL: workspace)
        store.addProject(at: root)
        let folder = root.appending(path: "scrollback")
        let id = UUID()
        let file = Scrollback.file(for: id, in: folder)
        func mode(_ url: URL) throws -> Int? {
            try fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        }
        Scrollback.save("örnek", for: id, in: folder)
        #expect(try mode(workspace) == 0o600)
        #expect(try mode(folder) == 0o700)
        #expect(try mode(file) == 0o600)
        #expect(Scrollback.load(id, in: folder) == "örnek")
        try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(Scrollback.load(id, in: folder) == nil)
        try fm.removeItem(at: file)
        let before = try Data(contentsOf: workspace)
        try fm.createSymbolicLink(at: file, withDestinationURL: workspace)
        #expect(Scrollback.load(id, in: folder) == nil)
        Scrollback.save("yeni", for: id, in: folder)
        #expect(try Data(contentsOf: workspace) == before)
        #expect(Scrollback.removeAll(in: folder))
        #expect(!fm.fileExists(atPath: file.path))
        #expect(Scrollback.removeAll(in: folder))
        try fm.createSymbolicLink(at: folder, withDestinationURL: root)
        Scrollback.save("örnek", for: id, in: folder)
        #expect(!fm.fileExists(atPath: root.appending(path: file.lastPathComponent).path))
    }

    @Test func browserOwnership() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = WorkspaceStore(fileURL: workspace)
        let project = store.addProject(at: root)
        let first = store.account(nil).id
        let second = store.addAccount(name: "B", configDir: root.path, tint: .pink)
        let a = try #require(store.addSession(.claude, account: first))
        let b = try #require(store.addSession(.claude, account: second))
        #expect(store.browserProject(for: a, authorizedAccount: first)?.id == project)
        #expect(store.browserProject(for: b, authorizedAccount: first) == nil)
        #expect(store.browserProject(for: b, authorizedAccount: second) == nil)
        store.setAccount(second, for: project)
        #expect(store.browserProject(for: a, authorizedAccount: first) == nil)
        #expect(store.browserProject(for: b, authorizedAccount: second)?.id == project)
    }

    @Test func browserCredentials() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let a = UUID(), b = UUID(), owner = UUID()
        var calls = 0
        let server = try MCPServer(directory: root) { session, account, _, _ in
            #expect(session == a && account == owner)
            calls += 1
            return .text("ok")
        }
        defer { server.stop() }
        let file = try #require(server.writeConfig(for: a, account: owner))
        let config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: URL(filePath: file)))
        let bearer = try #require(config.mcpServers["kokpit-browser"]?.headers["Authorization"])
        #expect(server.writeConfig(for: b, account: owner) != nil)
        var request = HTTPRequest(method: "POST", path: "/mcp", headers: ["authorization": bearer, "x-kokpit-session": b.uuidString],
                                  body: Data(#"{"id":1,"method":"tools/call","params":{"name":"read_page"}}"#.utf8))
        #expect(await server.handle(request).0 == "401 Unauthorized")
        request.headers["x-kokpit-session"] = a.uuidString
        request.headers["origin"] = "https://example.invalid"
        #expect(await server.handle(request).0 == "403 Forbidden")
        request.headers["origin"] = nil
        #expect(await server.handle(request).0 == "200 OK")
        server.revoke(a)
        #expect(!FileManager.default.fileExists(atPath: file))
        #expect(await server.handle(request).0 == "401 Unauthorized")
        #expect(calls == 1)
    }

    private struct Config: Decodable {
        struct Server: Decodable { let headers: [String: String] }
        let mcpServers: [String: Server]
    }

    @Test func verifiedTunnelAndLink() {
        let host = "100.64.2.3"
        let status = #"{"BackendState":"Running","Self":{"Online":true,"TailscaleIPs":["100.64.2.3"]}}"#
        #expect(RemoteNetwork.verifiedAddress(status: Data(status.utf8), tunnelAddresses: [host]) == host)
        #expect(RemoteNetwork.verifiedAddress(status: Data(status.utf8), tunnelAddresses: ["100.64.2.4"]) == nil)
        for invalid in ["{}", status.replacingOccurrences(of: "true", with: "false"), status.replacingOccurrences(of: "Running", with: "Stopped")] {
            #expect(RemoteNetwork.verifiedAddress(status: Data(invalid.utf8), tunnelAddresses: [host]) == nil)
        }
        let link = RemotePairing(host: host, port: 47615, token: RemoteToken.generate()).link
        for invalid in ["127.0.0.1", "192.168.1.1", "100.64.2.300", "100.64.02.3", "100.64.2..3", "example.com"] {
            #expect(RemotePairing(link: link.replacingOccurrences(of: host, with: invalid)) == nil)
        }
        #expect(RemotePairing(link: link + "&h=" + host) == nil)
        #expect(RemotePairing(link: link.replacingOccurrences(of: "47615", with: "0")) == nil)
    }

    @Test func phoneAccessFailsClosed() async throws {
        let fm = FileManager.default
        defer { try? fm.removeItem(at: root) }
        let store = WorkspaceStore(fileURL: workspace)
        let access = RemoteAccess(store: store, usage: UsageMonitor(), workspace: workspace, temporary: root, addressProvider: { nil })
        defer { access.stop() }
        let file = RemoteToken.fileURL(workspace: workspace)
        access.apply()
        #expect(!fm.fileExists(atPath: file.path))
        store.preferences.remoteAccess = true
        access.apply()
        for _ in 0..<50 where access.failure == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(access.failure != nil && access.addresses.isEmpty && access.pairing == nil)
        #expect(!fm.fileExists(atPath: root.appending(path: "tap").path))
        let old = try #require(RemoteToken.load(from: file))
        store.preferences.remoteAccess = false
        access.apply()
        #expect(RemoteToken.load(from: file) == old)
        access.resetPairing()
        let new = try #require(RemoteToken.load(from: file))
        #expect(new != old)
        try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        store.preferences.remoteAccess = true
        access.apply()
        #expect(!store.preferences.remoteAccess && access.failure != nil)
        #expect(RemoteToken.load(from: file) == nil)
        try fm.removeItem(at: file)
        try fm.createDirectory(at: file, withIntermediateDirectories: false)
        access.resetPairing()
        #expect(access.failure != nil && access.pairing == nil)
        let server = RemoteServer(store: store, usage: UsageMonitor(), token: new)
        #expect(throws: URLError.self) { try server.listen(host: "0.0.0.0", port: 47615) }
        server.stop()
        #expect(throws: URLError.self) { try server.listen(host: "127.0.0.1", port: 47615) }
    }
}
