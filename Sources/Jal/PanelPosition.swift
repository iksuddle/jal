import AppKit

/// The user's preferred top-left corner, independent of the current result count.
@MainActor
struct PanelPosition {
    private let displayID: CGDirectDisplayID?
    private let offset: NSPoint

    init(frame: NSRect, screen: NSScreen) {
        displayID = screen.panelDisplayID
        let bounds = screen.visibleFrame
        offset = NSPoint(x: frame.minX - bounds.minX, y: frame.maxY - bounds.maxY)
    }

    func frame(for size: NSSize) -> NSRect? {
        guard let screen = NSScreen.screens.first(where: { $0.panelDisplayID == displayID }) else {
            return nil
        }
        let bounds = screen.visibleFrame
        let topLeft = NSPoint(x: bounds.minX + offset.x, y: bounds.maxY + offset.y)
        return Self.frame(at: topLeft, size: size, in: bounds)
    }

    static func defaultFrame(for size: NSSize, in bounds: NSRect) -> NSRect {
        let topLeft = NSPoint(
            x: round(bounds.midX - size.width / 2),
            y: round(bounds.maxY - bounds.height * 0.28)
        )
        return frame(at: topLeft, size: size, in: bounds)
    }

    private static func frame(at topLeft: NSPoint, size: NSSize, in bounds: NSRect) -> NSRect {
        // Fit the current results without overwriting the preferred position.
        let x = max(bounds.minX, min(topLeft.x, bounds.maxX - size.width))
        let top = min(bounds.maxY, max(topLeft.y, bounds.minY + size.height))
        return NSRect(origin: NSPoint(x: x, y: top - size.height), size: size)
    }
}

private extension NSScreen {
    var panelDisplayID: CGDirectDisplayID? {
        if #available(macOS 26, *) {
            return cgDirectDisplayID
        }
        return deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

final class PanelDragArea: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}
