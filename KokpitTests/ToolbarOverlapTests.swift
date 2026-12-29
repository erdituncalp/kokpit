import AppKit
import Testing
@testable import Kokpit

struct ToolbarOverlapTests {
    /// macOS tam ekranda araç çubuğunu bazen gizlemez; içerik altına uzanırsa başlık ve sekme şeridi örtülür.
    @Test func icerikTamEkrandaCubugunAltinaUzanmaz() {
        #expect(ExtendsUnderToolbar.edges(isFullScreen: true) == [])
        #expect(ExtendsUnderToolbar.edges(isFullScreen: false) == .top)
    }

    @MainActor @Test func tamEkranGirisVeCikisiBildirilir() async {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let anchor = FullScreenReader.Anchor()
        var reports: [Bool] = []
        anchor.report = { reports.append($0) }
        window.contentView?.addSubview(anchor)
        NotificationCenter.default.post(name: NSWindow.didEnterFullScreenNotification, object: window)
        NotificationCenter.default.post(name: NSWindow.willExitFullScreenNotification, object: window)
        #expect(reports.prefix(2) == [true, false])
    }
}
