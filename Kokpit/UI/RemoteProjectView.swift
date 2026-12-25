import AppKit
import SwiftTerm
import SwiftUI

extension RemoteSession {
    /// Kenar çubuğu ve sekme çubuğundaki simge için yerel durum karşılığı.
    var sessionStatus: SessionStatus {
        switch status {
        case .idle: .idle
        case .working: .working
        case .waiting: .waiting(waitingText)
        case .done: .done
        }
    }
}

/// Başka bir Mac'teki projenin sekmeleri: terminaller orada çalışır, burada gösterilir ve klavye oraya gider.
struct RemoteProjectView: View {
    let store: WorkspaceStore
    let macs: RemoteMacs
    let link: RemoteProjectLink

    private var connection: RemoteMacConnection? { macs.connection(for: link.host) }
    private var project: RemoteProject? { connection?.snapshot.projects.first { $0.id == link.projectID } }
    private var sessions: [RemoteSession] { project?.sessions.filter(\.isRunning) ?? [] }
    /// Projede seçili sekme (kenar çubuğuyla ortak); Mac'teki seçimi değiştirmez.
    private var selected: UUID? {
        get { store.remoteSessionSelection[link.id] }
        nonmutating set { store.remoteSessionSelection[link.id] = newValue }
    }
    private var current: RemoteSession? {
        sessions.first { $0.id == selected } ?? sessions.first { $0.id == project?.selectedSessionID } ?? sessions.first
    }

    var body: some View {
        VStack(spacing: 0) {
            if let connection, connection.isConnected, project != nil {
                tabs(connection)
                Divider()
                if let session = current {
                    RemoteTerminal(connection: connection, sessionID: session.id, fontSize: store.preferences.fontSize)
                        .id("\(link.host)|\(session.id)")
                        .padding(.leading, 6)
                } else {
                    placeholder("Açık sekme yok", detail: "Yeni bir Claude ya da terminal sekmesi aç. Sekme \(connection.name) üzerinde çalışır.")
                }
            } else {
                unavailable
            }
        }
        .background { Surface.terminal.ignoresSafeArea() }
    }

    private func tabs(_ connection: RemoteMacConnection) -> some View {
        HStack(spacing: 2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(sessions) { session in
                        let isSelected = session.id == current?.id
                        HStack(spacing: 6) {
                            StatusIcon(status: session.sessionStatus)
                            Text(session.title.isEmpty ? (session.isClaude ? "Claude" : "Terminal") : session.title)
                                .lineLimit(1).truncationMode(.tail).frame(maxWidth: 220, alignment: .leading)
                            Button { connection.closeSession(session.id) } label: {
                                Image(systemName: "xmark").font(.caption2.weight(.semibold)).frame(width: 16, height: 16)
                            }
                            .buttonStyle(.borderless).foregroundStyle(.secondary)
                            .help("Sekmeyi \(connection.name) üzerinde kapat")
                        }
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(isSelected ? Color.primary.opacity(0.09) : .clear, in: .rect(cornerRadius: 7))
                        .contentShape(Rectangle())
                        .onTapGesture { selected = session.id }
                    }
                }
                .padding(.horizontal, 8)
            }
            Menu {
                Button("Claude oturumu aç") { connection.newSession(in: link.projectID, kind: "claude") }
                Button("Terminal aç") { connection.newSession(in: link.projectID, kind: "shell") }
            } label: {
                Glyph("add", 15)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("\(connection.name) üzerinde yeni sekme")
            .padding(.trailing, 10)
        }
        .frame(height: 40)
        .onChange(of: sessions.map(\.id)) { old, new in
            // Yeni açılan sekmeye geçilir; kapanan seçili sekmenin yerine ilki gelir.
            if let added = new.first(where: { !old.contains($0) }), !old.isEmpty { selected = added }
        }
    }

    @ViewBuilder
    private var unavailable: some View {
        if !macs.isEnabled {
            placeholder("Uzak Mac'ler kapalı", detail: "Ayarlar › Uzak Mac'ler'den aç.")
        } else if let connection {
            switch connection.phase {
            case .denied(let reason):
                placeholder("\(connection.name) bağlantıyı reddetti", detail: reason + " Ayarlar › Uzak Mac'ler'den eşleştirmeyi kaldırıp yeniden ekle.")
            case .connected:
                placeholder("Proje bulunamadı", detail: "\(link.name) artık \(connection.name) üzerindeki Kokpit'te yok. Kenar çubuğundan kaldırabilirsin.")
            case .idle, .connecting:
                placeholder("\(connection.name) bağlanıyor…", detail: nil, progress: true)
            case .failed(let reason):
                placeholder("\(connection.name) ulaşılamıyor", detail: "\(reason). Mac açık ve Tailscale'e bağlı mı? Kendiliğinden yeniden denenecek.")
            }
        } else {
            placeholder("Mac eşleşmiş değil", detail: "Bu projenin Mac'i (\(link.host)) artık eşleşmiş değil. Ayarlar › Uzak Mac'ler'den yeniden ekle.")
        }
    }

    private func placeholder(_ title: String, detail: String?, progress: Bool = false) -> some View {
        VStack(spacing: 10) {
            if progress { ProgressView().controlSize(.small) }
            Text(title).font(.title3.weight(.semibold))
            if let detail { Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Uzaktaki sekmenin terminali: çıktı Mac'ten gelir, tuşlar Mac'e gider, boyut Mac'teki terminale bildirilir.
struct RemoteTerminal: NSViewRepresentable {
    let connection: RemoteMacConnection
    let sessionID: UUID
    let fontSize: Double

    func makeNSView(context: Context) -> RemoteTerminalView {
        let view = RemoteTerminalView(frame: .zero)
        view.connection = connection
        view.sessionID = sessionID
        view.fontSize = fontSize
        view.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        view.applyTheme(dark: context.environment.colorScheme == .dark)
        let connection = connection, sessionID = sessionID
        view.onInput = { [weak connection] data in connection?.input(sessionID, data) }
        view.onSize = { [weak connection, weak view] cols, rows in
            guard let view else { return }
            connection?.fit(sessionID, owner: view, cols: cols, rows: rows)
        }
        connection.subscribe(sessionID, owner: view) { [weak view] data, reset, _, _ in
            view?.apply(data, reset: reset)
        }
        view.requestFit()
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: RemoteTerminalView, context: Context) {
        let dark = context.environment.colorScheme == .dark
        if view.isDark != dark { view.applyTheme(dark: dark) }
        if view.fontSize != fontSize {
            view.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
            view.fontSize = fontSize
        }
    }

    static func dismantleNSView(_ view: RemoteTerminalView, coordinator: ()) {
        view.connection?.unsubscribe(view.sessionID, owner: view)
    }
}

final class RemoteTerminalView: TerminalView, TerminalViewDelegate {
    var onInput: ((Data) -> Void)?
    var onSize: ((Int, Int) -> Void)?
    var isDark: Bool?
    var fontSize: Double = 0
    weak var connection: RemoteMacConnection?
    var sessionID = UUID()

    override init(frame: CGRect) {
        super.init(frame: frame)
        terminalDelegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    func applyTheme(dark: Bool) {
        nativeBackgroundColor = TerminalTheme.background(dark: dark)
        nativeForegroundColor = TerminalTheme.foreground(dark: dark)
        installColors(TerminalTheme.palette(dark: dark))
        isDark = dark
    }

    func apply(_ data: Data, reset: Bool) {
        // Tam sıfırlama: önceki bağlantıdan kalan ekran ve kipler temizlenir, saklanan çıktı baştan yazılır.
        if reset { feed(text: "\u{1B}c") }
        if !data.isEmpty { feed(byteArray: ArraySlice([UInt8](data))) }
    }

    /// Görünümün son bilinen boyutu; kütüphane her boyut değişiminde bildirir.
    private var size: (cols: Int, rows: Int)?

    /// Mac'teki terminal bu görünümün boyutuna uysun.
    func requestFit() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let size else { return }
            onSize?(size.cols, size.rows)
        }
    }

    // MARK: TerminalViewDelegate

    func send(source: TerminalView, data: ArraySlice<UInt8>) { onInput?(Data(data)) }
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        size = (newCols, newRows)
        onSize?(newCols, newRows)
    }
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        if let url = URL(string: link), ["http", "https"].contains(url.scheme?.lowercased()) { NSWorkspace.shared.open(url) }
    }
    func bell(source: TerminalView) {}
    func clipboardCopy(source: TerminalView, content: Data) {
        guard let text = String(data: content, encoding: .utf8) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}
