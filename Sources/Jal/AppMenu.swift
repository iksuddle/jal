import AppKit

@MainActor
enum AppMenu {
    static func install(on statusItem: NSStatusItem, launcher: LauncherPanel, open: Selector, settings: Selector) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Jal", action: open, keyEquivalent: "")
        menu.addItem(withTitle: "Settings…", action: settings, keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Jal", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        // Keep ⌘0 out of Settings. The panel handles it only while searching.
        let mainMenu = menu.copy() as? NSMenu
        let reset = menu.insertItem(
            withTitle: "Reset Position", action: #selector(LauncherPanel.resetPosition),
            keyEquivalent: "0", at: 1
        )
        reset.target = launcher
        if let version = Jal.version {
            menu.insertItem(.sectionHeader(title: "Jal \(version)"), at: 0)
        }
        statusItem.button?.image = NSImage(systemSymbolName: "return", accessibilityDescription: "Jal")?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
        statusItem.button?.toolTip = "Jal"
        statusItem.menu = menu

        // AppKit routes these shortcuts through the main menu, even for a menu bar app.
        let file = NSMenu(title: "File")
        file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let bar = NSMenu()
        bar.addItem(withTitle: "Jal", action: nil, keyEquivalent: "").submenu = mainMenu
        bar.addItem(withTitle: "File", action: nil, keyEquivalent: "").submenu = file
        bar.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = bar
    }
}
