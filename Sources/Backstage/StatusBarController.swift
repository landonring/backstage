import Cocoa
import Combine

/// One status item: an eye.
///
/// Clicking the eye stretches that same item across the status area, which shoves
/// every item to its left off the bar. Clicking again brings them back.
///
/// The eye's glyph is pinned to the item's right edge (`StatusItemArtwork`), and
/// a status item grows *leftward* — its right edge never moves. So collapsing can
/// never push the control off the screen, no matter where the user drags it. An
/// earlier two-item design (a divider that stretched, plus a separate eye) could
/// be broken by ⌘-dragging the eye to the left of the divider, which hid the only
/// control with no way back.
final class StatusBarController: NSObject, ObservableObject {

    private enum DefaultsKey {
        static let isCollapsed = "isCollapsed"
        static let autoHide = "autoHideEnabled"
        static let autoHideDelay = "autoHideDelay"
    }

    /// macOS rejects a status item longer than 10,000pt.
    private static let maxLength: CGFloat = 10_000
    private static let expandedLength: CGFloat = NSStatusItem.squareLength

    private let toggleItem: NSStatusItem
    private var autoHideTimer: Timer?

    @Published private(set) var isCollapsed: Bool

    @Published var autoHideEnabled: Bool {
        didSet {
            guard oldValue != autoHideEnabled else { return }
            UserDefaults.standard.set(autoHideEnabled, forKey: DefaultsKey.autoHide)
            if autoHideEnabled, !isCollapsed {
                scheduleAutoHide()
            } else {
                cancelAutoHideTimer()
            }
        }
    }

    var autoHideDelay: TimeInterval {
        let stored = UserDefaults.standard.double(forKey: DefaultsKey.autoHideDelay)
        return stored > 0 ? stored : 10
    }

    override init() {
        toggleItem = NSStatusBar.system.statusItem(withLength: Self.expandedLength)
        autoHideEnabled = UserDefaults.standard.bool(forKey: DefaultsKey.autoHide)
        isCollapsed = UserDefaults.standard.object(forKey: DefaultsKey.isCollapsed) as? Bool ?? true

        super.init()

        // Remember where the eye was dragged: the eye *is* the cut, so its saved
        // position is what decides which icons hide.
        toggleItem.autosaveName = "BackstageToggle"

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        if let button = toggleItem.button {
            button.target = self
            button.action = #selector(toggleButtonClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imageScaling = .scaleNone
        }

        applyState()
    }

    // MARK: - Public controls

    func toggle() {
        isCollapsed.toggle()
        applyState()

        if isCollapsed {
            cancelAutoHideTimer()
        } else {
            scheduleAutoHide()
        }
    }

    func showIcons() {
        if isCollapsed { toggle() }
    }

    func hideIcons() {
        if !isCollapsed { toggle() }
    }

    // MARK: - State

    private func applyState() {
        let symbolName = isCollapsed ? "eye.slash" : "eye"
        let description = isCollapsed ? "Show hidden menu bar icons" : "Hide menu bar icons"

        if isCollapsed {
            let width = Self.collapsedLength
            toggleItem.length = width
            toggleItem.button?.image = StatusItemArtwork.collapsedImage(symbolName: symbolName, width: width)
        } else {
            toggleItem.length = Self.expandedLength
            toggleItem.button?.image = StatusItemArtwork.symbolImage(symbolName)
        }

        toggleItem.button?.setAccessibilityLabel(description)
        toggleItem.button?.toolTip = "\(description) — ⌘-drag the eye to move the cut, right-click for options"
        UserDefaults.standard.set(isCollapsed, forKey: DefaultsKey.isCollapsed)
    }

    /// The menu bar repeats on every attached display, so the stretched item has to
    /// be wider than the widest screen for everything to leave the visible bar.
    private static var collapsedLength: CGFloat {
        let widest = NSScreen.screens.map(\.frame.width).max() ?? 1728
        return max(500, min(widest * 2, maxLength))
    }

    /// Displays come and go while the app runs; a laptop plugged into a wider monitor
    /// would otherwise reveal icons that were hidden on the built-in screen.
    @objc private func screenParametersChanged() {
        if isCollapsed {
            let width = Self.collapsedLength
            toggleItem.length = width
            toggleItem.button?.image = StatusItemArtwork.collapsedImage(
                symbolName: "eye.slash",
                width: width
            )
        }
    }

    // MARK: - Auto-hide

    private func scheduleAutoHide() {
        cancelAutoHideTimer()
        guard autoHideEnabled else { return }

        autoHideTimer = Timer.scheduledTimer(withTimeInterval: autoHideDelay, repeats: false) { [weak self] _ in
            self?.hideIcons()
        }
    }

    private func cancelAutoHideTimer() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
    }

    // MARK: - Click handling

    @objc private func toggleButtonClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isSecondaryClick = event?.type == .rightMouseUp
            || (event?.modifierFlags.contains(.control) ?? false)

        if isSecondaryClick {
            showMenu()
        } else {
            toggle()
        }
    }

    private func showMenu() {
        let menu = NSMenu()

        let toggleTitle = isCollapsed ? "Show Hidden Icons" : "Hide Icons"
        menu.addItem(makeItem(toggleTitle, action: #selector(menuToggle)))
        menu.addItem(.separator())

        let autoHideItem = makeItem("Collapse Again After \(Int(autoHideDelay)) Seconds",
                                    action: #selector(menuToggleAutoHide))
        autoHideItem.state = autoHideEnabled ? .on : .off
        menu.addItem(autoHideItem)

        menu.addItem(makeItem("How to Choose Icons…", action: #selector(menuShowHelp), key: ","))
        menu.addItem(.separator())
        menu.addItem(makeItem("Quit Backstage", action: #selector(menuQuit), key: "q"))

        // Show the menu under the icon, then detach it so left-click keeps toggling.
        toggleItem.menu = menu
        toggleItem.button?.performClick(nil)
        toggleItem.menu = nil
    }

    private func makeItem(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func menuToggle() {
        toggle()
    }

    @objc private func menuToggleAutoHide() {
        autoHideEnabled.toggle()
    }

    @objc private func menuShowHelp() {
        (NSApp.delegate as? AppDelegate)?.showHelp()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }
}
