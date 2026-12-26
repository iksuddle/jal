import AppKit
import Carbon.HIToolbox
import Testing
@testable import Jal

@MainActor
struct PanelPositionTests {
    @Test func dragSurvivesDismissalButNotResetOrANewPanel() throws {
        _ = NSApplication.shared
        let model = LauncherModel()
        let panel = LauncherPanel(model: model)
        panel.alphaValue = 0
        defer { panel.orderOut(nil) }
        panel.toggle()
        let initial = panel.frame
        let content = try #require(panel.contentView)
        content.layoutSubtreeIfNeeded()
        let point = NSPoint(x: 30, y: initial.height / 2)
        let handle = try #require(content.hitTest(point) as? PanelDragArea)
        let field = try #require(content.subviews.first { $0 is NSTextField })
        #expect(content.hitTest(NSPoint(x: field.frame.midX, y: field.frame.midY)) !== handle)

        // performDrag(with:) is handled by WindowServer; simulate its resulting move.
        panel.setFrameOrigin(NSPoint(x: initial.minX, y: initial.minY - 40))
        let moved = panel.frame
        #expect(moved.minY == initial.minY - 40)

        panel.orderOut(nil)
        panel.toggle()
        #expect(panel.frame == moved)
        let fresh = LauncherPanel(model: LauncherModel())
        fresh.resetPosition()
        #expect(fresh.frame == initial)

        model.query = "example"
        content.layoutSubtreeIfNeeded()
        #expect(panel.frame.maxY == moved.maxY)
        #expect(!(content.hitTest(NSPoint(x: 30, y: 20)) is PanelDragArea))
        #expect(!panel.handleKey(kVK_ANSI_0, modifiers: []))
        #expect(panel.handleKey(kVK_ANSI_0, modifiers: .command))
        #expect(model.query == "example")
        #expect(panel.frame.maxY == initial.maxY)
        model.query = ""
        #expect(panel.frame == initial)
        panel.orderOut(nil)
        panel.toggle()
        #expect(panel.frame == initial)
    }

    @Test func growingNearBottomKeepsResultsVisibleWithoutLosingPosition() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let bounds = screen.visibleFrame
        let header = NSRect(x: bounds.midX - 100, y: bounds.minY + 10, width: 200, height: 68)
        let position = PanelPosition(frame: header, screen: screen)
        let expanded = try #require(position.frame(for: NSSize(width: 200, height: 373)))
        #expect(expanded.minY == bounds.minY)
        #expect(position.frame(for: header.size) == header)
    }
}
