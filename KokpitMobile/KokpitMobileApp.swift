import SwiftUI

@main
struct KokpitMobileApp: App {
    @State private var client = RemoteClient()
    @State private var requested: RemotePairing?
    @State private var pairingFailed = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if client.pairing == nil {
                    PairingView(client: client)
                } else {
                    SessionListView(client: client)
                }
            }
            .tint(Surface.accent)
            .environment(\.locale, Locale(identifier: "tr"))
            .onOpenURL { url in
                guard client.pairing == nil else { return }
                requested = RemotePairing(link: url.absoluteString)
            }
            .alert("Bu Mac ile eşleştirilsin mi?", isPresented: Binding(
                get: { requested != nil && client.pairing == nil },
                set: { if !$0 { requested = nil } }
            ), presenting: requested) { pairing in
                Button("Eşleştir") { pairingFailed = !client.pair(pairing) }
                Button("Vazgeç", role: .cancel) {}
            } message: { pairing in
                Text("Yalnızca kendi Mac’indeki Kokpit’ten aldığın bağlantıyı onayla. Adres \(pairing.host).")
            }
            .alert("Eşleştirme Anahtar Zinciri’ne kaydedilemedi.", isPresented: $pairingFailed) {
                Button("Tamam") {}
            }
            .task { client.restore(); if client.pairing != nil { requested = nil } }
            .onChange(of: scenePhase) {
                // Arka plandan dönünce kopmuş bağlantı yeniden kurulur.
                if scenePhase == .background { client.tailnet.noteBackground() }
                if scenePhase == .active { client.becameActive() }
            }
        }
    }
}
