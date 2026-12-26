import AppKit
import Carbon.HIToolbox
import Testing
@testable import Jal

@MainActor
struct ShortcutRecordingTests {
    @Test func escapeCancelsRecordingAndClearsValidation() throws {
        let shortcut = ShortcutRecorder { _ in Issue.record("Unexpected shortcut registration") }
        let escape = try keyDown(kVK_Escape, characters: "\u{1B}")
        #expect(!shortcut.handleRecordingKeyDown(escape))

        shortcut.toggleRecording()
        let plainKey = try keyDown(kVK_ANSI_J, characters: "j")
        #expect(shortcut.handleRecordingKeyDown(plainKey))
        #expect(shortcut.isRecording)
        #expect(shortcut.message != nil)

        #expect(shortcut.handleRecordingKeyDown(escape))
        #expect(!shortcut.isRecording)
        #expect(shortcut.message == nil)
        #expect(!shortcut.handleRecordingKeyDown(escape))
    }

    @Test func losingFocusEndsRecording() {
        _ = NSApplication.shared
        let shortcut = ShortcutRecorder { _ in Issue.record("Unexpected shortcut registration") }
        let window = SettingsWindow(shortcut: shortcut)
        shortcut.toggleRecording()
        window.resignKey()
        #expect(!shortcut.isRecording)
    }

    @Test func recordingPreservesModifiersAndNormalizesLetters() throws {
        let event = try keyDown(kVK_ANSI_J, characters: "j", modifiers: [.control, .option])
        let recorded = try #require(Shortcut.recorded(from: event))
        #expect(recorded.keyCode == UInt32(kVK_ANSI_J))
        #expect(recorded.label == "⌃⌥J")
    }

    @Test func failedRegistrationKeepsTheWorkingShortcutAcrossRestarts() throws {
        let suite = "JalTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let recorder = ShortcutRecorder(defaults: defaults) { shortcut in
            if shortcut.key == "J" { throw GlobalShortcut.RegistrationError.unavailable(shortcut.label) }
        }
        recorder.toggleRecording()
        let working = try keyDown(kVK_ANSI_K, characters: "k", modifiers: [.control, .option])
        #expect(recorder.handleRecordingKeyDown(working))
        #expect(recorder.active?.label == "⌃⌥K")

        recorder.toggleRecording()
        let event = try keyDown(kVK_ANSI_J, characters: "j", modifiers: .command)
        #expect(recorder.handleRecordingKeyDown(event))
        #expect(!recorder.isRecording)
        #expect(recorder.message?.contains("⌘J") == true)
        #expect(recorder.active?.label == "⌃⌥K")

        let restored = ShortcutRecorder(defaults: defaults) { _ in }
        restored.restore()
        #expect(restored.active == recorder.active)
    }

    private func keyDown(
        _ code: Int, characters: String, modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: 0, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: UInt16(code)
        ))
    }
}
