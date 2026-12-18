#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftTerm

/// Terminalin açık ve koyu görünümdeki renkleri.
enum TerminalTheme {
    #if os(macOS)
    static func background(dark: Bool) -> NSColor {
        dark ? NSColor(srgbRed: 0.064, green: 0.087, blue: 0.117, alpha: 1) : NSColor(srgbRed: 0.982, green: 0.987, blue: 0.993, alpha: 1)
    }

    static func foreground(dark: Bool) -> NSColor {
        dark ? NSColor(srgbRed: 0.888, green: 0.921, blue: 0.955, alpha: 1) : NSColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 1)
    }

    #else
    static func background(dark: Bool) -> UIColor {
        dark ? UIColor(red: 0.064, green: 0.087, blue: 0.117, alpha: 1) : UIColor(red: 0.982, green: 0.987, blue: 0.993, alpha: 1)
    }

    static func foreground(dark: Bool) -> UIColor {
        dark ? UIColor(red: 0.888, green: 0.921, blue: 0.955, alpha: 1) : UIColor(red: 0.11, green: 0.11, blue: 0.13, alpha: 1)
    }
    #endif

    /// 16 ANSI rengi. Açık zeminde sarı, yeşil ve camgöbeği okunabilsin diye koyulaştırılır.
    static func palette(dark: Bool) -> [SwiftTerm.Color] {
        let values: [(UInt16, UInt16, UInt16)] = dark
            ? [(39, 50, 64), (255, 126, 125), (113, 215, 163), (247, 196, 118), (122, 180, 255), (203, 157, 255), (84, 216, 199), (199, 211, 224),
               (133, 151, 171), (255, 160, 154), (152, 236, 188), (255, 217, 150), (154, 205, 255), (224, 188, 255), (134, 241, 228), (245, 248, 252)]
            : [(25, 35, 46), (175, 42, 53), (10, 106, 64), (137, 83, 0), (20, 81, 172), (129, 49, 155), (0, 98, 111), (96, 107, 122),
               (91, 103, 119), (195, 44, 54), (16, 119, 65), (150, 90, 0), (21, 98, 200), (146, 54, 173), (0, 113, 124), (50, 62, 78)]
        return values.map { SwiftTerm.Color(red: $0.0 * 257, green: $0.1 * 257, blue: $0.2 * 257) }
    }
}
