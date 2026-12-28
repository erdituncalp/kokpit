import Carbon.HIToolbox
import Foundation
import Testing
@testable import Kokpit

/// Kokpit'i her uygulamadan gösterip gizleyen kısayol.
@MainActor
struct GlobalHotkeyTests {
    /// Öndeyken ve penceresi görünürken gizler; arkadaysa, gizliyse ya da penceresi kapalı/küçültülmüşse öne getirir.
    @Test func kisayolOndeyseGizlerDegilseGetirir() {
        #expect(WindowVisibility.action(isActive: true, isHidden: false, hasVisibleWindow: true) == .hide)
        #expect(WindowVisibility.action(isActive: false, isHidden: false, hasVisibleWindow: true) == .show)
        #expect(WindowVisibility.action(isActive: true, isHidden: true, hasVisibleWindow: true) == .show)
        #expect(WindowVisibility.action(isActive: true, isHidden: false, hasVisibleWindow: false) == .show)
    }

    @Test func kisayolBoslukVeDegistiricilerdenOlusur() {
        #expect(VisibilityHotkey.allCases.allSatisfy { $0.keyCode == UInt32(kVK_Space) })
        #expect(VisibilityHotkey.optionSpace.modifiers == UInt32(optionKey))
        #expect(VisibilityHotkey.controlOptionSpace.modifiers == UInt32(controlKey | optionKey))
        #expect(VisibilityHotkey.optionCommandSpace.modifiers == UInt32(optionKey | cmdKey))
    }

    /// Başlangıçta kapalıdır; seçilen kısayol saklanır, tanınmayan bir değer ayarları bozmaz.
    @Test func kisayolAyariBaslangictaKapaliVeSaklanir() throws {
        #expect(Preferences().showHideHotkey == nil)
        var preferences = Preferences()
        preferences.showHideHotkey = .controlOptionSpace
        let data = try JSONEncoder().encode(preferences)
        #expect(try JSONDecoder().decode(Preferences.self, from: data).showHideHotkey == .controlOptionSpace)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["showHideHotkey"] = "hyperSpace"
        let unknown = try JSONSerialization.data(withJSONObject: object)
        #expect(try JSONDecoder().decode(Preferences.self, from: unknown).showHideHotkey == nil)
    }
}
