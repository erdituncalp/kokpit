import AppKit
import SwiftUI

/// Pencerenin kırmızı düğmesini uygulamadan çıkmaya bağlar: tek pencere kapanınca uygulama zaten kapanır, bu yoldan
/// geçince çalışan oturumlar önce sorulur ve "Vazgeç" pencereyi yerinde bırakır.
struct QuitOnClose: NSViewRepresentable {
    final class Anchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            bind()
            // SwiftUI pencereyi kurarken düğmeyi yeniden ayarlar.
            DispatchQueue.main.async { [weak self] in self?.bind() }
        }

        func bind() {
            guard let button = window?.standardWindowButton(.closeButton) else { return }
            button.target = NSApp
            button.action = #selector(NSApplication.terminate(_:))
        }
    }

    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) { view.bind() }
}
