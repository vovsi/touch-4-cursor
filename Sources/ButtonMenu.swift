import AppKit

/// The three window buttons shown in an arc around the cursor.
final class ButtonMenu {
    var onSelect: ((WindowAction) -> Void)?
    var onClose: (() -> Void)?

    private var panel: MenuPanel?
    private var content: MenuView?
    private var moveMonitor: Any?

    /// Moving the cursor this far away dismisses the menu.
    private static let dismissDistance: CGFloat = 140
    private static let fadeDuration: TimeInterval = 0.14

    /// - Parameter point: cursor position in AppKit screen coordinates.
    func show(at point: CGPoint, enabled: Set<WindowAction>, supportsFullScreen: Bool) {
        hide()
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) else { return }

        let size = MenuView.size
        // Open downwards when there is no room above the cursor.
        let opensDown = point.y + size.height / 2 > screen.frame.maxY
        var frame = CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                           width: size.width, height: size.height)
        frame.origin.x = min(max(frame.minX, screen.frame.minX), screen.frame.maxX - size.width)

        let panel = MenuPanel(frame: frame, supportsFullScreen: supportsFullScreen)
        let content = MenuView(enabled: enabled, opensDown: opensDown)
        content.onSelect = { [weak self] action in
            self?.hide()
            self?.onSelect?(action)
        }
        panel.contentView = content
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        self.panel = panel
        self.content = content

        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            content.expand(animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }

        moveMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            let cursor = NSEvent.mouseLocation
            if hypot(cursor.x - point.x, cursor.y - point.y) > Self.dismissDistance { self?.hide() }
        }
    }

    func hide() {
        guard let panel else { return }
        if let moveMonitor { NSEvent.removeMonitor(moveMonitor) }
        moveMonitor = nil
        self.panel = nil
        content = nil
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 0
        }, completionHandler: { panel.orderOut(nil) })
        onClose?()
    }

    /// - Parameter point: AppKit screen coordinates.
    func hasButton(at point: CGPoint) -> Bool {
        guard let panel, let content else { return false }
        return content.action(at: content.convert(panel.convertPoint(fromScreen: point), from: nil)) != nil
    }
}

/// A floating panel that never takes focus, so the target app stays as it is.
private final class MenuPanel: NSPanel {
    private let supportsFullScreen: Bool

    init(frame: CGRect, supportsFullScreen: Bool) {
        self.supportsFullScreen = supportsFullScreen
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // The system buttons ask their window how to look. These answers give them the colors of
    // an active window; if a future macOS stops asking, they merely turn gray.
    @objc(_hasActiveAppearance) private func hasActiveAppearance() -> Bool { true }
    @objc(_hasActiveControls) private func hasActiveControls() -> Bool { true }
    @objc(_hasKeyAppearance) private func hasPrivateKeyAppearance() -> Bool { true }
    @objc(hasKeyAppearance) private func hasKeyAppearance() -> Bool { true }
    @objc(hasMainAppearance) private func hasMainAppearance() -> Bool { true }

    /// The green button draws the full screen glyph only for windows that support full screen.
    override var collectionBehavior: NSWindow.CollectionBehavior {
        get {
            let real = super.collectionBehavior
            return supportsFullScreen ? real.subtracting(.fullScreenAuxiliary).union(.fullScreenPrimary) : real
        }
        set { super.collectionBehavior = newValue }
    }
}

/// Lays the buttons out and handles the mouse; the buttons themselves only draw.
private final class MenuView: NSView {
    var onSelect: ((WindowAction) -> Void)?

    /// Size relative to the buttons in a window title bar (14 pt).
    private static let scale: CGFloat = 1.5
    private static let nativeDiameter: CGFloat = 14
    private static let diameter = nativeDiameter * scale
    /// Distance from the cursor to the button centers.
    private static let radius: CGFloat = 34
    /// Extra clickable margin around each button.
    private static let hitMargin: CGFloat = 5

    static let size: CGSize = {
        let side = 2 * (radius + diameter / 2 + hitMargin)
        return CGSize(width: side, height: side)
    }()

    private let holders: [(action: WindowAction, view: ButtonHolder, center: CGPoint)]
    private let enabled: Set<WindowAction>
    private var pressed: WindowAction?

    init(enabled: Set<WindowAction>, opensDown: Bool) {
        self.enabled = enabled
        let layout: [(WindowAction, NSWindow.ButtonType, CGFloat)] = [
            (.close, .closeButton, 150), (.minimize, .miniaturizeButton, 90), (.zoom, .zoomButton, 30),
        ]
        let middle = CGPoint(x: Self.size.width / 2, y: Self.size.height / 2)
        holders = layout.compactMap { action, type, degrees in
            guard let holder = ButtonHolder(type: type, diameter: Self.diameter,
                                            nativeDiameter: Self.nativeDiameter) else { return nil }
            holder.button.isEnabled = enabled.contains(action)
            let angle = degrees * .pi / 180 * (opensDown ? -1 : 1)
            let center = CGPoint(x: middle.x + cos(angle) * Self.radius, y: middle.y + sin(angle) * Self.radius)
            return (action, holder, center)
        }
        super.init(frame: CGRect(origin: .zero, size: Self.size))

        for holder in holders {
            // Start under the cursor; expand() moves them out.
            holder.view.setFrameOrigin(Self.origin(forCenter: middle))
            addSubview(holder.view)
        }
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    required init?(coder: NSCoder) { nil }

    func expand(animated: Bool) {
        for holder in holders {
            let origin = Self.origin(forCenter: holder.center)
            if animated {
                holder.view.animator().setFrameOrigin(origin)
            } else {
                holder.view.setFrameOrigin(origin)
            }
        }
    }

    func action(at point: CGPoint) -> WindowAction? {
        holders.first {
            hypot(point.x - $0.center.x, point.y - $0.center.y) <= Self.diameter / 2 + Self.hitMargin
        }?.action
    }

    private static func origin(forCenter center: CGPoint) -> CGPoint {
        CGPoint(x: center.x - diameter / 2, y: center.y - diameter / 2)
    }

    // MARK: - Mouse

    // The system buttons must not get events: the green one would open its own tiling menu.
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) { updateHover(event) }
    override func mouseMoved(with event: NSEvent) { updateHover(event) }
    override func mouseExited(with event: NSEvent) { setGlyphsVisible(false) }

    override func mouseDown(with event: NSEvent) {
        pressed = enabledAction(for: event)
        updateHighlight(pressed)
    }

    override func mouseDragged(with event: NSEvent) {
        let current = enabledAction(for: event)
        updateHighlight(current == pressed ? pressed : nil)
    }

    override func mouseUp(with event: NSEvent) {
        let released = enabledAction(for: event)
        updateHighlight(nil)
        defer { pressed = nil }
        if let released, released == pressed { onSelect?(released) }
    }

    private func enabledAction(for event: NSEvent) -> WindowAction? {
        guard let action = action(at: convert(event.locationInWindow, from: nil)) else { return nil }
        return enabled.contains(action) ? action : nil
    }

    private func updateHover(_ event: NSEvent) {
        setGlyphsVisible(action(at: convert(event.locationInWindow, from: nil)) != nil)
    }

    private func setGlyphsVisible(_ visible: Bool) {
        holders.forEach { $0.view.showsGlyph = visible }
    }

    private func updateHighlight(_ action: WindowAction?) {
        holders.forEach { $0.view.button.highlight($0.action == action) }
    }
}

/// Hosts a real title bar button, so its look always matches the running macOS version.
private final class ButtonHolder: NSView {
    let button: NSButton

    var showsGlyph = false {
        didSet { if showsGlyph != oldValue { refreshButton() } }
    }

    /// Makes the system button ask `_mouseInGroup:` again; a plain redraw keeps its old state.
    private func refreshButton() {
        let hoverChanged = Selector(("mouseEnteredOrExited"))
        if button.responds(to: hoverChanged) { button.perform(hoverChanged) }
        button.needsDisplay = true
    }

    init?(type: NSWindow.ButtonType, diameter: CGFloat, nativeDiameter: CGFloat) {
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
        guard let button = NSWindow.standardWindowButton(type, for: style) else { return nil }
        self.button = button
        super.init(frame: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        // Scaling the bounds keeps the vector drawing sharp.
        setBoundsSize(CGSize(width: nativeDiameter, height: nativeDiameter))
        button.setFrameOrigin(.zero)
        addSubview(button)
    }

    required init?(coder: NSCoder) { nil }

    /// Asked by the system button to decide whether to draw its glyph.
    @objc(_mouseInGroup:) private func mouseInGroup(_ button: NSButton) -> Bool { showsGlyph }
}
