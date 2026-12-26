import AppKit
import Carbon.HIToolbox
import Testing
@testable import Jal

@MainActor
struct PanelTests {
    @Test func materialMaskKeepsCornersClearAsResultsExpand() throws {
        _ = NSApplication.shared
        let model = LauncherModel()
        let panel = LauncherPanel(model: model)
        let background = try #require(panel.contentView as? NSVisualEffectView)
        model.replaceApps((1...8).map {
            Application(id: "\($0)", name: "App \($0)", url: URL(filePath: "/\($0).app"))
        })

        for query in ["", "App", "App 1", ""] {
            model.query = query
            let mask = try #require(background.maskImage)
            let size = panel.frame.size
            let rendered = NSImage(size: size, flipped: false) { rect in
                mask.draw(in: rect)
                return true
            }
            let data = try #require(rendered.tiffRepresentation)
            let pixels = try #require(NSBitmapImageRep(data: data))
            let right = pixels.pixelsWide - 1
            let bottom = pixels.pixelsHigh - 1
            for x in [0, right] {
                for y in [0, bottom] {
                    #expect(pixels.colorAt(x: x, y: y)?.alphaComponent == 0)
                }
            }
            #expect(pixels.colorAt(x: right / 2, y: bottom / 2)?.alphaComponent == 1)
            #expect(pixels.colorAt(x: 0, y: bottom / 2)?.alphaComponent == 1)
        }
    }

    @Test func panelExpandsDownAndRoutesKeyboardCommands() {
        _ = NSApplication.shared
        let model = LauncherModel()
        let panel = LauncherPanel(model: model)
        let initial = panel.frame
        var opened: Application?
        panel.onOpen = { opened = $0 }

        model.replaceApps(["Safari", "Spotify"].map {
            Application(id: $0, name: $0, url: URL(filePath: "/\($0).app"))
        })
        model.query = "s"
        #expect(panel.frame.height > initial.height)
        #expect(panel.frame.maxY == initial.maxY)
        #expect(!panel.handleKey(kVK_ANSI_N, modifiers: []))
        #expect(panel.handleKey(kVK_ANSI_N, modifiers: .control))
        #expect(model.selection == 1)
        #expect(panel.handleKey(kVK_ANSI_P, modifiers: .control))
        #expect(model.selection == 0)
        #expect(panel.handleKey(kVK_DownArrow, modifiers: [.function, .numericPad]))
        #expect(panel.handleKey(kVK_Return, modifiers: []))
        #expect(opened?.name == "Spotify")
        #expect(model.query == "s")
        model.query = ""
        #expect(panel.frame == initial)
    }

    @Test func settingsFollowsTheActiveSpaceAtNormalWindowLevel() {
        _ = NSApplication.shared
        let window = SettingsWindow(shortcut: ShortcutRecorder { _ in })
        #expect(window.collectionBehavior.contains(.moveToActiveSpace))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(window.level == .normal)
        #expect(window.canBecomeKey)
    }

    @Test func conflictNoticeFitsSettingsWindow() {
        _ = NSApplication.shared
        let shortcut = ShortcutRecorder { _ in
            throw GlobalShortcut.RegistrationError.systemShortcut("⌘Space")
        }
        let defaultSize = SettingsWindow(shortcut: shortcut).frame.size
        shortcut.restore()
        let window = SettingsWindow(shortcut: shortcut)
        #expect(window.frame.width >= defaultSize.width)
        #expect(window.frame.height > defaultSize.height)
    }

    @Test func transparencyToggleSwitchesPanelBackdrop() throws {
        _ = NSApplication.shared
        let panel = LauncherPanel(model: LauncherModel())
        let background = try #require(panel.contentView as? NSVisualEffectView)
        let solidFill = try #require(background.subviews.first)

        #expect(!panel.disablesTransparency)
        #expect(background.blendingMode == .behindWindow)
        #expect(background.state == .active)
        #expect(solidFill.isHidden)

        panel.disablesTransparency = true
        #expect(background.blendingMode == .withinWindow)
        #expect(background.state == .inactive)
        #expect(!solidFill.isHidden)
        #expect(solidFill.layer?.backgroundColor?.alpha == 1)

        panel.disablesTransparency = false
        #expect(background.blendingMode == .behindWindow)
        #expect(background.state == .active)
        #expect(solidFill.isHidden)
    }

    @Test func shortcutLabelsMatchMacConventions() {
        #expect(Shortcut.commandSpace.label == "⌘Space")
        let shortcut = Shortcut(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(controlKey | optionKey), key: "J")
        #expect(shortcut.label == "⌃⌥J")
    }
}
