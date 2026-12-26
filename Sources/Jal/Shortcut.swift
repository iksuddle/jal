import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let key: String

    static let commandSpace = Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey), key: "Space")

    var label: String {
        var text = ""
        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text + key
    }

    static func recorded(from event: NSEvent) -> Shortcut? {
        let flags = event.modifierFlags
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        guard modifiers != 0 else { return nil }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }

        let key: String
        switch Int(event.keyCode) {
        case kVK_Space: key = "Space"
        case kVK_Return: key = "Return"
        case kVK_Tab: key = "Tab"
        case kVK_LeftArrow: key = "←"
        case kVK_RightArrow: key = "→"
        case kVK_UpArrow: key = "↑"
        case kVK_DownArrow: key = "↓"
        default:
            guard let characters = event.charactersIgnoringModifiers,
                  characters.count == 1,
                  let scalar = characters.unicodeScalars.first,
                  scalar.properties.generalCategory != .privateUse,
                  scalar.properties.generalCategory != .control
            else { return nil }
            key = characters.uppercased()
        }
        return Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers, key: key)
    }
}

@MainActor @Observable
final class ShortcutRecorder {
    private let defaults: UserDefaults
    private let register: @MainActor (Shortcut) throws -> Void
    private(set) var active: Shortcut?
    private(set) var message: String?
    private(set) var isRecording = false

    init(defaults: UserDefaults = .standard, register: @escaping @MainActor (Shortcut) throws -> Void) {
        self.defaults = defaults
        self.register = register
    }

    func restore() {
        let data = defaults.data(forKey: "shortcut") ?? Data()
        let saved = try? JSONDecoder().decode(Shortcut.self, from: data)
        apply(saved ?? .commandSpace)
    }

    private func apply(_ shortcut: Shortcut) {
        message = nil
        guard shortcut != active else { return }
        do {
            let data = try JSONEncoder().encode(shortcut)
            try register(shortcut)
            active = shortcut
            defaults.removeObject(forKey: "didReportConflict")
            defaults.set(data, forKey: "shortcut")
        } catch {
            message = error.localizedDescription
        }
    }

    func toggleRecording() {
        message = nil
        isRecording.toggle()
    }

    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
        message = nil
    }

    func handleRecordingKeyDown(_ event: NSEvent) -> Bool {
        guard isRecording else { return false }

        if event.keyCode == kVK_Escape {
            cancelRecording()
        } else if let recorded = Shortcut.recorded(from: event) {
            isRecording = false
            apply(recorded)
        } else {
            message = "Include Command, Option or Control with a letter, number or Space."
        }
        return true
    }
}
