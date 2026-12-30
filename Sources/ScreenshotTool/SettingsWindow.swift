import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

enum AnnotationColor {
    static let palette: [(name: String, color: NSColor)] = [
        ("Red", NSColor(srgbRed: 1, green: 0.23, blue: 0.19, alpha: 1)),
        ("Yellow", NSColor(srgbRed: 1, green: 0.8, blue: 0, alpha: 1)),
        ("Green", NSColor(srgbRed: 0.16, green: 0.8, blue: 0.25, alpha: 1)),
        ("Blue", NSColor(srgbRed: 0, green: 0.48, blue: 1, alpha: 1)),
        ("Black", NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)),
    ]

    static var current: NSColor {
        get {
            guard let rgb = UserDefaults.standard.array(forKey: "annotationColor") as? [CGFloat], rgb.count == 3 else {
                return palette[0].color
            }
            return NSColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
        }
        set {
            let color = newValue.usingColorSpace(.sRGB) ?? palette[0].color
            UserDefaults.standard.set([color.redComponent, color.greenComponent, color.blueComponent], forKey: "annotationColor")
        }
    }

    // The Settings color picker stores colors at lower precision, so an exact comparison would miss.
    static func paletteIndex(of color: NSColor) -> Int? {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }
        return palette.firstIndex {
            abs($0.color.redComponent - color.redComponent) < 0.002
                && abs($0.color.greenComponent - color.greenComponent) < 0.002
                && abs($0.color.blueComponent - color.blueComponent) < 0.002
        }
    }
}

func makeSettingsWindow(hotKey: HotKey) -> NSWindow {
    let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(hotKey: hotKey)))
    window.title = "Settings"
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    return window
}

private struct SettingsView: View {
    @ObservedObject var hotKey: HotKey
    @State private var recorder: Any?
    @State private var color = Color(nsColor: AnnotationColor.current)
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            LabeledContent("Capture shortcut") {
                Button(recorder == nil ? hotKey.shortcut.display : "Type shortcut…", action: toggleRecording)
            }
            ColorPicker("Annotation color", selection: $color, supportsOpacity: false)
            Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
        }
        .formStyle(.grouped)
        .frame(width: 360)
        .fixedSize()
        .onChange(of: color) { AnnotationColor.current = NSColor(color) }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            // The editor's color swatches may have changed the color since this view last showed it.
            color = Color(nsColor: AnnotationColor.current)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if recorder != nil { toggleRecording() }
        }
    }

    private func toggleRecording() {
        if let recorder {
            NSEvent.removeMonitor(recorder)
            self.recorder = nil
            return
        }
        recorder = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                toggleRecording()
                return nil
            }
            let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
            guard !flags.isDisjoint(with: [.control, .option, .command]) else {
                NSSound.beep()
                return nil
            }
            hotKey.shortcut = Shortcut(
                keyCode: UInt32(event.keyCode),
                modifiers: flags.rawValue,
                key: event.characters(byApplyingModifiers: []) ?? ""
            )
            toggleRecording()
            return nil
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try enabled ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        } catch {
            showAlert("Could not change Launch at login", error.localizedDescription)
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
