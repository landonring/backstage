import Cocoa
import Combine

/// Two status items: a divider and an eye.
///
///   … your hidden icons …  │  👁
///
/// The divider is the boundary and the thing that stretches; the eye is the control
/// and is **never** stretched.
///
/// That separation is the whole point. Inflating the eye's own item to 5,000pt made
/// macOS record the inflated geometry as the item's preferred position, which parked
/// the eye off the left edge of the screen — invisible even after expanding, with no
/// way to click it back. A status item that only ever has its natural size keeps a
/// natural on-screen position, and the stretched divider's own position never matters
/// because it is 9pt wide and unreachable while the bar is hidden.
///
/// On top of that, a health check runs once a second in both states: if the eye's
/// window stops being on screen it is recreated (fresh position), and if it ends up
/// left of the divider the bar expands itself rather than hiding the control.
final class StatusBarController: NSObject, ObservableObject {

    private enum DefaultsKey {
        static let autoHide = "autoHideEnabled"
        static let autoHideDelay = "autoHideDelay"
    }

    /// macOS rejects a status item longer than 10,000pt.
    private static let maxLength: CGFloat = 10_000

    // Internal so the test harness can inspect both items.
    private(set) var dividerItem: NSStatusItem
    private(set) var eyeItem: NSStatusItem

    private var autoHideTimer: Timer?
    private var healthTimer: Timer?
    private var calibrationAttempts = 0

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
        // The system inserts a new status item to the LEFT of the ones already there, so
        // the eye is created first and the divider second. That puts the divider on the
        // eye's left: stretching it pushes the hidden icons off the bar and leaves the
        // eye where it is. Creating them the other way round parked the divider to the
        // eye's right, where collapsing would have pushed the eye off instead.
        eyeItem = NSStatusBar.system.statusItem(withLength: StatusItemArtwork.eyeWidth)
        dividerItem = NSStatusBar.system.statusItem(withLength: StatusItemArtwork.dividerWidth)
        autoHideEnabled = UserDefaults.standard.bool(forKey: DefaultsKey.autoHide)

        super.init()

        dividerItem.autosaveName = "BackstageDivider"
        dividerItem.button?.image = StatusItemArtwork.dividerImage()
        dividerItem.button?.target = self
        dividerItem.button?.action = #selector(controlClicked(_:))
        dividerItem.button?.toolTip = "⌘-drag this line to choose which icons hide"

        configureEyeItem()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        startHealthCheck()
        applyState()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.calibrateLayout()
        }
    }


    private func configureEyeItem() {
        eyeItem.autosaveName = "BackstageEye"
        eyeItem.button?.target = self
        eyeItem.button?.action = #selector(controlClicked(_:))
        eyeItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        eyeItem.button?.imageScaling = .scaleNone
    }

    // MARK: - Public controls

    func toggle() {
        if isCollapsed {
            expand()
        } else {
            collapse()
        }
    }

    func showIcons() {
        if isCollapsed { expand() }
    }

    func hideIcons() {
        if !isCollapsed { collapse() }
    }

    // MARK: - Collapsing

    private func collapse() {
        guard hasSafeLayout else {
            Diagnostics.log("collapse refused: eye is not to the right of the divider (\(describeState()))")
            warnAboutLayout()
            return
        }

        isCollapsed = true
        dividerItem.length = Self.collapsedLength
        dividerItem.button?.image = StatusItemArtwork.dividerImage(visible: false)
        Diagnostics.log("collapse: \(describeState())")

        applyEyeState()
        scheduleAutoHide()

        // The frame read straight after setting the length is a transient: the system
        // reflows a moment later. Record where things actually settled.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.isCollapsed else { return }
            let eyeFrame = self.eyeItem.button?.window?.frame
            let onScreen = eyeFrame.map(Self.isOnScreen) ?? false
            Diagnostics.log("settled: \(self.describeState()) eyeOnScreen=\(onScreen)")
        }
    }

    private func expand() {
        isCollapsed = false
        dividerItem.length = StatusItemArtwork.dividerWidth
        dividerItem.button?.image = StatusItemArtwork.dividerImage()
        Diagnostics.log("expand: \(describeState())")

        applyEyeState()
        cancelAutoHideTimer()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self, !self.isCollapsed else { return }
            let eyeFrame = self.eyeItem.button?.window?.frame
            let onScreen = eyeFrame.map(Self.isOnScreen) ?? false
            Diagnostics.log("settled expand: \(self.describeState()) eyeOnScreen=\(onScreen) safe=\(self.hasSafeLayout)")
        }
    }

    private func applyState() {
        dividerItem.button?.image = StatusItemArtwork.dividerImage(visible: !isCollapsed)
        dividerItem.length = isCollapsed ? Self.collapsedLength : StatusItemArtwork.dividerWidth
        applyEyeState()
    }

    private func applyEyeState() {
        let symbolName = isCollapsed ? "eye.slash" : "eye"
        let description = isCollapsed ? "Show hidden menu bar icons" : "Hide menu bar icons"
        eyeItem.button?.image = StatusItemArtwork.eyeImage(symbolName)
        eyeItem.button?.setAccessibilityLabel(description)
        eyeItem.button?.toolTip = "\(description) — right-click for options"
    }

    private static var collapsedLength: CGFloat {
        let widest = NSScreen.screens.map(\.frame.width).max() ?? 1728
        return max(500, min(widest * 2, maxLength))
    }

    /// A status item has no API for "move yourself here", and the preferred-position
    /// value the system stores is measured in a way that is not documented — seeding it
    /// put the divider on the wrong side of the eye in testing. So measure the real
    /// windows on a fresh launch and, if the order is wrong, swap the two seeded values
    /// and rebuild. Up to two attempts; the outcome is logged either way.
    private func calibrateLayout() {
        guard calibrationAttempts < 2,
              let divider = dividerItem.button?.window?.frame,
              let eye = eyeItem.button?.window?.frame else { return }

        let ordered = divider.maxX <= eye.minX + 1
        Diagnostics.log("layout attempt \(calibrationAttempts): divider \(Int(divider.minX))-\(Int(divider.maxX)), eye \(Int(eye.minX))-\(Int(eye.maxX)), ordered=\(ordered)")

        if ordered {
            calibrationAttempts = 2
            return
        }

        calibrationAttempts += 1
        Diagnostics.log("layout: rebuilding both items in the corrected order")
        rebuildBothItems()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.calibrateLayout()
        }
    }

    /// Recreates both items in creation order (eye first, divider second), which is what
    /// decides their left-to-right placement.
    private func rebuildBothItems() {
        NSStatusBar.system.removeStatusItem(dividerItem)
        NSStatusBar.system.removeStatusItem(eyeItem)

        eyeItem = NSStatusBar.system.statusItem(withLength: StatusItemArtwork.eyeWidth)
        configureEyeItem()
        applyEyeState()

        dividerItem = NSStatusBar.system.statusItem(withLength: StatusItemArtwork.dividerWidth)
        dividerItem.autosaveName = "BackstageDivider"
        dividerItem.button?.image = StatusItemArtwork.dividerImage(visible: !isCollapsed)
        dividerItem.button?.target = self
        dividerItem.button?.action = #selector(controlClicked(_:))
        dividerItem.button?.toolTip = "⌘-drag this line to choose which icons hide"
    }

    /// The eye has to be to the right of the divider, otherwise stretching the divider
    /// would shove the control off the bar.
    private var hasSafeLayout: Bool {
        guard let eye = eyeItem.button?.window?.frame,
              let divider = dividerItem.button?.window?.frame else { return false }
        return eye.maxX > divider.maxX + 1 && Self.isOnScreen(eye)
    }

    static func isOnScreen(_ frame: NSRect) -> Bool {
        guard frame.width > 1, frame.height > 1 else { return false }
        let marker = NSPoint(x: frame.maxX - 1, y: frame.midY)
        return NSScreen.screens.contains { $0.frame.contains(marker) }
    }

    @objc private func screenParametersChanged() {
        if isCollapsed {
            dividerItem.length = Self.collapsedLength
        }
    }

    // MARK: - Health check

    private func startHealthCheck() {
        guard healthTimer == nil else { return }
        healthTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.healthTick()
        }
    }

    private func healthTick() {
        guard let frame = eyeItem.button?.window?.frame else {
            Diagnostics.log("health: eye item has no window — recreating it")
            rebuildEyeItem()
            return
        }

        if !Self.isOnScreen(frame) {
            Diagnostics.log("health: eye is off screen (\(describeState())) — recreating the item")
            rebuildEyeItem()
            return
        }

        if isCollapsed, let divider = dividerItem.button?.window?.frame, frame.maxX <= divider.maxX {
            Diagnostics.log("health: eye ended up left of the divider (\(describeState())) — expanding")
            expand()
        }
    }

    /// Drops the item and makes a new one. Deliberately without an autosave name, so the
    /// system gives it a default on-screen position instead of restoring a broken one.
    private func rebuildEyeItem() {
        NSStatusBar.system.removeStatusItem(eyeItem)
        eyeItem = NSStatusBar.system.statusItem(withLength: StatusItemArtwork.eyeWidth)
        eyeItem.button?.target = self
        eyeItem.button?.action = #selector(controlClicked(_:))
        eyeItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        eyeItem.button?.imageScaling = .scaleNone
        applyEyeState()
        Diagnostics.log("health: recreated the eye item")
    }

    private func describeState() -> String {
        let eye = eyeItem.button?.window?.frame
        let divider = dividerItem.button?.window?.frame
        func text(_ frame: NSRect?) -> String {
            guard let frame else { return "none" }
            return "x:\(Int(frame.minX))-\(Int(frame.maxX))"
        }
        return "eye \(text(eye)) divider \(text(divider))"
    }

    private func warnAboutLayout() {
        NSSound.beep()
        let alert = NSAlert()
        alert.messageText = "The eye is to the left of the divider"
        alert.informativeText = "Backstage hides whatever is to the left of the divider, so it will not hide anything while the eye sits on that side. Hold ⌘ and drag the eye to the right of the divider."
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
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

    @objc private func controlClicked(_ sender: NSStatusBarButton) {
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

        eyeItem.menu = menu
        eyeItem.button?.performClick(nil)
        eyeItem.menu = nil
    }

    private func makeItem(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func menuToggle() { toggle() }

    @objc private func menuToggleAutoHide() { autoHideEnabled.toggle() }

    @objc private func menuShowHelp() {
        (NSApp.delegate as? AppDelegate)?.showHelp()
    }

    @objc private func menuQuit() { NSApp.terminate(nil) }
}
