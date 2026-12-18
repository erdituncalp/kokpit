import AppKit
import SwiftUI

/// Simge düğmesinin ipucu: adı, kısayolu ve ne işe yaradığı.
struct Tip: Equatable {
    var title: String
    var shortcut: String?
    var text: String
}

extension View {
    /// İmleç üzerine gelince ipucunu gösterir. macOS 26 araç çubuğundaki SwiftUI denetimlerinde `.help` metnini
    /// göstermediği için araç çubuğunda bu kullanılır.
    func tip(_ title: String, shortcut: String? = nil, _ text: String) -> some View {
        background(HoverTipAnchor(tip: Tip(title: title, shortcut: shortcut, text: text)))
            .accessibilityHint(text)
    }
}

private struct HoverTipAnchor: NSViewRepresentable {
    let tip: Tip

    func makeNSView(context: Context) -> HoverTipView {
        let view = HoverTipView()
        view.tip = tip
        return view
    }

    func updateNSView(_ view: HoverTipView, context: Context) {
        view.tip = tip
    }

    static func dismantleNSView(_ view: HoverTipView, coordinator: ()) {
        TipPanel.shared.hide(for: view)
    }
}

/// Yalnızca imleci izler; tıklamalar arkasındaki denetime geçer.
final class HoverTipView: NSView {
    var tip: Tip?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Alan bir kez kurulur: `inVisibleRect` görünümü kendiliğinden izler. `updateTrackingAreas` beklenmez; araç çubuğu
    /// içindeki görünümlerde çağrılmadığı görüldü.
    override init(frame: NSRect) {
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func mouseEntered(with event: NSEvent) { TipPanel.shared.schedule(for: self) }
    override func mouseExited(with event: NSEvent) { TipPanel.shared.hide(for: self) }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { TipPanel.shared.hide(for: self) }
    }
}

/// Odak almayan, tıklamayı geçiren tek ipucu penceresi.
@MainActor
final class TipPanel {
    static let shared = TipPanel()
    private var panel: NSPanel?
    private weak var owner: HoverTipView?
    private var pending: Task<Void, Never>?
    private var monitor: Any?
    private var lastHidden = ContinuousClock.now - .seconds(60)

    func schedule(for view: HoverTipView) {
        pending?.cancel()
        close()
        owner = view
        // Bir ipucu yeni kapandıysa yandaki düğmede beklenmez.
        let delay: Duration = ContinuousClock.now - lastHidden < .milliseconds(600) ? .milliseconds(60) : .milliseconds(450)
        pending = Task { [weak self, weak view] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, let view, self.owner === view else { return }
            self.show(for: view)
        }
    }

    func hide(for view: HoverTipView) {
        guard owner === view else { return }
        pending?.cancel()
        pending = nil
        owner = nil
        close()
    }

    private func close() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        self.panel = nil
        lastHidden = .now
    }

    func show(for view: HoverTipView) {
        guard let tip = view.tip, let window = view.window, window.isVisible else { return }
        let host = NSHostingView(rootView: TipCard(tip: tip))
        let size = host.fittingSize
        let anchor = window.convertToScreen(view.convert(view.bounds, to: nil))
        var origin = NSPoint(x: anchor.midX - size.width / 2, y: anchor.minY - size.height - 6)
        if let screen = (window.screen ?? NSScreen.main)?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX + 6), screen.maxX - size.width - 6)
            if origin.y < screen.minY { origin.y = anchor.maxY + 6 }
        }
        let panel = NSPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.appearance = window.effectiveAppearance
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        window.addChildWindow(panel, ordered: .above)
        self.panel = panel
        // Tıklama menü ya da panel açar; ipucu onun üstünde kalmasın.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            MainActor.assumeIsolated {
                if let owner = self?.owner { self?.hide(for: owner) }
            }
            return event
        }
    }
}

struct TipCard: View {
    let tip: Tip

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(tip.title).fontWeight(.semibold)
                if let shortcut = tip.shortcut { Text(shortcut).foregroundStyle(.secondary) }
            }
            Text(tip.text)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .modifier(WidthCap())
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
    }
}

/// İçerik kısaysa kendi genişliğinde, uzunsa en çok 260 noktada sarılarak durur.
private struct WidthCap: ViewModifier {
    func body(content: Content) -> some View { Cap { content } }

    private struct Cap: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let view = subviews.first else { return .zero }
            return view.sizeThatFits(ProposedViewSize(width: min(view.sizeThatFits(.unspecified).width, 260), height: nil))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}
