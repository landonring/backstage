import Cocoa
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusBarController: StatusBarController?
    private var helpWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBarController = StatusBarController()

        if !UserDefaults.standard.bool(forKey: "hasSeenIntro") {
            UserDefaults.standard.set(true, forKey: "hasSeenIntro")
            showHelp()
        }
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
        window.title = "Menu Bar Icon Hider"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        helpWindow = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
