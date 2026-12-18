import SwiftUI

/// Claude sekmesinin konuşması, yerel metin olarak: kaydırma telefonda kalır, metin seçilebilir, Mac'teki terminal
/// telefonun boyutuna daraltılmaz. Yanıtlar Mac'teki kayda yazıldıkça gelir.
struct ConversationView: View {
    let client: RemoteClient
    let sessionID: UUID
    let isWorking: Bool
    let openTerminal: () -> Void
    @State private var feed: ChatFeed?
    @State private var awayFromBottom = false
    @State private var position = ScrollPosition(edge: .bottom)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var timedOut = false

    var body: some View {
        Group {
            if let feed, feed.state == .ready, !feed.entries.isEmpty {
                list(feed)
            } else if let feed, feed.state != .loading {
                ContentUnavailableView {
                    Label("Konuşma henüz boş", image: "kp-chat")
                } description: {
                    Text("İlk istemi aşağıdan gönder. Giriş ya da onay ekranı varsa terminalde görünür.")
                } actions: {
                    Button("Terminali aç", action: openTerminal)
                }
            } else if timedOut {
                ContentUnavailableView {
                    Label("Konuşma alınamadı", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Mac yanıt vermedi. Mac'teki Kokpit güncel olmayabilir.")
                } actions: {
                    Button("Terminali aç", action: openTerminal)
                }
            } else {
                ProgressView("Yükleniyor…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: sessionID) {
            timedOut = false
            feed = client.follow(sessionID)
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled, feed?.state == .loading { timedOut = true }
        }
        .onDisappear { client.unfollow(sessionID, feed: feed) }
    }

    private func list(_ feed: ChatFeed) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if feed.truncated {
                    Text("Konuşma uzun: yalnızca son kısmı gösteriliyor.")
                        .font(.footnote)
                        .foregroundStyle(Surface.muted)
                        .frame(maxWidth: .infinity)
                }
                ForEach(feed.entries) { entry in
                    row(entry)
                }
                if isWorking {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Claude çalışıyor…").font(.subheadline).foregroundStyle(Surface.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.top, for: .alignment)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentSize.height - geometry.visibleRect.maxY > 90
        } action: { _, away in
            awayFromBottom = away
        }
        .overlay(alignment: .bottomTrailing) {
            if awayFromBottom {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { position.scrollTo(edge: .bottom) }
                } label: {
                    Image(systemName: "arrow.down").frame(width: 30, height: 34)
                }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .accessibilityLabel("Son mesaja git").padding(12)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func row(_ entry: ChatFeed.Entry) -> some View {
        switch entry.role {
        case .user:
            Text(entry.raw)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(Surface.accent.opacity(0.14), in: .rect(cornerRadius: 14))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 40)
                .accessibilityLabel("Sen: \(entry.raw)")
        case .tool:
            ToolRow(entry: entry)
        case .assistant:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Glyph("agent", 16)
                    Text("Claude").font(.footnote.weight(.semibold))
                }.foregroundStyle(Surface.accent)
                MarkdownView(blocks: entry.blocks)
            }
        case .summary:
            DisclosureGroup("Önceki konuşmanın özeti") { MarkdownView(blocks: entry.blocks) }
                .foregroundStyle(Surface.muted)
        case .result:
            EmptyView()
        }
    }
}
