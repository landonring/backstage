import Cocoa
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusBarController: StatusBarController?
    private var helpWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies each own an eye item, and each one's stretched item pushes the
        // other copy's eye off the bar, so the control can vanish no matter how
        // careful the geometry is. Only one Backstage may run.
        if Self.anotherInstanceIsRunning {
            Diagnostics.log("second instance launched (pid \(ProcessInfo.processInfo.processIdentifier)) -> quitting")
            NSApp.terminate(nil)
            return
        }

        Diagnostics.log("launching Backstage \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?") pid \(ProcessInfo.processInfo.processIdentifier)")
        statusBarController = StatusBarController()

        // Diagnostic hook: `defaults write com.landonring.backstage debugCollapse -bool true`
        // makes the app collapse itself a few seconds after launch, so the hidden state
        // can be exercised without clicking the eye.
        if UserDefaults.standard.bool(forKey: "debugCollapse") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                Diagnostics.log("debug: auto-collapsing for diagnostics")
                self?.statusBarController?.toggle()
            }
        }

        if !UserDefaults.standard.bool(forKey: "hasSeenIntro") {
            UserDefaults.standard.set(true, forKey: "hasSeenIntro")
            showHelp()
        }
    }

    /// Double-clicking Backstage.app in Finder (or running `open` on it) reaches the
    /// copy already sitting in the menu bar. An accessory app with no windows would
    /// otherwise do nothing visible, so this reveals what is hidden instead.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Diagnostics.log("reopened from the app icon -> showing hidden icons")
        statusBarController?.showIcons()
        return false
    }

    private static var anotherInstanceIsRunning: Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let current = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .contains { $0.processIdentifier != current }
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func showHelp() {
        if let window = helpWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        guard let controller = statusBarController else { return }

        let view = HelpView(controller: controller) { [weak self] in
            self?.helpWindow?.performClose(nil)
        }

        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Backstage"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        helpWindow = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
