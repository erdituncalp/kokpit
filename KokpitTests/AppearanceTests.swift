import AppKit
import SwiftUI
import Testing
@testable import Kokpit

@MainActor
@Suite("Masaüstü görünümü")
struct AppearanceTests {
    @Test(arguments: [ColorScheme.light, .dark])
    func hesapRenkleriBirbirindenFarkli(_ scheme: ColorScheme) throws {
        let tints = Account.Tint.allCases
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let colors = tints.map { $0.color.resolve(in: environment) }
        #expect(Set(colors).count == 10)
        #expect(Set(tints.map(\.label)).count == tints.count)
        let data = try JSONEncoder().encode(tints)
        #expect(try JSONDecoder().decode([Account.Tint].self, from: data) == tints)
    }

    @Test func svgKaynaklariUygulamaPaketinde() throws {
        let names = ["overview", "folder", "folder-add", "terminal", "agent", "branch", "browser",
                     "split", "changes", "design", "history", "search", "usage", "gauge", "chat",
                     "account", "accounts", "phone", "settings", "prompts", "add", "close", "refresh",
                     "waiting", "done", "cockpit", "scan", "network", "send"]
        for name in names {
            let image = try #require(NSImage(named: "kp-" + name))
            #expect(image.isTemplate)
            #expect(image.size.width == image.size.height)
        }
    }

    @Test(arguments: [true, false])
    func terminalKontrasti(dark: Bool) {
        func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
            func linear(_ x: Double) -> Double {
                x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        func luminanceOf(_ color: NSColor) -> Double {
            luminance(color.redComponent, color.greenComponent, color.blueComponent)
        }
        let base = luminanceOf(TerminalTheme.background(dark: dark))
        func ratio(_ value: Double) -> Double { (max(value, base) + 0.05) / (min(value, base) + 0.05) }
        #expect(ratio(luminanceOf(TerminalTheme.foreground(dark: dark))) >= 10)
        let palette = TerminalTheme.palette(dark: dark)
        #expect(palette.count == 16)
        // ANSI 0 terminalin siyah arka plan rengidir.
        for color in palette.dropFirst() {
            let value = luminance(Double(color.red) / 65535, Double(color.green) / 65535, Double(color.blue) / 65535)
            #expect(ratio(value) >= 4.5)
        }
    }
}
