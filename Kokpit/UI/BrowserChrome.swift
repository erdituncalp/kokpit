import AppKit
import SwiftUI

/// Tarayıcının sekme şeridi: site simgesi ve başlık, + ile yeni sekme, sağda paneli genişletme ve kapatma.
struct BrowserTabStrip: View {
    let tabs: BrowserTabs
    let isExpanded: Bool
    let onExpand: () -> Void
    let onClose: () -> Void
    @State private var width = 0.0

    /// Sekmeler yer varken geniş durur, çoğaldıkça daralır; sığmayınca şerit kaydırılır.
    private var tabWidth: Double { min(240, max(112, (width - 110) / Double(max(tabs.tabs.count, 1)) - 4)) }

    var body: some View {
        HStack(spacing: 4) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(tabs.tabs) { tab in
                            BrowserTab(tab: tab, isSelected: tab.id == tabs.selectedID, width: tabWidth) { tabs.select(tab.id) } onClose: { tabs.close(tab.id) }
                                .id(tab.id)
                        }
                        ChromeButton(symbol: "plus", label: "Yeni tarayıcı sekmesi") { tabs.newTab() }
                            .disabled(tabs.tabs.count >= BrowserTabs.limit)
                    }
                }
                .scrollIndicators(.hidden)
                .onChange(of: tabs.selectedID) { _, id in proxy.scrollTo(id) }
            }
            ChromeButton(symbol: isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                         label: isExpanded ? "Paneli eski genişliğine döndür" : "Paneli genişlet", action: onExpand)
            PanelCloseButton(title: "Tarayıcıyı kapat (⌘B)", close: onClose)
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
    }
}

private struct BrowserTab: View {
    let tab: BrowserController
    let isSelected: Bool
    let width: Double
    let onSelect: () -> Void
    let onClose: () -> Void
    @State private var isHovered = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onSelect) {
                HStack(spacing: 7) {
                    Group {
                        if tab.isLoading {
                            ProgressView().controlSize(.mini)
                        } else if let icon = tab.icon {
                            Image(nsImage: icon).resizable().scaledToFit()
                                .clipShape(.rect(cornerRadius: 3))
                                .padding(scheme == .dark ? 1.5 : 0)
                                // Siyah simgeler koyu şeritte kaybolmasın.
                                .background(.white.opacity(scheme == .dark ? 0.9 : 0), in: .rect(cornerRadius: 4))
                        } else {
                            Glyph("browser", 15).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 16, height: 16)
                    .accessibilityHidden(true)
                    Text(tab.displayTitle).lineLimit(1).foregroundStyle(isSelected ? .primary : .secondary)
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            Button(action: onClose) {
                Glyph("close", 12).frame(width: 18, height: 18).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .opacity(isSelected || isHovered ? 1 : 0)
            .help("Tarayıcı sekmesini kapat")
            .accessibilityLabel("\(tab.displayTitle) sekmesini kapat")
        }
        .font(.callout)
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(width: width, height: 28)
        .background(.primary.opacity(isSelected ? 0.1 : isHovered ? 0.05 : 0), in: .rect(cornerRadius: 9))
        .onHover { isHovered = $0 }
        .help(tab.currentURL ?? tab.displayTitle)
    }
}

/// Çerçevesiz, üzerine gelince dolgusu beliren yuvarlak düğme.
struct ChromeButton: View {
    let symbol: String
    let label: String
    var tint: Color?
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint ?? .primary)
                .opacity(isEnabled ? 1 : 0.3)
                .frame(width: 30, height: 28)
                .background(.primary.opacity(isHovered && isEnabled ? 0.1 : 0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

extension View {
    /// Araç çubuğundaki grupların ortak zemini: ince çizgili yüzey.
    func browserControlSurface() -> some View {
        background(Surface.raised, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Surface.line).allowsHitTesting(false))
    }
}

/// Adres alanı: boştayken sitenin adı ortada durur, tıklayınca adresin tamamı düzenlenir.
struct BrowserAddressField: View {
    @Bindable var controller: BrowserController
    let isEditing: FocusState<Bool>.Binding
    let isCompact: Bool
    let onSubmit: () -> Void

    var body: some View {
        TextField("Adres", text: $controller.addressText, prompt: Text(isEditing.wrappedValue ? "localhost:3000" : ""))
            .textFieldStyle(.plain)
            .foregroundStyle(isEditing.wrappedValue ? AnyShapeStyle(.primary) : AnyShapeStyle(.clear))
            .focused(isEditing)
            .onSubmit(onSubmit)
            .onExitCommand {
                controller.addressText = controller.currentURL ?? ""
                isEditing.wrappedValue = false
            }
            .overlay {
                if !isEditing.wrappedValue {
                    Text(controller.addressText.isEmpty ? "Adres yaz" : BrowserController.shortAddress(controller.addressText))
                        .foregroundStyle(controller.addressText.isEmpty ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .font(.callout)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .overlay(alignment: .trailing) { claudeBadge }
            .browserControlSurface()
            .contentShape(Capsule())
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Surface.accent, lineWidth: isEditing.wrappedValue ? 1.5 : 0).allowsHitTesting(false))
            .onTapGesture { isEditing.wrappedValue = true }
            .help(controller.currentURL ?? "Adres")
            .onChange(of: isEditing.wrappedValue) { _, editing in
                // Alan düzenleyicisi bir sonraki turda kurulur; adresin tamamı seçili gelir.
                if editing { Task { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) } }
            }
    }

    private var claudeBadge: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let last = controller.lastClaudeUse, context.date.timeIntervalSince(last) < 4 {
                Label("Claude kullanıyor", systemImage: "sparkle")
                    .labelStyle(BadgeStyle(isCompact: isCompact))
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.tint.opacity(0.25), in: Capsule())
                    .padding(.trailing, 5)
            }
        }
    }
}

/// Dar panelde yalnızca simge kalır.
struct BadgeStyle: LabelStyle {
    let isCompact: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            if !isCompact { configuration.title }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Chrome kuruluysa ve bu hesaba henüz bir şey aktarılmadıysa görünen öneri. Kapatılınca bir daha çıkmaz.
struct BrowserImportBanner: View {
    let account: Account
    @AppStorage("hidesBrowserImportBanner") private var isHidden = false
    @AppStorage("settingsTab") private var settingsTab = SettingsTab.general.rawValue
    @AppStorage("browserImportAccount") private var importAccount = ""
    @Environment(\.openSettings) private var openSettings
    @State private var icon: NSImage?

    var body: some View {
        // Boş `Group` ekrana gelmiş sayılmaz ve `onAppear` hiç çağrılmaz.
        VStack(spacing: 0) {
            if let icon, !isHidden {
                HStack(spacing: 10) {
                    Image(nsImage: icon).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Verileri Chrome'dan içe aktar").font(.callout.weight(.medium))
                        Text("Seçtiğin sitelerin çerezlerini yerleşik tarayıcıya aktar").font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    Button {
                        settingsTab = SettingsTab.browser.rawValue
                        importAccount = account.id.uuidString
                        openSettings()
                    } label: {
                        Text("İçe aktar").font(.callout).padding(.horizontal, 12).frame(height: 28).browserControlSurface().contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    ChromeButton(symbol: "xmark", label: "Bu öneriyi bir daha gösterme") { isHidden = true }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                Divider()
            }
        }
        .onAppear(perform: refresh)
        // Ayarlar penceresinde aktarma yapılıp geri dönüldüğünde bant kalkar.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refresh() }
    }

    private func refresh() {
        let chrome = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome")
        guard let chrome, CookieStore.importedSites(for: account).isEmpty else { return icon = nil }
        if icon == nil { icon = NSWorkspace.shared.icon(forFile: chrome.path(percentEncoded: false)) }
    }
}

enum SettingsTab: String {
    case general, accounts, prompts, browser, phone, macs
}
