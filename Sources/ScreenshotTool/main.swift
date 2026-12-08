import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var hotKey: HotKey!
    private lazy var settingsWindow = makeSettingsWindow(hotKey: hotKey)
    private var overlay: CaptureOverlay?
    private var annotator: AnnotatorWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = HotKey { [weak self] in self?.capture() }
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Screenshot")
        let menu = NSMenu()
        menu.addItem(withTitle: "Capture", action: #selector(capture), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func capture() {
        guard overlay == nil else { return }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            return showAlert(
                "Screen Recording permission needed",
                "Allow Screenshot in System Settings > Privacy & Security > Screen & System Audio Recording, then quit and reopen Screenshot."
            )
        }
        annotator?.close()
        overlay = CaptureOverlay { [weak self] screenshot in
            self?.overlay = nil
            guard let screenshot else { return }
            let annotator = AnnotatorWindow(screenshot)
            self?.annotator = annotator
            NSApp.activate(ignoringOtherApps: true)
            annotator.makeKeyAndOrderFront(nil)
        }
    }

    @objc private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow.center()
        settingsWindow.makeKeyAndOrderFront(nil)
    }
}

func showAlert(_ message: String, _ information: String) {
    let alert = NSAlert()
    alert.messageText = message
    alert.informativeText = information
    NSApp.activate(ignoringOtherApps: true)
    alert.runModal()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
