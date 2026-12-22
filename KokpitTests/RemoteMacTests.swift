import Foundation
import Testing
@testable import Kokpit

/// Başka Mac'teki Kokpit'e bağlanmak: proje bağlantıları, seçim ve gerçek sunucuyla uçtan uca bağlantı.
@MainActor
struct RemoteMacTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "uzakmac-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func link(_ host: String = "100.64.0.7", name: String = "api") -> RemoteProjectLink {
        RemoteProjectLink(host: host, projectID: UUID(), name: name, path: "/Users/x/Projects/\(name)")
    }

    @Test func uzakProjeEklenirSecilirVeKaldirilir() throws {
        let store = WorkspaceStore(fileURL: folder.appending(path: "workspace.json"))
        #expect(Preferences().remoteMacs == false)
        let local = store.addProject(at: folder)
        let api = link()
        store.toggleRemoteProject(api)
        #expect(store.remoteProjects == [api])
        // Eklenen proje seçilir; yerel proje görünümü arkada kalır.
        #expect(store.selectedRemote == api && store.coversProject && !store.showsOverview)
        store.showsOverview = true
        #expect(store.selectedRemoteID == nil && store.coversProject)
        store.selectedRemoteID = api.id
        #expect(!store.showsOverview)
        store.selectProject(local)
        #expect(store.selectedRemoteID == nil && !store.coversProject)

        // Mac'te yeniden adlandırılan proje yeni adını alır; durum dosyasında saklanır.
        store.refreshRemoteProjects(host: api.host, projects: [RemoteProject(id: api.projectID, name: "api-yeni", path: "/yeni")])
        let reloaded = WorkspaceStore(fileURL: folder.appending(path: "workspace.json"))
        #expect(reloaded.remoteProjects.map(\.name) == ["api-yeni"])
        #expect(reloaded.remoteProjects.first?.path == "/yeni")

        // Eşleştirmesi kaldırılan Mac'in projeleri çıkar, diğerleri kalır.
        let other = link("100.64.0.8", name: "web")
        store.toggleRemoteProject(other)
        store.removeRemoteProjects(host: api.host)
        #expect(store.remoteProjects.map(\.host) == ["100.64.0.8"])
        store.toggleRemoteProject(other)
        #expect(store.remoteProjects.isEmpty && store.selectedRemoteID == nil)
    }

    @Test func eskiDurumDosyasiUzakProjesizAcilir() throws {
        let data = Data(#"{"projects":[],"accounts":[],"prompts":[],"preferences":{}}"#.utf8)
        let state = try JSONDecoder().decode(WorkspaceState.self, from: data)
        #expect(state.remoteProjects.isEmpty)
        #expect(state.preferences.remoteMacs == false)
    }

    /// Eşleştirme dosyası yalnızca sahibinin okuyabildiği dosyadan okunur; geçersiz kayıtlar atılır.
    @Test func eslestirmeDosyasiDenetlenir() throws {
        let file = folder.appending(path: "remote-macs")
        let token = RemoteToken.generate()
        let saved = [RemoteMacs.Saved(host: "100.64.0.7", port: 47615, token: token, name: "Ev"),
                     RemoteMacs.Saved(host: "192.168.1.5", port: 47615, token: token, name: "Yerel ağ"),
                     RemoteMacs.Saved(host: "100.64.0.9", port: 47615, token: "kisa", name: "Bozuk")]
        try PrivateFile.write(try JSONEncoder().encode(saved), to: file)
        #expect(RemoteMacs.load(from: file).map(\.name) == ["Ev"])
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(RemoteMacs.load(from: file).isEmpty)
    }

    /// Gerçek sunucuya bağlanır: proje listesi gelir, sekme açılır ve kapanır; yanlış anahtar reddedilir.
    @Test func uzakMacinSekmeleriYonetilir() async throws {
        let store = WorkspaceStore(fileURL: folder.appending(path: "workspace.json"))
        let projectID = store.addProject(at: folder)
        let token = RemoteToken.generate()
        let server = RemoteServer(store: store, usage: UsageMonitor(), token: token)
        let port = try freeLoopbackPort()
        try server.listen(host: "127.0.0.1", port: port)
        server.observe()
        defer { server.stop() }
        try await Task.sleep(for: .milliseconds(200))

        let connection = RemoteMacConnection(pairing: .init(host: "127.0.0.1", port: port, token: token, name: "Ev"))
        defer { connection.stop() }
        connection.connect()
        for _ in 0..<100 where !connection.isConnected { try await Task.sleep(for: .milliseconds(30)) }
        #expect(connection.isConnected)
        #expect(connection.snapshot.projects.map(\.id) == [projectID])

        #expect(connection.newSession(in: projectID, kind: "shell"))
        for _ in 0..<100 where store.projects.first?.sessions.isEmpty != false { try await Task.sleep(for: .milliseconds(30)) }
        let session = try #require(store.projects.first?.sessions.first)
        #expect(session.kind == .shell)
        for _ in 0..<100 where connection.snapshot.projects.first?.sessions.isEmpty != false { try await Task.sleep(for: .milliseconds(30)) }
        #expect(connection.snapshot.projects.first?.sessions.map(\.id) == [session.id])

        #expect(connection.closeSession(session.id))
        for _ in 0..<100 where store.projects.first?.sessions.isEmpty == false { try await Task.sleep(for: .milliseconds(30)) }
        #expect(store.projects.first?.sessions.isEmpty == true)

        let intruder = RemoteMacConnection(pairing: .init(host: "127.0.0.1", port: port, token: RemoteToken.generate(), name: "Ev"))
        defer { intruder.stop() }
        intruder.connect()
        for _ in 0..<100 { if case .connecting = intruder.phase { try await Task.sleep(for: .milliseconds(30)) } else { break } }
        #expect(!intruder.isConnected)
        #expect(intruder.snapshot.projects.isEmpty)
    }
}
