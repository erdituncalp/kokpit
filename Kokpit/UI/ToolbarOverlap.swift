import AppKit
import SwiftUI

/// Görünümü pencerenin en üstüne, araç çubuğunun altına kadar uzatır; başlık satırı çubuğun yerinde çizilir.
///
/// Tam ekranda uzatmaz. Orada çubuk ayrı ve opak bir pencerededir: gizliyken üstte boşluk bırakmaz, ama macOS onu bazen
/// gizlemez ve çubuk altındaki başlığı ve sekme şeridini örterdi. Boşluğa uyulunca çubuk açık kalsa da içerik altından başlar.
struct ExtendsUnderToolbar: ViewModifier {
    @State private var isFullScreen = false

    static func edges(isFullScreen: Bool) -> Edge.Set { isFullScreen ? [] : .top }

    func body(content: Content) -> some View {
        content
            .ignoresSafeArea(.container, edges: Self.edges(isFullScreen: isFullScreen))
            .background(FullScreenReader { isFullScreen = $0 })
    }
}

/// Pencerenin tam ekranda olup olmadığını bildirir; pencere doğrudan tam ekranda açılsa da.
struct FullScreenReader: NSViewRepresentable {
    final class Anchor: NSView {
        var report: (Bool) -> Void = { _ in }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(entered), name: NSWindow.didEnterFullScreenNotification, object: window)
            NotificationCenter.default.addObserver(self, selector: #selector(leaving), name: NSWindow.willExitFullScreenNotification, object: window)
            // Görünüm kurulurken durum değiştirilemez.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                report(window.styleMask.contains(.fullScreen))
            }
        }

        @objc private func entered() { report(true) }
        @objc private func leaving() { report(false) }
    }

    var report: (Bool) -> Void

    func makeNSView(context: Context) -> Anchor {
        let view = Anchor()
        view.report = report
        return view
    }

    func updateNSView(_ view: Anchor, context: Context) { view.report = report }
}
