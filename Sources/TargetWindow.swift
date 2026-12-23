import AppKit
import ApplicationServices

/// Private but long-stable: maps an Accessibility window to its window server id.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

enum WindowAction: CaseIterable {
    case close, minimize, zoom
}

/// Another app's window, controlled through the Accessibility API.
/// Calls may block on a busy app, so use it off the main thread.
struct TargetWindow {
    let pid: pid_t
    let supportsFullScreen: Bool
    let availableActions: Set<WindowAction>

    private let element: AXUIElement

    private static let fullScreenAttribute = "AXFullScreen"
    private static let messagingTimeout: Float = 0.5

    /// The topmost window under a point in global top-left coordinates.
    static func at(_ point: CGPoint) -> TargetWindow? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return nil }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var coveringPID: pid_t?

        for info in list {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer >= 0, layer < Int(CGWindowLevelForKey(.dockWindow)),
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo),
                  bounds.contains(point) else { continue }

            // Never reach through one app's window to another app's window behind it.
            if let coveringPID, coveringPID != pid { return nil }
            if let element = axWindow(id: id, pid: pid) {
                let target = TargetWindow(element: element, pid: pid)
                if !target.availableActions.isEmpty { return target }
            }
            // Sheets, popovers and helper windows: keep looking for their parent in the same app.
            if layer == 0 { coveringPID = pid }
        }
        return nil
    }

    private init(element: AXUIElement, pid: pid_t) {
        self.element = element
        self.pid = pid

        var settable = DarwinBoolean(false)
        let status = AXUIElementIsAttributeSettable(element, Self.fullScreenAttribute as CFString, &settable)
        supportsFullScreen = status == .success && settable.boolValue

        availableActions = Set(WindowAction.allCases.filter { action in
            guard let button = Self.button(for: action, in: element) else { return false }
            return Self.copyAttribute(button, kAXEnabledAttribute) as? Bool ?? true
        })
    }

    func perform(_ action: WindowAction) {
        if action == .zoom, supportsFullScreen {
            NSRunningApplication(processIdentifier: pid)?.activate()
            AXUIElementPerformAction(element, kAXRaiseAction as CFString)
            let isFullScreen = Self.copyAttribute(element, Self.fullScreenAttribute) as? Bool ?? false
            AXUIElementSetAttributeValue(element, Self.fullScreenAttribute as CFString, !isFullScreen as CFBoolean)
            return
        }
        guard let button = Self.button(for: action, in: element) else { return }
        AXUIElementPerformAction(button, kAXPressAction as CFString)
    }

    // MARK: - AX helpers

    private static func axWindow(id: CGWindowID, pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, messagingTimeout)
        guard let windows = copyAttribute(app, kAXWindowsAttribute) as? [AXUIElement] else { return nil }
        let match = windows.first { window in
            var windowID: CGWindowID = 0
            return _AXUIElementGetWindow(window, &windowID) == .success && windowID == id
        }
        if let match { AXUIElementSetMessagingTimeout(match, messagingTimeout) }
        return match
    }

    private static func button(for action: WindowAction, in window: AXUIElement) -> AXUIElement? {
        let attribute: String
        switch action {
        case .close: attribute = kAXCloseButtonAttribute
        case .minimize: attribute = kAXMinimizeButtonAttribute
        case .zoom: attribute = kAXZoomButtonAttribute
        }
        guard let value = copyAttribute(window, attribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func copyAttribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
