import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindow: NSWindow {
    private let shortcut: ShortcutRecorder
    private let login = LoginItem()

    init(
        shortcut: ShortcutRecorder,
        disablesTransparency: Bool = false,
        onTransparencyChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.shortcut = shortcut
        super.init(
            contentRect: .zero, styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        title = "Jal Settings"
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        titlebarAppearsTransparent = true
        titleVisibility = .hidden

        let settings = SettingsView(
            shortcut: shortcut,
            login: login,
            transparency: TransparencyPreference(
                isDisabled: disablesTransparency,
                onChange: onTransparencyChange
            )
        )
        let content = NSHostingView(rootView: settings)
        contentView = content
        setContentSize(content.fittingSize)
        center()
    }

    func present() {
        makeKeyAndOrderFront(nil)
        NSApp.activate()

        // Activation can be deferred while another app owns keyboard focus.
        if !NSApp.isActive {
            orderFrontRegardless()
        }
    }

    override func becomeKey() {
        super.becomeKey()
        login.refresh()
    }

    override func resignKey() {
        shortcut.cancelRecording()
        super.resignKey()
    }

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown else { return super.sendEvent(event) }
        if shortcut.handleRecordingKeyDown(event) { return }

        if event.keyCode == kVK_Escape {
            close()
        } else {
            super.sendEvent(event)
        }
    }
}

private struct SettingsView: View {
    let shortcut: ShortcutRecorder
    let login: LoginItem
    let transparency: TransparencyPreference

    var body: some View {
        VStack(spacing: 10) {
            header
            preferences
        }
        .padding([.horizontal, .bottom], 16)
        .padding(.top, 4)
        .frame(minWidth: 360, maxWidth: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(Jal.version.map { "Jal \($0)" } ?? "Jal")
                    .font(.headline)
                Text("Just an App Launcher")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 8) {
            ShortcutSetting(shortcut: shortcut)
            Divider()
            LoginSetting(login: login)
            Divider()
            TransparencySetting(transparency: transparency)
        }
        .labelStyle(PreferenceLabelStyle())
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct PreferenceLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.frame(width: 18)
            configuration.title
        }
    }
}

private struct TransparencySetting: View {
    let transparency: TransparencyPreference

    var body: some View {
        Toggle(isOn: Binding(get: { transparency.isDisabled }, set: transparency.setDisabled)) {
            Label("Disable transparency", systemImage: "circle.lefthalf.filled")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }
}

@MainActor @Observable
private final class TransparencyPreference {
    private(set) var isDisabled: Bool
    private let onChange: (Bool) -> Void

    init(isDisabled: Bool, onChange: @escaping (Bool) -> Void) {
        self.isDisabled = isDisabled
        self.onChange = onChange
    }

    func setDisabled(_ disabled: Bool) {
        guard disabled != isDisabled else { return }
        isDisabled = disabled
        onChange(disabled)
    }
}

private struct ShortcutSetting: View {
    let shortcut: ShortcutRecorder

    private var buttonTitle: String {
        if shortcut.isRecording { return "Press shortcut…" }
        return shortcut.active?.label ?? "Record shortcut"
    }

    var body: some View {
        HStack {
            Label("Open Jal", systemImage: "keyboard")
            Spacer()
            Button(action: shortcut.toggleRecording) {
                Text(buttonTitle).frame(minWidth: 96)
            }
        }
        if let message = shortcut.message {
            Text(message).font(.callout).foregroundStyle(.secondary)
        }
    }
}

private struct LoginSetting: View {
    let login: LoginItem

    var body: some View {
        Toggle(isOn: Binding(get: { login.status == .enabled }, set: login.setEnabled)) {
            Label("Launch at login", systemImage: "power")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        if login.status == .requiresApproval {
            Button("Review Login Items") { SMAppService.openSystemSettingsLoginItems() }
        }
        if let message = login.message {
            Text(message).font(.callout).foregroundStyle(.secondary)
        }
    }
}

@MainActor @Observable
private final class LoginItem {
    private(set) var status = SMAppService.mainApp.status
    private(set) var message: String?

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func setEnabled(_ enabled: Bool) {
        message = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            message = error.localizedDescription
        }
        refresh()
    }
}
