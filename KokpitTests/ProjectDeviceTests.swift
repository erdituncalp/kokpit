import Foundation
import Testing
@testable import Kokpit

/// `xcrun simctl`in yerine geçer; testler Mac'teki gerçek simülatörlere dokunmaz.
private final class FakeSimulators: @unchecked Sendable {
    private let lock = NSLock()
    private var devices: [(id: String, name: String, isRunning: Bool)]
    private var calls: [String] = []
    private let developer = FileManager.default.temporaryDirectory.appending(path: "kokpit-cihaz-\(UUID().uuidString)/Xcode.app/Contents/Developer")

    init(_ names: [String], running: Set<String> = []) {
        devices = names.map { (Self.id($0), $0, running.contains($0)) }
        try? FileManager.default.createDirectory(at: developer, withIntermediateDirectories: true)
    }

    static func id(_ name: String) -> String { "kimlik-" + name.lowercased().replacingOccurrences(of: " ", with: "-") }

    func remove(_ name: String) { lock.withLock { devices.removeAll { $0.name == name } } }
    /// Listeleme dışındaki çağrılar.
    var actions: [String] { lock.withLock { calls } }

    func run(_ path: String, _ arguments: [String]) -> DeviceHub.Output {
        lock.withLock {
            func done(_ text: String = "", status: Int32 = 0) -> DeviceHub.Output { .init(status: status, data: Data(text.utf8), error: "") }
            if path.hasSuffix("xcode-select") { return done(developer.path(percentEncoded: false).replacing(/\/$/, with: "")) }
            guard arguments.first == "simctl", arguments.count > 1 else { return done(status: 1) }
            if arguments[1] == "list" {
                let list = devices.map { ["udid": $0.id, "name": $0.name, "state": $0.isRunning ? "Booted" : "Shutdown"] }
                let json = try? JSONSerialization.data(withJSONObject: ["devices": ["com.apple.CoreSimulator.SimRuntime.iOS-27-2": list]])
                return .init(status: 0, data: json ?? Data(), error: "")
            }
            calls.append(arguments.dropFirst().prefix(2).joined(separator: " "))
            guard let index = devices.firstIndex(where: { $0.id == arguments[2] }) else { return done(status: 1) }
            switch arguments[1] {
            case "boot": devices[index].isRunning = true
            case "shutdown": devices[index].isRunning = false
            case "bootstatus": break
            default: return done(status: 1)
            }
            return done()
        }
    }
}

@MainActor
@Suite("Projenin cihazı")
struct ProjectDeviceTests {
    private struct Side { var project: Project.ID; var session: Session.ID }

    private let file = FileManager.default.temporaryDirectory.appending(path: "kokpit-cihaz-\(UUID().uuidString)/workspace.json")

    private func make(_ names: [String], running: Set<String> = []) throws -> (hub: DeviceHub, store: WorkspaceStore, simulators: FakeSimulators, a: Side, b: Side) {
        let simulators = FakeSimulators(names, running: running), store = WorkspaceStore(fileURL: file)
        store.hookContext = HookContext(settingsPath: "/tmp/yok", eventFilePath: "/tmp/yok")
        func side(_ name: String) throws -> Side {
            let project = store.addProject(at: URL(filePath: "/tmp/kokpit-\(name)"))
            return Side(project: project, session: try #require(store.addSession(.claude, to: project)))
        }
        return (DeviceHub { path, arguments, _ in simulators.run(path, arguments) }, store, simulators, try side("bir"), try side("iki"))
    }

    private func call(_ hub: DeviceHub, _ store: WorkspaceStore, _ side: Side, _ tool: String, device: String? = nil) async -> (isDone: Bool, text: String) {
        var arguments = ["platform": "ios"]
        arguments["device"] = device
        switch await hub.runTool(tool, arguments: arguments, sessionID: side.session, in: side.project, store: store) {
        case .failure(let text): return (false, text)
        case .text(let text): return (true, text)
        case .image: return (true, "")
        }
    }

    private func project(_ store: WorkspaceStore, _ side: Side) throws -> Project { try #require(store.projects.first { $0.id == side.project }) }
    private func chosen(_ hub: DeviceHub, _ store: WorkspaceStore, _ side: Side) throws -> String? { hub.chosen(.ios, in: try project(store, side))?.name }

    @Test func herProjeKendiCihaziniHatirlar() async throws {
        let (hub, store, simulators, a, b) = try make(["Telefon A", "Telefon B"])
        #expect(await call(hub, store, a, "device_open", device: "Telefon A").isDone)
        #expect(try chosen(hub, store, b) == nil)
        // Kimliğiyle de açılır; terminalden açılan simülatörün adı değil kimliği bilinir.
        #expect(await call(hub, store, b, "device_open", device: FakeSimulators.id("Telefon B").uppercased()).isDone)
        #expect(try chosen(hub, store, a) == "Telefon A" && chosen(hub, store, b) == "Telefon B")
        #expect(try project(store, a).side?.tabs.contains(.device(.ios)) == true)
        #expect(simulators.actions.filter { $0.hasPrefix("boot ") }.count == 2)
        // Adsız çağrı projenin kendi cihazını açar.
        #expect(await call(hub, store, a, "device_open").text.hasPrefix("Telefon A"))

        let reopened = WorkspaceStore(fileURL: file)
        #expect(try chosen(hub, reopened, a) == "Telefon A" && chosen(hub, reopened, b) == "Telefon B")
    }

    /// Bir projenin simülatörü silinince paneli, başka bir projenin terminalden açtığı simülatörü gösteriyordu.
    @Test func silinenCihazinYerineBaskasininkiGelmez() async throws {
        let (hub, store, simulators, a, _) = try make(["Deneme", "Baskasinin", "Eski"], running: ["Baskasinin"])
        #expect(await call(hub, store, a, "device_open", device: "Deneme").isDone)
        simulators.remove("Deneme")
        await hub.refresh(.ios)
        #expect(try chosen(hub, store, a) == nil)
        // Claude da yanlış cihaza dokunmaz, hangisini açacağını seçmesi istenir.
        let before = simulators.actions
        #expect(await call(hub, store, a, "device_screenshot").isDone == false)
        #expect(await call(hub, store, a, "device_tap").isDone == false)
        let open = await call(hub, store, a, "device_open")
        #expect(!open.isDone && open.text.contains("Baskasinin (iOS 27.2, açık)") && open.text.contains("Eski (iOS 27.2)"), "\(open.text)")
        #expect(simulators.actions == before)
        let other = try #require(hub.devices[.ios]?.first { $0.name == "Eski" })
        store.chooseDevice(other, for: a.project)
        #expect(try chosen(hub, store, a) == "Eski")
    }

    @Test func secilmemisProjedeSorulur() async throws {
        let (hub, store, _, a, b) = try make(["Telefon A", "Telefon B"], running: ["Telefon A"])
        await hub.refresh(.ios)
        #expect(try chosen(hub, store, a) == nil)
        #expect(await call(hub, store, a, "device_open", device: "Telefon A").isDone)
        let open = await call(hub, store, b, "device_open")
        let owner = try project(store, a).name
        #expect(!open.isDone && open.text.contains("Telefon A (iOS 27.2, açık, \(owner) projesi kullanıyor)"), "\(open.text)")
    }

    @Test func tekCihazVarsaSorulmaz() async throws {
        let (hub, store, _, a, _) = try make(["Tek"])
        #expect(await call(hub, store, a, "device_open").isDone)
        #expect(try chosen(hub, store, a) == "Tek")
    }

    @Test func islemYalnizcaOProjedeVeClaudeCalisirkenGorunur() async throws {
        let (hub, store, _, a, b) = try make(["Telefon A", "Telefon B"])
        func shown(_ side: Side) throws -> String? { hub.activity(.ios, in: try project(store, side), store: store) }
        store.apply(HookEvent(sessionID: a.session, name: .userPromptSubmit))
        store.apply(HookEvent(sessionID: b.session, name: .userPromptSubmit))
        #expect(await call(hub, store, a, "device_open", device: "Telefon A").isDone)
        #expect(try shown(a)?.contains("Telefon A") == true && shown(b) == nil)
        store.apply(HookEvent(sessionID: a.session, name: .stop))
        #expect(try shown(a) == nil)
        store.apply(HookEvent(sessionID: a.session, name: .userPromptSubmit))
        #expect(try shown(a) != nil)
        let device = try #require(hub.devices[.ios]?.first { $0.name == "Telefon A" })
        await hub.stop(device)
        #expect(try shown(a) == nil)
    }

    @Test func durdurYalnizcaOProjedekiClaudeuDurdurur() async throws {
        let (hub, store, simulators, a, b) = try make(["Telefon A", "Telefon B"])
        hub.setAllowsClaude(false, in: a.project)
        let refused = await call(hub, store, a, "device_open", device: "Telefon A")
        #expect(!refused.isDone && refused.text.contains("durdurdu"))
        #expect(hub.uses.isEmpty && simulators.actions.isEmpty)
        #expect(await call(hub, store, b, "device_open", device: "Telefon B").isDone)
        hub.setAllowsClaude(true, in: a.project)
        #expect(await call(hub, store, a, "device_open", device: "Telefon A").isDone)
        #expect(DeviceHub.toolNames.isSubset(of: Set(MCPProtocol.tools.compactMap { $0["name"] as? String })))
    }
}
