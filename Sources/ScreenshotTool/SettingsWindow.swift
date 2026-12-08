import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

enum AnnotationColor {
    static var current: NSColor {
        get {
            guard let rgb = UserDefaults.standard.array(forKey: "annotationColor") as? [CGFloat], rgb.count == 3 else {
                return .systemRed
            }
            return NSColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
        }
        set {
            let color = newValue.usingColorSpace(.sRGB) ?? .systemRed
            UserDefaults.standard.set([color.redComponent, color.greenComponent, color.blueComponent], forKey: "annotationColor")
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
