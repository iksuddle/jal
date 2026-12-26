import AppKit
import OSLog

@main @MainActor
final class Jal: NSObject, NSApplicationDelegate {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

    private static let disableTransparencyKey = "disableTransparency"
    private let hotKey = GlobalShortcut()
    private lazy var shortcut = ShortcutRecorder(register: hotKey.register)
    private let model = LauncherModel()
    private lazy var launcher = LauncherPanel(model: model)
    private lazy var settings = SettingsWindow(
        shortcut: shortcut,
        disablesTransparency: launcher.disablesTransparency
    ) { [weak self] disabled in
        self?.launcher.disablesTransparency = disabled
        UserDefaults.standard.set(disabled, forKey: Self.disableTransparencyKey)
    }
    private var monitor: FolderMonitor?
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    static func main() {
        let app = NSApplication.shared
        let delegate = Jal()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppMenu.install(
            on: statusItem, launcher: launcher, open: #selector(toggle), settings: #selector(showSettings)
        )
        launcher.disablesTransparency = UserDefaults.standard.bool(forKey: Self.disableTransparencyKey)
        launcher.onOpen = { [weak self] app in self?.open(app) }
        launcher.onSettings = { [weak self] in self?.showSettings() }
        hotKey.onPress = { [weak self] in self?.toggle() }
        shortcut.restore()

        monitor = FolderMonitor(folders: AppDiscovery.folders) { [weak self] in
            AppIcons.shared.invalidate()
            self?.model.refresh(after: .milliseconds(250))
        }
        if monitor == nil {
            Logger().error("Could not monitor application folders. Refreshing when Jal opens.")
        }
        model.refresh()

        let defaults = UserDefaults.standard
        if shortcut.active == nil && !defaults.bool(forKey: "didReportConflict") {
            showSettings()
            defaults.set(true, forKey: "didReportConflict")
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if shortcut.active == nil {
            showSettings()
        } else if !launcher.isVisible {
            toggle()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey.stop()
    }

    @objc private func toggle() {
        if shortcut.isRecording {
            shortcut.cancelRecording()
            return
        }
        if monitor == nil && !launcher.isVisible {
            AppIcons.shared.invalidate()
            model.refresh()
        }
        launcher.toggle()
    }

    @objc private func showSettings() {
        launcher.orderOut(nil)
        settings.present()
    }

    private func open(_ app: Application) {
        launcher.orderOut(nil)
        model.query = ""
        Task {
            do {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                _ = try await NSWorkspace.shared.openApplication(at: app.url, configuration: config)
                model.recordLaunch(of: app)
            } catch {
                model.refresh()
                NSAlert(error: error).runModal()
            }
        }
    }
}
