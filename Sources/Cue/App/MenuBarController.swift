import AppKit

/// Owns the menu-bar status item and the app's top-level menu. The menu is
/// rebuilt each time it opens (`menuNeedsUpdate`) so it always reflects current
/// enabled and permission state.
final class MenuBarController: NSObject, NSMenuDelegate {

    private weak var controller: CueController?
    private let statusItem: NSStatusItem

    init(controller: CueController) {
        self.controller = controller
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureButton()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        refresh()
    }

    // MARK: - Status item appearance

    private func configureButton() {
        guard let button = statusItem.button else { return }
        let image = NSImage(systemSymbolName: "text.cursor", accessibilityDescription: AppInfo.name)
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        button.image = image?.withSymbolConfiguration(config)
        button.image?.isTemplate = true
        button.toolTip = "\(AppInfo.name) — \(AppInfo.tagline)"
    }

    /// Update the status-item glyph to reflect active / paused / needs-permission.
    func refresh() {
        guard let button = statusItem.button else { return }
        let healthy = (controller?.isEnabled ?? false) && (controller?.permissions.allGranted ?? false)
        button.appearsDisabled = !healthy
    }

    // MARK: - Menu construction

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let controller else { return }

        let header = NSMenuItem(
            title: controller.isEnabled ? "\(AppInfo.name) is active" : "\(AppInfo.name) is paused",
            action: nil, keyEquivalent: ""
        )
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        // Permission warnings, only shown when something is missing.
        var showedWarning = false
        if !controller.permissions.hasAccessibility {
            menu.addItem(warning("Grant Accessibility access…", #selector(grantAccessibility)))
            showedWarning = true
        }
        if !controller.permissions.hasInputMonitoring {
            menu.addItem(warning("Grant Input Monitoring access…", #selector(grantInputMonitoring)))
            showedWarning = true
        }
        if showedWarning {
            menu.addItem(.separator())
        }

        let enable = item("Enable Suggestions", #selector(toggleEnabled))
        enable.state = controller.isEnabled ? .on : .off
        menu.addItem(enable)
        menu.addItem(.separator())

        addEngineSection(to: menu, controller: controller)
        menu.addItem(.separator())

        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(item("About \(AppInfo.name)", #selector(showAbout)))
        menu.addItem(.separator())
        menu.addItem(item("Quit \(AppInfo.name)", #selector(quit), key: "q"))
    }

    private func addEngineSection(to menu: NSMenu, controller: CueController) {
        let header = NSMenuItem(title: "Suggestion engine", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let openAI = item("OpenAI (cloud)", #selector(selectOpenAIEngine))
        openAI.state = controller.engineChoice == .openai ? .on : .off
        menu.addItem(openAI)

        let local = item("On-device (Apple)", #selector(selectLocalEngine))
        local.state = controller.engineChoice == .local ? .on : .off
        switch controller.localEngineAvailability {
        case .available:
            local.isEnabled = true
        case .unavailable(let reason):
            local.isEnabled = false
            local.toolTip = reason
        }
        menu.addItem(local)
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func warning(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = self.item(title, action)
        let image = NSImage(systemSymbolName: "exclamationmark.triangle.fill",
                            accessibilityDescription: "Warning")
        item.image = image
        return item
    }

    // MARK: - Actions

    @objc private func toggleEnabled() {
        controller?.toggleEnabled()
        refresh()
    }

    @objc private func selectOpenAIEngine() {
        controller?.setEngine(.openai)
    }

    @objc private func selectLocalEngine() {
        controller?.setEngine(.local)
    }

    @objc private func grantAccessibility() {
        controller?.permissions.requestAccessibility()
        controller?.permissions.openAccessibilitySettings()
    }

    @objc private func grantInputMonitoring() {
        controller?.permissions.requestInputMonitoring()
        controller?.permissions.openInputMonitoringSettings()
    }

    @objc private func openSettings() {
        let alert = NSAlert()
        alert.messageText = "Settings are coming soon"
        alert.informativeText = """
        \(AppInfo.name) \(AppInfo.displayVersion)

        The settings window (API key, engine choice, hotkeys, per-app rules) is \
        under construction. For now, use the menu to enable or pause suggestions.
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: AppInfo.name,
            .applicationVersion: AppInfo.version,
            .version: AppInfo.build,
            .credits: NSAttributedString(
                string: AppInfo.tagline,
                attributes: [.font: NSFont.systemFont(ofSize: 11)]
            )
        ])
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
