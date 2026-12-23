import AppKit

/// Connects a four-finger press to the button menu and the menu to the window under the cursor.
final class MenuController {
    var isEnabled = true {
        didSet { if !isEnabled { menu.hide() } }
    }

    private let interceptor: ClickInterceptor
    private let menu = ButtonMenu()
    private let queue = DispatchQueue(label: "touch4cursor.accessibility", qos: .userInteractive)
    private var target: TargetWindow?

    init(fingerCount: @escaping () -> Int = { TouchMonitor.shared.fingerCount }) {
        interceptor = ClickInterceptor(fingerCount: fingerCount)
        interceptor.onTrigger = { [weak self] in self?.open(at: $0) }
        interceptor.onDismiss = { [weak self] in self?.menu.hide() }
        interceptor.isMenuButton = { [weak self] in self?.menu.hasButton(at: Self.flip($0)) ?? false }
        interceptor.isEnabled = { [weak self] in self?.isEnabled ?? false }
        menu.onSelect = { [weak self] in self?.perform($0) }
        menu.onClose = { [weak self] in self?.interceptor.isMenuOpen = false }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.menu.hide() }
    }

    func start() {
        interceptor.start()
    }

    private func open(at point: CGPoint) {
        menu.hide()
        queue.async { [weak self] in
            let found = TargetWindow.at(point)
            DispatchQueue.main.async {
                guard let self, self.isEnabled, let found else { return }
                self.target = found
                self.menu.show(at: Self.flip(point), enabled: found.availableActions,
                               supportsFullScreen: found.supportsFullScreen)
                self.interceptor.isMenuOpen = true
            }
        }
    }

    private func perform(_ action: WindowAction) {
        guard let target else { return }
        self.target = nil
        queue.async { target.perform(action) }
    }

    /// Converts between global top-left (Quartz) and bottom-left (AppKit) coordinates.
    private static func flip(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - point.y)
    }
}
