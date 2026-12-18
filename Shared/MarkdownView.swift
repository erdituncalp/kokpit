import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Yanıt metnini bloklarıyla çizer: başlıklar, listeler, tablolar, kod blokları, alıntılar.
struct MarkdownView: View {
    let blocks: [MarkdownBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(Markdown.inline(text))
                .font(level <= 1 ? .title2.bold() : level == 2 ? .title3.bold() : .headline)
                .textSelection(.enabled)
                .padding(.top, level <= 2 ? 6 : 2)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(Markdown.inline(text))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .list(let items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(item.marker)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text(Markdown.inline(item.text))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, CGFloat(item.level) * 18)
                }
            }
        case .code(let language, let text):
            CodeBlock(language: language, text: text)
        case .table(let header, let rows):
            table(header: header, rows: rows)
        case .quote(let text):
            Text(Markdown.inline(text))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.leading, 12)
                .overlay(alignment: .leading) { Rectangle().fill(.tertiary).frame(width: 3) }
        case .rule:
            Divider().padding(.vertical, 2)
        }
    }

    private func table(header: [String], rows: [[String]]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(Array(header.enumerated()), id: \.offset) { _, cell in
                        self.cell(cell).fontWeight(.semibold)
                    }
                }
                .background(.quaternary.opacity(0.6))
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in self.cell(cell) }
                    }
                }
            }
            .clipShape(.rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
        }
    }

    private func cell(_ text: String) -> some View {
        Text(Markdown.inline(text))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 340, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
    }
}

/// Kod bloğu: eş aralıklı, renkli, yatay kayar; üstünde dili ve kopyalama düğmesi vardır.
struct CodeBlock: View {
    let language: String?
    let text: String
    var maxHeight: CGFloat?
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(language ?? "")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button(copied ? "Kopyalandı" : "Kopyala", systemImage: copied ? "checkmark" : "square.on.square") { copy() }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(copied ? "Kopyalandı" : "Kodu kopyala")
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            Divider()
            ScrollView(maxHeight == nil ? .horizontal : [.horizontal, .vertical], showsIndicators: maxHeight != nil) {
                Text(SyntaxHighlighter.highlight(text, language: language))
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: maxHeight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }

    private func copy() {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

/// İstem kutusu: içerik üzerinde yüzen cam bir alan, yanında durdurma ve gönderme düğmeleri.
struct Composer: View {
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var height
    private var maxLines: Int { height == .compact ? 2 : 5 }
    #else
    private let maxLines = 8
    #endif
    let placeholder: String
    /// Claude'un önerdiği istem: kutu boşken ipucu olarak görünür; boş gönderilirse o gönderilir.
    var suggestion: String? = nil
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    let canSend: Bool
    let isWorking: Bool
    let onSend: () -> Void
    let onStop: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                HStack(alignment: .bottom, spacing: 6) {
                    field
                        .textFieldStyle(.plain)
                        .lineLimit(1...maxLines)
                        .focused(focus)
                    if text.isEmpty, let suggestion {
                        Button {
                            text = suggestion
                        } label: {
                            Image(systemName: "arrow.right.to.line").font(.callout)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("Öneriyi düzenlemek için kutuya al (Tab)")
                        .accessibilityLabel("Öneriyi kutuya al")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
                if isWorking {
                    Button(action: onStop) {
                        Image(systemName: "stop.fill").frame(width: 20, height: 28)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .tint(.red)
                    .help("Claude'u durdur (Esc)")
                    .accessibilityLabel("Claude'u durdur")
                }
                Button(action: onSend) {
                    Glyph("send", 20).frame(width: 20, height: 28)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .disabled(!canSend)
                .help("Gönder")
                .accessibilityLabel("Gönder")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var field: some View {
        #if os(macOS)
        // Return gönderir; yeni satır için ⌥Return. Kutu boşken Tab öneriyi kutuya alır.
        TextField(suggestion ?? placeholder, text: $text, axis: .vertical)
            .onSubmit(onSend)
            .onKeyPress(.tab) {
                guard text.isEmpty, let suggestion else { return .ignored }
                text = suggestion
                return .handled
            }
        #else
        TextField(suggestion ?? placeholder, text: $text, axis: .vertical)
        #endif
    }
}

/// Araç çağrısı: kapalıyken tek satır (ad ve ne üzerinde çalıştığı); tıklanınca komutun tamamı ve çıktısı açılır.
struct ToolRow: View {
    let entry: ChatFeed.Entry
    @State private var isOpen = false

    private var parts: (name: String, summary: String) {
        guard let range = entry.raw.range(of: ": ") else { return (entry.raw, "") }
        return (String(entry.raw[..<range.lowerBound]), String(entry.raw[range.upperBound...]))
    }

    private var canOpen: Bool { entry.detail != nil || entry.result != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy(duration: 0.18)) { isOpen.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .opacity(canOpen ? 1 : 0)
                    if entry.isError {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(Surface.waiting)
                    } else {
                        icon
                    }
                    Text(parts.name).fontWeight(.medium)
                    Text(parts.summary)
                        .font(.callout.monospaced())
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .font(.callout)
                .foregroundStyle(Surface.muted)
                #if os(iOS)
                .frame(minHeight: canOpen ? 44 : 26)
                #endif
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!canOpen)
            .accessibilityLabel("\(parts.name): \(parts.summary)")
            .accessibilityValue(isOpen ? "açık" : "kapalı")
            .accessibilityHint(canOpen ? "Ayrıntıyı ve çıktıyı gösterir" : "")
            if isOpen {
                VStack(alignment: .leading, spacing: 6) {
                    if let detail = entry.detail { CodeBlock(language: nil, text: detail, maxHeight: 220) }
                    if let result = entry.result {
                        Text(entry.isError ? "Hata" : "Çıktı").font(.caption).foregroundStyle(.secondary)
                        CodeBlock(language: nil, text: result, maxHeight: 260)
                    }
                }
                .padding(.leading, 18)
            }
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch parts.name {
        case "Bash": Glyph("terminal")
        case "Read": Image(systemName: "doc.text")
        case "Edit", "Write", "NotebookEdit": Image(systemName: "pencil")
        case "Grep", "Glob", "ToolSearch": Glyph("search")
        case "WebFetch", "WebSearch": Glyph("browser")
        case "Agent", "Task": Glyph("agent")
        default: Image(systemName: "wrench.and.screwdriver")
        }
    }
}
