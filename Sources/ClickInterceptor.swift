import AppKit

/// Swallows trackpad presses made with four fingers and reports them instead.
/// While the button menu is open it also swallows the click or Escape that dismisses it.
/// Lives on the main run loop; needs Accessibility trust to create the taps.
final class ClickInterceptor {
    static let triggerFingers = 4

    /// A four-finger press at a point in global top-left coordinates.
    var onTrigger: ((CGPoint) -> Void)?
    var onDismiss: (() -> Void)?
    var isEnabled: (() -> Bool)?
    /// Whether the point (global top-left coordinates) belongs to a visible menu button.
    var isMenuButton: ((CGPoint) -> Bool)?

    var isMenuOpen = false {
        didSet { if let keyTap { CGEvent.tapEnable(tap: keyTap, enable: isMenuOpen) } }
    }

    private let fingerCount: () -> Int
    private var mouseTap: CFMachPort?
    private var keyTap: CFMachPort?
    /// True from a swallowed press until its release, so apps never see half a click.
    private var isSwallowing = false

    private static let escapeKeyCode: Int64 = 53

    init(fingerCount: @escaping () -> Int) {
        self.fingerCount = fingerCount
    }

    /// Installs the taps. Safe to call again: does nothing once installed.
    func start() {
        guard mouseTap == nil else { return }
        mouseTap = makeTap(for: [
            .leftMouseDown, .leftMouseUp, .leftMouseDragged,
            .rightMouseDown, .rightMouseUp, .rightMouseDragged,
            .otherMouseDown, .otherMouseUp, .otherMouseDragged,
        ])
        keyTap = makeTap(for: [.keyDown])
        if let keyTap { CGEvent.tapEnable(tap: keyTap, enable: false) }
    }

    private func makeTap(for types: [CGEventType]) -> CFMachPort? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, info in
                let interceptor = Unmanaged<ClickInterceptor>.fromOpaque(info!).takeUnretainedValue()
                return interceptor.shouldSwallow(type, event) ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            NSLog("Touch4Cursor: cannot create event tap")
            return nil
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return tap
    }

    private func shouldSwallow(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // Also sent when we turn keyTap off ourselves, so only ever re-enable here:
            // disabling again would send another notification, forever.
            if let mouseTap { CGEvent.tapEnable(tap: mouseTap, enable: true) }
            if let keyTap, isMenuOpen { CGEvent.tapEnable(tap: keyTap, enable: true) }
            return false

        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            let point = event.location
            if isEnabled?() == true, fingerCount() == Self.triggerFingers {
                isSwallowing = true
                DispatchQueue.main.async { self.onTrigger?(point) }
            } else if isMenuOpen, isMenuButton?(point) != true {
                isSwallowing = true
                DispatchQueue.main.async { self.onDismiss?() }
            } else {
                isSwallowing = false
            }
            return isSwallowing

        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            defer { isSwallowing = false }
            return isSwallowing

        case .keyDown:
            guard isMenuOpen else { return false }
            DispatchQueue.main.async { self.onDismiss?() }
            return event.getIntegerValueField(.keyboardEventKeycode) == Self.escapeKeyCode

        default:
            return isSwallowing
        }
    }
}
