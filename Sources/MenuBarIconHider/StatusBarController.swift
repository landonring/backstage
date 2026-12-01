import Cocoa
import Combine

/// Two status items live in the menu bar:
///
///   … user's icons … | divider | eye
///
/// The eye item is created first (and never saved/restored), so it stays at the
/// far right of the app's items. The divider is created second, landing to its
/// left. When collapsed, the divider is stretched to a huge width, which shoves
/// every status item to its left — the icons the user dragged there — off the
/// screen. Expanding restores the thin divider and the icons come back.
final class StatusBarController: NSObject, ObservableObject {

    private enum DefaultsKey {
        static let isCollapsed = "isCollapsed"
        static let autoHide = "autoHideEnabled"
        static let autoHideDelay = "autoHideDelay"
    }

    /// macOS rejects a status item longer than 10,000pt.
    private static let maxLength: CGFloat = 10_000
    private static let visibleLength: CGFloat = 12

    private let toggleItem: NSStatusItem
    private let separatorItem: NSStatusItem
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
        toggleItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        separatorItem = NSStatusBar.system.statusItem(withLength: Self.visibleLength)
        autoHideEnabled = UserDefaults.standard.bool(forKey: DefaultsKey.autoHide)
        isCollapsed = UserDefaults.standard.object(forKey: DefaultsKey.isCollapsed) as? Bool ?? true

        super.init()

        // Remember where the divider was dragged, so the hidden section survives
        // relaunches. Deliberately not set on the eye item: it must stay rightmost.
        separatorItem.autosaveName = "MenuBarIconHiderSeparator"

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
        }

        if let button = separatorItem.button {
            button.image = Self.makeDividerImage()
            button.imagePosition = .imageOnly
            button.toolTip = "Hold ⌘ and drag the icons you want to hide to the left of this line"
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
        if let button = toggleItem.button {
            let symbolName = isCollapsed ? "eye.slash" : "eye"
            let description = isCollapsed ? "Show hidden menu bar icons" : "Hide menu bar icons"
            let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: description)
            image?.isTemplate = true
            button.image = image
            button.toolTip = "\(description) — right-click for options"
        }

        if isCollapsed {
            // Stretch the divider so everything to its left leaves the screen.
            separatorItem.length = Self.collapsedLength
            separatorItem.button?.image = nil
        } else {
            separatorItem.length = Self.visibleLength
            separatorItem.button?.image = Self.makeDividerImage()
        }

        UserDefaults.standard.set(isCollapsed, forKey: DefaultsKey.isCollapsed)
    }

    /// The menu bar repeats on every attached display, so the stretched divider has to
    /// be wider than the widest screen for its icons to leave the visible bar.
    private static var collapsedLength: CGFloat {
        let widest = NSScreen.screens.map(\.frame.width).max() ?? 1728
        return max(500, min(widest * 2, maxLength))
    }

    /// Displays come and go while the app runs; a laptop plugged into a wider monitor
    /// would otherwise reveal icons that were hidden on the built-in screen.
    @objc private func screenParametersChanged() {
        if isCollapsed {
            separatorItem.length = Self.collapsedLength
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
        menu.addItem(makeItem("Quit Menu Bar Icon Hider", action: #selector(menuQuit), key: "q"))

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

    // MARK: - Divider artwork

    private static func makeDividerImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 1, height: 14), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(rect: rect).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
