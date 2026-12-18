import SwiftUI

struct ChangesPane: View {
    let store: WorkspaceStore
    let turns: TurnLog
    let project: Project
    let session: Session?
    /// Proje kökü depo olmadığında seçilen alt depo; verilirse oturumun klasörü yerine buna bakılır.
    var repository: String? = nil

    private enum Confirmation: Identifiable {
        case merge, removeWorktree, undoTurn
        var id: Self { self }
    }

    /// Gösterilen tur; `nil`: son commit'e göre bütün değişiklikler.
    @State private var turnID: Int?
    /// Geri almadan hemen önceki durum; "geri almayı geri al" için.
    @State private var undone: (tree: String, directory: String)?
    @State private var pullRequest: PullRequestStatus?
    @State private var isOpeningPullRequest = false
    @State private var pullRequestTitle = ""
    @State private var pullRequestBody = ""

    private var sessionTurns: [Turn] {
        guard store.preferences.recordsClaudeTurns else { return [] }
        return session.flatMap { turns.turns[$0.id] } ?? []
    }
    private var turnRange: (from: String, to: String?)? {
        guard store.preferences.recordsClaudeTurns, let session, let turnID else { return nil }
        return turns.range(of: turnID, in: session.id)
    }
    private var isWorking: Bool { session.map { store.status(of: $0.id) == .working } ?? false }

    @State private var model = ChangesModel()
    @State private var isCommitting = false
    @State private var message = ""
    @State private var confirmation: Confirmation?
    @State private var notice: String?
    @State private var isBusy = false
    /// Commit dışında bırakılan dosyalar; varsayılan olarak hepsi seçilidir.
    @State private var excluded: Set<String> = []

    private var directory: String { repository ?? session.map { store.directory(of: $0, in: project) } ?? project.path }
    private var worktree: (path: String, branch: String)? {
        guard let path = session?.worktreePath, let branch = session?.branch else { return nil }
        return (path, branch)
    }
    /// Klasör ya da oturum durumu değişince (örneğin Claude bir turu bitirince) liste yenilenir.
    private var refreshKey: String {
        "\(directory)|\(session.map { String(describing: store.status(of: $0.id)) } ?? "")|\(turnID ?? 0)|\(sessionTurns.last?.id ?? 0)"
    }

    private func reload() async {
        // Seçili tur listeden düştüyse bütün değişikliklere dönülür.
        if turnID != nil, turnRange == nil { turnID = nil }
        await model.refresh(directory: directory, turn: turnRange)
    }

    private func label(for turn: Turn) -> String {
        let time = turn.date.formatted(date: .omitted, time: .shortened)
        return turn.id == sessionTurns.last?.id ? "Son tur · \(time)" : "Tur \(turn.id) · \(time)"
    }

    var body: some View {
        let files = model.changeSet.files
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Label("Değişiklikler", image: "kp-changes")
                    .font(.headline).lineLimit(1).layoutPriority(1)
                if !sessionTurns.isEmpty {
                    Picker("Kapsam", selection: $turnID) {
                        Text("Bütün değişiklikler").tag(Int?.none)
                        ForEach(sessionTurns.reversed()) { turn in Text(label(for: turn)).tag(Int?.some(turn.id)) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .help("Bütün değişiklikler son commit'e göredir; bir tur seçersen yalnızca o istemden sonra değişenler görünür")
                }
                if let branch = model.changeSet.branch { chip(branch, symbol: "arrow.triangle.branch").lineLimit(1).truncationMode(.middle).help(branch) }
                if worktree != nil { chip("worktree", symbol: "square.on.square") }
                Spacer()
                if !files.isEmpty {
                    Text("\(files.count) dosya").foregroundStyle(.secondary).lineLimit(1)
                    Text("+\(files.compactMap(\.added).reduce(0, +))").foregroundStyle(Surface.done)
                    Text("−\(files.compactMap(\.removed).reduce(0, +))").foregroundStyle(.red)
                }
                Button {
                    Task {
                        await reload()
                        pullRequest = await GitHubService.pullRequest(in: directory)
                    }
                } label: { Glyph("refresh", 15) }
                    .help("Değişiklikleri yeniden oku")
                    .accessibilityLabel("Yenile")
                PanelCloseButton(title: "Değişiklikleri kapat (⌘D)") { store.togglePanel(.changes) }
            }
            .font(.callout)
            .monospacedDigit()
            .padding(10)
            Divider()
            if !model.changeSet.isRepository {
                ContentUnavailableView {
                    Label { Text(model.isLoading ? "Okunuyor…" : "Git deposu bulunamadı") } icon: { Glyph("folder", 32) }
                } description: {
                    Text(directory.abbreviatingHome).lineLimit(2).truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if files.isEmpty {
                ContentUnavailableView {
                    Label { Text("Değişiklik yok") } icon: { Glyph("done", 32).foregroundStyle(Surface.done) }
                } description: {
                    Text(turnID == nil ? "Çalışma kopyası son commit ile aynı." : "Bu turda hiçbir dosya değişmedi.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(files, selection: $model.selectedPath) { file in
                    HStack(spacing: 8) {
                        if turnID == nil {
                            Toggle("Commit'e kat", isOn: Binding { !excluded.contains(file.path) } set: { isOn in
                                if isOn { excluded.remove(file.path) } else { excluded.insert(file.path) }
                            })
                            .toggleStyle(.checkbox)
                            .labelsHidden()
                            .help("Bu dosyayı commit'e kat")
                        }
                        Text(file.status).font(.caption.monospaced()).foregroundStyle(.secondary).frame(width: 22, alignment: .leading)
                        Text(file.path).font(.callout.monospaced()).lineLimit(1).truncationMode(.head)
                        Spacer()
                        if let added = file.added { Text("+\(added)").foregroundStyle(Surface.done) }
                        if let removed = file.removed { Text("−\(removed)").foregroundStyle(.red) }
                    }
                    .font(.caption)
                    .tag(file.path)
                }
                .scrollContentBackground(.hidden)
                .frame(height: min(CGFloat(files.count) * 26 + 14, 170))
                Divider()
                GeometryReader { geometry in
                    ScrollView([.vertical, .horizontal]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(model.diff) { line in
                                diffRow(line)
                                    .contextMenu {
                                        Button("Bu satırı Claude'a gönder") {
                                            store.requestInput("`\(model.selectedPath ?? "")` dosyasındaki şu satır hakkında:\n\(line.text)\n")
                                        }
                                        .disabled(store.activeSession == nil || line.kind == .hunk || line.kind == .header)
                                    }
                            }
                        }
                        .frame(minWidth: geometry.size.width, alignment: .leading)
                        .padding(.vertical, 6)
                    }
                }
                .background(Surface.terminal)
            }
            if let text = model.errorMessage ?? notice {
                Divider()
                HStack(spacing: 8) {
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(model.errorMessage == nil ? Color.secondary : Color.red)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if store.preferences.recordsClaudeTurns, let undone, undone.directory == directory, model.errorMessage == nil {
                        Button("Geri almayı geri al") { redo(undone.tree) }
                            .controlSize(.small)
                            .disabled(isBusy || isWorking)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            Divider()
            if turnID != nil {
                HStack(spacing: 8) {
                    Button(turnID == sessionTurns.last?.id ? "Bu turu geri al…" : "Bu tura kadar geri al…", role: .destructive) { confirmation = .undoTurn }
                        .disabled(files.isEmpty && turnID == sessionTurns.last?.id || isBusy || isWorking)
                        .help(isWorking ? "Claude çalışırken geri alınmaz" : "Dosyaları bu istemden önceki haline döndürür")
                    Text("Yalnızca bu turda değişenler gösteriliyor.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Bütün değişiklikler") { turnID = nil }
                }
                .padding(10)
            } else {
            HStack(spacing: 8) {
                Button("Commit et…") {
                    message = ""
                    isCommitting = true
                }
                .buttonStyle(.borderedProminent)
                .disabled(files.allSatisfy { excluded.contains($0.path) } || isBusy)
                if !files.isEmpty {
                    let chosen = files.count { !excluded.contains($0.path) }
                    Text(chosen == files.count ? "bütün dosyalar" : "\(chosen) / \(files.count) dosya seçili")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if worktree != nil {
                    Button("Ana dala birleştir…") { confirmation = .merge }
                        .disabled(!files.isEmpty || isBusy)
                        .help(files.isEmpty ? "Bu dalı proje klasöründeki dala birleştirir" : "Önce değişiklikleri commit et")
                    Spacer()
                    Button("Worktree'yi sil…", role: .destructive) { confirmation = .removeWorktree }
                        .disabled(!files.isEmpty || isBusy)
                        .help(files.isEmpty ? "Klasörü kaldırır; dal silinmez" : "Commit edilmemiş değişiklik varken silinmez")
                } else {
                    Spacer()
                }
                pullRequestControl
            }
            .padding(10)
            }
        }
        .background(Surface.panel)
        .task(id: refreshKey) { await reload() }
        .onChange(of: directory) { expireUndo() }
        .onChange(of: isWorking) { if isWorking { expireUndo() } }
        // PR durumu ağdan sorulur; yalnızca klasör ya da dal değişince ve Claude bir turu bitirince yenilenir.
        .task(id: "\(directory)|\(model.changeSet.branch ?? "")|\(isWorking)") {
            pullRequest = model.changeSet.branch == nil ? nil : await GitHubService.pullRequest(in: directory)
        }
        // Geliştirme yardımı: `-lastturn` yeni tur kaydedilince onu seçer.
        .onChange(of: sessionTurns.last?.id) { _, id in
            if ProcessInfo.processInfo.arguments.contains("-lastturn") { turnID = id }
        }
        .sheet(isPresented: $isCommitting) { commitSheet(files) }
        .sheet(isPresented: $isOpeningPullRequest) { pullRequestSheet }
        .confirmationDialog(confirmationTitle, isPresented: Binding { confirmation != nil } set: { if !$0 { confirmation = nil } }, presenting: confirmation) { kind in
            switch kind {
            case .merge: Button("Birleştir") { perform(kind) }
            case .removeWorktree: Button("Worktree'yi sil", role: .destructive) { perform(kind) }
            case .undoTurn: Button("Geri al", role: .destructive) { perform(kind) }
            }
        } message: { kind in
            switch kind {
            case .undoTurn: Text("Dosyalar bu istemden önceki haline döner: o andan beri değişen dosyalar eski içeriğine gelir, sonradan eklenenler silinir. Bu arada elle yaptığın değişiklikler de geri alınır. Commit'lere ve dallara dokunulmaz; hemen ardından \"Geri almayı geri al\" ile vazgeçebilirsin.")
            case .merge: Text("\(worktree?.branch ?? "") dalı \(project.path) klasöründeki dala birleştirilir. Çakışma çıkarsa birleştirme geri alınır.")
            case .removeWorktree: Text("\(worktree?.path ?? "") klasörü kaldırılır ve sekme kapanır. \(worktree?.branch ?? "") dalı ve commit'leri silinmez.")
            }
        }
    }

    private var confirmationTitle: String {
        switch confirmation {
        case .merge: "Dal birleştirilsin mi?"
        case .removeWorktree: "Worktree silinsin mi?"
        case .undoTurn: "Bu turdaki değişiklikler geri alınsın mı?"
        case nil: ""
        }
    }

    /// Dalın pull request'i varsa durumunu, yoksa açma düğmesini gösterir. Ana dalda gösterilmez.
    @ViewBuilder
    private var pullRequestControl: some View {
        if let branch = model.changeSet.branch, !["main", "master"].contains(branch) {
            if let pullRequest, let url = URL(string: pullRequest.url) {
                Link(destination: url) {
                    Label("PR #\(pullRequest.number) · \(pullRequest.checksLabel)",
                          systemImage: pullRequest.failed > 0 ? "xmark.circle.fill" : pullRequest.pending > 0 ? "clock" : "checkmark.circle.fill")
                }
                .foregroundStyle(pullRequest.failed > 0 ? Color.red : Color.accentColor)
                .help("Pull request'i tarayıcıda aç")
            } else {
                Button("PR aç…") {
                    pullRequestTitle = ""
                    pullRequestBody = ""
                    isOpeningPullRequest = true
                }
                .disabled(isBusy)
                .help("Dalı origin'e gönderir ve GitHub'da pull request açar (gh gerekir)")
            }
        }
    }

    private var pullRequestSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pull request aç").font(.headline)
            Text("\(model.changeSet.branch ?? "") dalı origin'e gönderilir ve GitHub'da pull request açılır. Yalnızca commit edilmiş değişiklikler gider\(model.changeSet.files.isEmpty ? "." : "; commit edilmemiş \(model.changeSet.files.count) dosya gitmez.") GitHub'ın `gh` aracı ve onun girişi kullanılır.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Başlık", text: $pullRequestTitle)
                .textFieldStyle(.roundedBorder)
            TextField("Açıklama (isteğe bağlı)", text: $pullRequestBody, axis: .vertical)
                .lineLimit(4...10)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Vazgeç", role: .cancel) { isOpeningPullRequest = false }
                Button("Gönder ve PR aç") {
                    isOpeningPullRequest = false
                    let title = pullRequestTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    let body = pullRequestBody
                    let branch = model.changeSet.branch ?? ""
                    let directory = directory
                    run("Pull request açıldı.") { () async throws(GitFailure) in
                        let url = try await GitHubService.createPullRequest(title: title, body: body, branch: branch, in: directory)
                        notice = "Pull request açıldı: \(url)"
                        pullRequest = await GitHubService.pullRequest(in: directory)
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(pullRequestTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    /// Geri alınan durumu yeniden kurar.
    private func redo(_ tree: String) {
        let directory = directory
        run("Geri alma iptal edildi; dosyalar önceki haline döndü.") { () async throws(GitFailure) in
            guard let current = await GitService.snapshot(in: directory) else {
                throw GitFailure(message: "Şu anki durum okunamadı; hiçbir şey değiştirilmedi.")
            }
            try await GitService.restore(to: tree, from: current, in: directory)
            undone = nil
        }
    }

    /// Geri almanın üstüne yeni iş geldi (yeni tur, commit, başka klasör): artık "geri almayı geri al" o işi de silerdi.
    private func expireUndo() {
        undone = nil
    }

    private func chip(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.monospaced())
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(.quaternary, in: Capsule())
    }

    private func diffRow(_ line: DiffLine) -> some View { DiffLineRow(line: line) }

    private func commitSheet(_ files: [ChangedFile]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Commit").font(.headline)
            let chosen = files.filter { !excluded.contains($0.path) }
            Text(chosen.count == files.count
                ? "\(files.count) dosyadaki bütün değişiklikler \(model.changeSet.branch ?? "geçerli") dalına commit edilir."
                : "Seçili \(chosen.count) dosya \(model.changeSet.branch ?? "geçerli") dalına commit edilir; diğer \(files.count - chosen.count) dosya olduğu gibi kalır.")
                .foregroundStyle(.secondary)
            TextField("Commit iletisi", text: $message, axis: .vertical)
                .lineLimit(3...8)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Vazgeç", role: .cancel) { isCommitting = false }
                Button("Commit et") {
                    isCommitting = false
                    let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
                    let chosen = files.filter { !excluded.contains($0.path) }.map(\.path)
                    let all = chosen.count == files.count
                    expireUndo()
                    run("Commit edildi.") { () async throws(GitFailure) in
                        if all {
                            try await GitService.commitAll(message: text, in: directory)
                        } else {
                            try await GitService.commit(message: text, files: chosen, in: directory)
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private func perform(_ kind: Confirmation) {
        if kind == .undoTurn {
            guard let session, let turnID, let range = turnRange else { return }
            let directory = directory
            run("Geri alındı.") { () async throws(GitFailure) in
                // Önce şu anki durum kaydedilir: hem neyin değiştiğini bilmek hem de vazgeçebilmek için.
                guard let current = await GitService.snapshot(in: directory) else {
                    throw GitFailure(message: "Şu anki durum kaydedilemedi; hiçbir şey değiştirilmedi.")
                }
                try await GitService.restore(to: range.from, from: current, in: directory)
                undone = (current, directory)
                turns.truncate(session.id, from: turnID)
                self.turnID = nil
            }
            return
        }
        guard let worktree, let session else { return }
        switch kind {
        case .undoTurn: break
        case .merge:
            run("\(worktree.branch) birleştirildi.") { () async throws(GitFailure) in try await GitService.merge(branch: worktree.branch, into: project.path) }
        case .removeWorktree:
            // Sekmenin süreci klasörün içinde çalışır; önce sekme kapanır.
            store.closeSession(session.id)
            Task {
                do throws(GitFailure) {
                    try await GitService.removeWorktree(at: worktree.path, repository: project.path)
                } catch {
                    store.errorMessage = "Worktree kaldırılamadı: \(error.message)\nKlasör yerinde duruyor: \(worktree.path)"
                }
            }
        }
    }

    private func run(_ success: String, _ operation: @escaping () async throws(GitFailure) -> Void) {
        isBusy = true
        notice = nil
        model.errorMessage = nil
        Task {
            do throws(GitFailure) {
                try await operation()
                // İşlem kendi iletisini yazdıysa o kalır.
                if notice == nil { notice = success }
            } catch {
                notice = nil
                model.errorMessage = error.message
            }
            isBusy = false
            await reload()
        }
    }
}
