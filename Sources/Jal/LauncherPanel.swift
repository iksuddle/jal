import Carbon.HIToolbox
import SwiftUI

@MainActor
final class LauncherPanel: NSPanel, NSTextFieldDelegate, NSWindowDelegate {
    private let model: LauncherModel
    private let field = NSTextField()
    private let dragArea = PanelDragArea()
    private let backgroundView = PanelBackgroundView(frame: .zero)
    private var position: PanelPosition?
    private var isPlacingProgrammatically = false
    private static let panelWidth: CGFloat = 512
    private static let headerHeight: CGFloat = 54
    fileprivate static let cornerRadius: CGFloat = 16
    var onOpen: (Application) -> Void = { _ in }
    var onSettings: () -> Void = {}
    var disablesTransparency: Bool {
        get { backgroundView.disablesTransparency }
        set { backgroundView.disablesTransparency = newValue }
    }

    override var canBecomeKey: Bool { true }

    init(model: LauncherModel) {
        self.model = model
        let size = NSSize(width: Self.panelWidth, height: Self.headerHeight)
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        animationBehavior = .none
        isReleasedWhenClosed = false
        delegate = self
        configureContent()
    }

    func toggle() {
        if isVisible {
            orderOut(nil)
            return
        }
        model.query = ""
        field.stringValue = ""
        placePanel()
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
    }

    @objc func resetPosition() {
        position = nil
        placePanel()
    }

    private func withProgrammaticMove(_ body: () -> Void) {
        isPlacingProgrammatically = true
        defer { isPlacingProgrammatically = false }
        body()
    }

    private func placePanel() {
        withProgrammaticMove {
            if let saved = position?.frame(for: frame.size) {
                setFrameOrigin(saved.origin)
                return
            }

            let pointer = NSEvent.mouseLocation
            let target = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
            if let target {
                setFrameOrigin(PanelPosition.defaultFrame(for: frame.size, in: target.visibleFrame).origin)
            }
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard !isPlacingProgrammatically, isVisible, let screen else { return }
        position = PanelPosition(frame: frame, screen: screen)
    }

    override func resignKey() {
        super.resignKey()
        orderOut(nil)
    }

    func controlTextDidChange(_ notification: Notification) {
        model.query = field.stringValue
    }

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown, (field.currentEditor() as? NSTextView)?.hasMarkedText() != true
        else { return super.sendEvent(event) }

        if !handleKey(Int(event.keyCode), modifiers: event.modifierFlags) {
            super.sendEvent(event)
        }
    }

    func handleKey(_ keyCode: Int, modifiers: NSEvent.ModifierFlags) -> Bool {
        let flags = modifiers.intersection([.control, .command, .option, .shift])
        switch (keyCode, flags) {
        case (kVK_DownArrow, []), (kVK_ANSI_N, .control):
            model.move(by: 1)
        case (kVK_UpArrow, []), (kVK_ANSI_P, .control):
            model.move(by: -1)
        case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []):
            if let app = model.selectedApp { onOpen(app) }
        case (kVK_Escape, []):
            orderOut(nil)
        case (kVK_ANSI_0, .command), (kVK_ANSI_Keypad0, .command):
            resetPosition()
        case (kVK_ANSI_Comma, .command):
            onSettings()
        default:
            return false
        }
        return true
    }

    // AppKit uses the material mask for the window shadow. Stretch only
    // the center so the corners stay round as the results list grows.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    private func configureBackground() -> NSVisualEffectView {
        backgroundView.frame = frame
        backgroundView.maskImage = Self.roundedMask(radius: Self.cornerRadius)
        contentView = backgroundView
        return backgroundView
    }

    private func searchIcon() -> NSImageView {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        icon.symbolConfiguration = .init(pointSize: 17, weight: .medium)
        icon.contentTintColor = .secondaryLabelColor
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        return icon
    }

    private func configureField() {
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 19)
        field.placeholderString = "Search apps…"
        field.setAccessibilityLabel("Search apps")
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = self
    }

    private func resultsView() -> NSHostingView<ResultsView> {
        let view = ResultsView(model: model) { [weak self] app in self?.onOpen(app) }
        let results = NSHostingView(rootView: view)
        results.sizingOptions = []
        // A collapsed hosting view may not get a SwiftUI layout pass.
        // Resize from the model so the first keystroke always expands the panel.
        model.onResultsChanged = { [weak self, weak results] in
            self?.resize(resultsHeight: results?.rootView.height ?? 0)
        }
        return results
    }

    private func configureContent() {
        let background = configureBackground()
        let icon = searchIcon()
        configureField()
        let results = resultsView()
        // The field sits above the drag area so text selection stays native.
        for view in [icon, dragArea, field, results] {
            view.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(view)
        }
        NSLayoutConstraint.activate([
            dragArea.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            dragArea.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            dragArea.topAnchor.constraint(equalTo: background.topAnchor),
            dragArea.heightAnchor.constraint(equalToConstant: Self.headerHeight),
            icon.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 18),
            icon.centerYAnchor.constraint(equalTo: background.topAnchor, constant: Self.headerHeight / 2),
            field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            field.centerYAnchor.constraint(equalTo: icon.centerYAnchor),
            field.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -18),
            results.topAnchor.constraint(equalTo: background.topAnchor, constant: Self.headerHeight),
            results.bottomAnchor.constraint(equalTo: background.bottomAnchor),
            results.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            results.trailingAnchor.constraint(equalTo: background.trailingAnchor),
        ])
    }

    private func resize(resultsHeight: CGFloat) {
        let height = Self.headerHeight + resultsHeight
        guard frame.height != height else { return }
        let size = NSSize(width: frame.width, height: height)
        let origin = NSPoint(x: frame.minX, y: frame.maxY - height)
        let rect = position?.frame(for: size) ?? NSRect(origin: origin, size: size)
        withProgrammaticMove {
            setFrame(rect, display: true)
        }
        invalidateShadow()
    }
}

private final class PanelBackgroundView: NSVisualEffectView {
    private let solidFill = NSView()

    var disablesTransparency = false {
        didSet {
            guard disablesTransparency != oldValue else { return }
            updateAppearance()
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .popover
        wantsLayer = true
        layer?.cornerRadius = LauncherPanel.cornerRadius
        layer?.masksToBounds = true
        layer?.borderWidth = 1

        // Keep an opaque view above the visual effect backdrop layer so
        // disabling transparency produces a solid fill in both appearances.
        solidFill.wantsLayer = true
        solidFill.translatesAutoresizingMaskIntoConstraints = false
        addSubview(solidFill)
        NSLayoutConstraint.activate([
            solidFill.leadingAnchor.constraint(equalTo: leadingAnchor),
            solidFill.trailingAnchor.constraint(equalTo: trailingAnchor),
            solidFill.topAnchor.constraint(equalTo: topAnchor),
            solidFill.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        updateAppearance()
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    private func updateAppearance() {
        solidFill.isHidden = !disablesTransparency
        blendingMode = disablesTransparency ? .withinWindow : .behindWindow
        state = disablesTransparency ? .inactive : .active
        effectiveAppearance.performAsCurrentDrawingAppearance {
            solidFill.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            layer?.borderColor = disablesTransparency
                ? NSColor.separatorColor.cgColor
                : NSColor.white.withAlphaComponent(0.25).cgColor
        }
    }
}
