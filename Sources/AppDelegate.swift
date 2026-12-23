import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = MenuController()
    private var statusItem: NSStatusItem!
    private var trustTimer: Timer?

    private static let disabledKey = "disabled"

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        controller.isEnabled = !UserDefaults.standard.bool(forKey: Self.disabledKey)
        TouchMonitor.shared.restart()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in TouchMonitor.shared.restart() }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in TouchMonitor.shared.restart() }

        if AXIsProcessTrusted() {
            controller.start()
        } else {
            requestAccess()
            trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                guard AXIsProcessTrusted() else { return }
                timer.invalidate()
                self?.controller.start()
                self?.updateIcon()
            }
        }
        updateIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        TouchMonitor.shared.stopMonitoring()
    }

    /// Four dots in a row, one per finger.
    private static let dotsIcon: NSImage? = {
        let count = 4
        let diameter: CGFloat = 4
        let gap: CGFloat = 2
        let width = CGFloat(count) * diameter + CGFloat(count - 1) * gap
        let image = NSImage(size: NSSize(width: width, height: diameter), flipped: false) { _ in
            NSColor.black.setFill()
            for i in 0..<count {
                let x = CGFloat(i) * (diameter + gap)
                NSBezierPath(ovalIn: NSRect(x: x, y: 0, width: diameter, height: diameter)).fill()
            }
            return true
        }
        image.accessibilityDescription = "Touch4Cursor"
        return image
    }()

    private func updateIcon() {
        let image = AXIsProcessTrusted()
            ? Self.dotsIcon
            : NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Touch4Cursor")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.appearsDisabled = !controller.isEnabled
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            menu.addItem(item("Grant Accessibility Access…", "Дать доступ к Универсальному доступу…",
                              #selector(requestAccess)))
            menu.addItem(.separator())
        }
        let enabled = item("Enabled", "Включено", #selector(toggleEnabled))
        enabled.state = controller.isEnabled ? .on : .off
        menu.addItem(enabled)

        let login = item("Launch at Login", "Запускать при входе", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        let languages = NSMenu()
        for language in Language.allCases {
            let entry = NSMenuItem(title: language.nativeName, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = language
            entry.state = Language.current == language ? .on : .off
            languages.addItem(entry)
        }
        let languageItem = item("Language", "Язык", nil)
        languageItem.submenu = languages
        menu.addItem(languageItem)

        menu.addItem(.separator())
        menu.addItem(item("Quit", "Выйти", #selector(quit)))
    }

    private func item(_ english: String, _ russian: String, _ action: Selector?) -> NSMenuItem {
        let title = Language.current == .russian ? russian : english
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func requestAccess() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    @objc private func toggleEnabled() {
        controller.isEnabled.toggle()
        UserDefaults.standard.set(!controller.isEnabled, forKey: Self.disabledKey)
        updateIcon()
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let language = sender.representedObject as? Language else { return }
        Language.current = language
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            NSLog("Touch4Cursor: login item change failed: \(error)")
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
