import SwiftUI

extension Session.Kind {
    var glyph: String { self == .shell ? "terminal" : "agent" }
}

extension String {
    /// "/Users/ad/Projeler/x" → "~/Projeler/x"
    var abbreviatingHome: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path(percentEncoded: false)
        let trimmed = home.hasSuffix("/") ? String(home.dropLast()) : home
        return hasPrefix(trimmed) ? "~" + dropFirst(trimmed.count) : self
    }
}

struct PanelCloseButton: View {
    let title: String
    let close: () -> Void

    var body: some View {
        Button(action: close) {
            Glyph("close", 13).frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title)
        .help(title)
    }
}
