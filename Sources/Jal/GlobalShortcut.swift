import Carbon.HIToolbox
import Foundation

@MainActor
final class GlobalShortcut {
    enum RegistrationError: LocalizedError {
        case listenerUnavailable
        case systemShortcut(String)
        case unavailable(String)

        var errorDescription: String? {
            switch self {
            case .listenerUnavailable: "Jal couldn’t listen for keyboard shortcuts."
            case .systemShortcut(let label): "macOS already uses \(label). Choose another shortcut."
            case .unavailable(let label): "\(label) is unavailable. Choose another shortcut."
            }
        }
    }

    private var registration: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var onPress: () -> Void = {}

    func register(_ shortcut: Shortcut) throws {
        guard !shortcut.isSystemShortcut else {
            throw RegistrationError.systemShortcut(shortcut.label)
        }
        if handler == nil { try installHandler() }

        // Request exclusivity so we can report a conflict with another launcher.
        // Keep the old registration working until the replacement succeeds.
        var next: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x4A616C21, id: 1) // Jal!
        let status = RegisterEventHotKey(
            shortcut.keyCode, shortcut.modifiers, id,
            GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &next
        )
        guard status == noErr, let next else {
            throw RegistrationError.unavailable(shortcut.label)
        }
        if let registration { UnregisterEventHotKey(registration) }
        registration = next
    }

    func stop() {
        if let registration { UnregisterEventHotKey(registration) }
        if let handler { RemoveEventHandler(handler) }
        registration = nil
        handler = nil
    }

    private func installHandler() throws {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let shortcut = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { shortcut.onPress() }
            return noErr
        }
        let status = InstallEventHandler(
            GetApplicationEventTarget(), callback, 1, &event,
            Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        guard status == noErr else { throw RegistrationError.listenerUnavailable }
    }
}

private extension Shortcut {
    @MainActor var isSystemShortcut: Bool {
        var keys: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&keys) == noErr,
              let shortcuts = keys?.takeRetainedValue() as? [[String: Any]] else { return false }
        return shortcuts.contains { shortcut in
            shortcut[kHISymbolicHotKeyEnabled] as? Bool == true &&
            shortcut[kHISymbolicHotKeyCode] as? UInt32 == keyCode &&
            shortcut[kHISymbolicHotKeyModifiers] as? UInt32 == modifiers
        }
    }
}
