import Cocoa
import Combine

/// One status item: an eye.
///
/// Clicking the eye stretches that same item across the status area, which shoves
/// every item to its left off the bar. Clicking again brings them back.
///
/// Two details make the control survive its own collapse:
///
/// 1. A status item grows *leftward* — its right edge never moves — so the glyph
///    is drawn against that edge (`StatusItemArtwork`).
/// 2. macOS clamps a requested length (5,120 becomes 5,000 here), and the artwork
///    is drawn from the image's leading edge. Artwork sized to the *requested*
///    length therefore has its glyph clipped off the end of the button, which is
///    how the eye vanished. The artwork is rebuilt from the button's actual width
///    once layout settles.
final class StatusBarController: NSObject, ObservableObject {

    private enum DefaultsKey {
        static let autoHide = "autoHideEnabled"
        static let autoHideDelay = "autoHideDelay"
    }

    /// macOS rejects a status item longer than 10,000pt.
    private static let maxLength: CGFloat = 10_000
    /// Divider line, gap and eye — matches the expanded artwork exactly, so the
    /// drawn line sits where the boundary really is.
    private static var expandedLength: CGFloat { StatusItemArtwork.expandedWidth }

    // Internal rather than private so the test harness can inspect the item.
    let toggleItem: NSStatusItem
    private var autoHideTimer: Timer?
    private var artworkGeneration = 0
    private var watchdogTimer: Timer?
    private var offScreenTicks = 0

    @Published private(set) var isCollapsed: Bool = false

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

        // Always start expanded. The collapsed state is deliberately not persisted:
        // relaunching is the user's guaranteed way back to a visible control.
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
        artworkGeneration += 1
        let generation = artworkGeneration
        let symbolName = isCollapsed ? "eye.slash" : "eye"
        let description = isCollapsed ? "Show hidden menu bar icons" : "Hide menu bar icons"

        if isCollapsed {
            toggleItem.length = Self.collapsedLength
            // The button has not been re-laid-out yet, so draw with the requested
            // width for now and correct it once the clamp is known.
            toggleItem.button?.image = StatusItemArtwork.collapsedImage(
                symbolName: symbolName,
                width: Self.collapsedLength
            )
            resyncCollapsedArtwork(generation: generation, symbolName: symbolName)
        } else {
            toggleItem.length = Self.expandedLength
            toggleItem.button?.image = StatusItemArtwork.expandedImage(symbolName)
        }

        toggleItem.button?.setAccessibilityLabel(description)
        toggleItem.button?.toolTip = "\(description) — ⌘-drag the eye to the right of the icons you want hidden"

        // Standing guard: the eye is the only way back, so while the bar is hidden
        // something has to keep proving that it is really on screen.
        if isCollapsed {
            startWatchdog()
        } else {
            stopWatchdog()
        }
    }

    // MARK: - Watchdog

    private func startWatchdog() {
        guard watchdogTimer == nil else { return }
        offScreenTicks = 0
        watchdogTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.watchdogTick()
        }
    }

    private func stopWatchdog() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        offScreenTicks = 0
    }

    /// Two ways the control can go missing, both repaired without the user having
    /// to relaunch:
    ///
    /// 1. The button's width changes after the artwork was built (a reflow, a
    ///    display change), the artwork no longer matches it and the glyph is
    ///    clipped off the end — rebuild it.
    /// 2. The eye's right edge stops being on screen — expand and give everything
    ///    back, because a hidden bar with a hidden control is useless.
    private func watchdogTick() {
        guard isCollapsed, let button = toggleItem.button else {
            offScreenTicks = 0
            return
        }

        if let image = button.image, abs(image.size.width - button.bounds.width) > 1 {
            artworkGeneration += 1
            let generation = artworkGeneration
            Diagnostics.log("watchdog: artwork \(Int(image.size.width))pt vs button \(Int(button.bounds.width))pt — rebuilding")
            resyncCollapsedArtwork(generation: generation, symbolName: "eye.slash")
        }

        guard let frame = button.window?.frame,
              let widest = NSScreen.screens.max(by: { $0.frame.width < $1.frame.width }) else { return }

        let rightEdgeOnScreen = frame.maxX > widest.frame.minX + 1 && frame.maxX <= widest.frame.maxX + 2
        offScreenTicks = rightEdgeOnScreen ? 0 : offScreenTicks + 1

        if offScreenTicks >= 2 {
            Diagnostics.log("watchdog: eye right edge \(Int(frame.maxX)) is off screen — expanding to recover")
            offScreenTicks = 0
            toggle()
        }
    }

    /// Rebuilds the collapsed artwork from the width the button actually got, which
    /// is the only width whose right edge the glyph may be drawn against.
    private func resyncCollapsedArtwork(generation: Int, symbolName: String) {
        let sync = { [weak self] in
            guard let self,
                  self.artworkGeneration == generation,
                  self.isCollapsed,
                  let button = self.toggleItem.button else { return }

            button.layoutSubtreeIfNeeded()
            let actualWidth = button.bounds.width
            guard actualWidth > StatusItemArtwork.glyphSide else { return }
            button.image = StatusItemArtwork.collapsedImage(
                symbolName: symbolName,
                width: actualWidth
            )
        }

        // One runloop turn usually settles the clamp; the second pass covers a
        // slower reflow (display hot-plug, a busy main thread).
        DispatchQueue.main.async(execute: sync)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: sync)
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
        guard isCollapsed else { return }
        artworkGeneration += 1
        let generation = artworkGeneration
        toggleItem.length = Self.collapsedLength
        resyncCollapsedArtwork(generation: generation, symbolName: "eye.slash")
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
