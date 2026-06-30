import AppKit

/// Owns the menu-bar status item and the app's top-level menu.
///
/// In Phase 1 this is mostly chrome: an enable/disable toggle, a settings entry
/// point, about, and quit. Later phases wire the toggle to the live suggestion
/// pipeline and replace the placeholder settings action with a real window.
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let enabledDefaultsKey = "CueSuggestionsEnabled"

    private var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: enabledDefaultsKey)
            refresh()
        }
    }

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // Default to enabled on first launch.
        if UserDefaults.standard.object(forKey: enabledDefaultsKey) == nil {
            UserDefaults.standard.set(true, forKey: enabledDefaultsKey)
        }
        isEnabled = UserDefaults.standard.bool(forKey: enabledDefaultsKey)
        super.init()
        configureButton()
        statusItem.menu = makeMenu()
        refresh()
    }

    // MARK: - Status item

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.image = symbolImage()
        button.image?.isTemplate = true
        button.toolTip = "\(AppInfo.name) — \(AppInfo.tagline)"
    }

    private func symbolImage() -> NSImage? {
        // A single glyph; enabled/paused state is conveyed via `appearsDisabled`.
        let image = NSImage(systemSymbolName: "text.cursor", accessibilityDescription: AppInfo.name)
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        return image?.withSymbolConfiguration(config)
    }

    private func refresh() {
        configureButton()
        statusItem.button?.appearsDisabled = !isEnabled
        rebuildMenuState()
    }

    // MARK: - Menu

    private var enableItem: NSMenuItem?
    private var statusHeaderItem: NSMenuItem?

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let header = NSMenuItem(title: statusHeaderTitle(), action: nil, keyEquivalent: "")
        header.isEnabled = false
        statusHeaderItem = header
        menu.addItem(header)

        menu.addItem(.separator())

        let enable = NSMenuItem(
            title: "Enable Suggestions",
            action: #selector(toggleEnabled),
            keyEquivalent: ""
        )
        enable.target = self
        enableItem = enable
        menu.addItem(enable)

        menu.addItem(.separator())

        let settings = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settings.target = self
        menu.addItem(settings)

        let about = NSMenuItem(
            title: "About \(AppInfo.name)",
            action: #selector(showAbout),
            keyEquivalent: ""
        )
        about.target = self
        menu.addItem(about)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "Quit \(AppInfo.name)",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)

        return menu
    }

    private func statusHeaderTitle() -> String {
        isEnabled ? "\(AppInfo.name) is active" : "\(AppInfo.name) is paused"
    }

    private func rebuildMenuState() {
        statusHeaderItem?.title = statusHeaderTitle()
        enableItem?.state = isEnabled ? .on : .off
    }

    // MARK: - Actions

    @objc private func toggleEnabled() {
        isEnabled.toggle()
    }

    @objc private func openSettings() {
        // Placeholder until the real settings window lands in Phase 6.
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
