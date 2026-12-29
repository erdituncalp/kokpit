import AppKit
import Carbon.HIToolbox

/// Kokpit'i gösterip gizleyen kısayol. Sistem genelindedir: başka bir uygulama öndeyken de çalışır.
enum VisibilityHotkey: String, Codable, CaseIterable, Sendable {
    case optionSpace, controlOptionSpace, optionCommandSpace

    var label: String {
        switch self {
        case .optionSpace: "⌥Space"
        case .controlOptionSpace: "⌃⌥Space"
        case .optionCommandSpace: "⌥⌘Space"
        }
    }

    var keyCode: UInt32 { UInt32(kVK_Space) }

    /// Carbon'un değiştirici tuş bitleri.
    var modifiers: UInt32 {
        switch self {
        case .optionSpace: UInt32(optionKey)
        case .controlOptionSpace: UInt32(controlKey | optionKey)
        case .optionCommandSpace: UInt32(optionKey | cmdKey)
        }
    }
}

/// Sistem genelinde kısayolu kaydeder. Carbon'un `RegisterEventHotKey`'i kullanılır: tuşları izlemeden yalnızca bu
/// kısayol bildirilir, bu yüzden Erişilebilirlik ya da Giriş İzleme izni gerekmez.
@MainActor
@Observable
final class GlobalHotkey {
    /// Kısayol kaydedilemedi. Başka bir uygulamanın aynı kısayolu kullanması buraya düşmez: macOS iki uygulamanın aynı
    /// kısayolu kaydetmesine izin verir ve bunu bildirmez.
    private(set) var failure: String?
    @ObservationIgnored var onPress: (() -> Void)?
    @ObservationIgnored private var ref: EventHotKeyRef?
    @ObservationIgnored private var handler: EventHandlerRef?
    @ObservationIgnored private var current: VisibilityHotkey?

    /// "KkPt": bu uygulamanın kısayol kimliği.
    nonisolated static let signature: OSType = 0x4B6B_5074

    /// `nil`: kısayol kapalı.
    func apply(_ hotkey: VisibilityHotkey?) {
        guard hotkey != current || (hotkey != nil && ref == nil) else { return }
        unregister()
        current = hotkey
        failure = nil
        guard let hotkey else { return }
        installHandler()
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(hotkey.keyCode, hotkey.modifiers, EventHotKeyID(signature: Self.signature, id: 1),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else {
            failure = String(localized: "\(hotkey.label) kısayolu kaydedilemedi (\(status)).")
            return
        }
        self.ref = ref
    }

    private func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let owner = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, owner in
            guard let event, let owner else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == GlobalHotkey.signature else { return OSStatus(eventNotHandledErr) }
            // Carbon olayları ana iş parçacığında gelir.
            MainActor.assumeIsolated { Unmanaged<GlobalHotkey>.fromOpaque(owner).takeUnretainedValue().onPress?() }
            return noErr
        }, 1, &type, owner, &handler)
    }
}

/// Kısayola basılınca: Kokpit öndeyse ve penceresi görünüyorsa gizlenir, değilse öne gelir. Gizlemek `NSApp.hide`
/// ile yapılır (⌘H gibi); pencereler ve sekmeler olduğu gibi kalır.
@MainActor
enum WindowVisibility {
    enum Action: Equatable { case hide, show }

    /// Ana pencere kapatılmışsa yeniden açar; ana pencere açılınca kurulur.
    static var openMainWindow: (() -> Void)?

    static func action(isActive: Bool, isHidden: Bool, hasVisibleWindow: Bool) -> Action {
        isActive && !isHidden && hasVisibleWindow ? .hide : .show
    }

    static func toggle() {
        let mains = NSApp.windows.filter { $0.identifier?.rawValue.hasPrefix("main") == true }
        let visible = mains.filter { $0.isVisible && !$0.isMiniaturized }
        switch action(isActive: NSApp.isActive, isHidden: NSApp.isHidden, hasVisibleWindow: !visible.isEmpty) {
        case .hide:
            NSApp.hide(nil)
        case .show:
            // Gizli uygulamanın pencereleri görünmez sayılır; önce açılır, sonra hangisinin öne geleceğine bakılır.
            if NSApp.isHidden { NSApp.unhide(nil) }
            let shown = mains.first { $0.isVisible && !$0.isMiniaturized }
            if let window = shown ?? mains.first(where: \.isMiniaturized) {
                if window.isMiniaturized { window.deminiaturize(nil) }
                window.makeKeyAndOrderFront(nil)
            } else {
                openMainWindow?()
            }
            NSApp.activate()
        }
    }
}
