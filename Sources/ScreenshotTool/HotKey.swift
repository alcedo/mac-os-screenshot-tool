import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt
    var key: String

    static let standard = Shortcut(
        keyCode: UInt32(kVK_ANSI_4),
        modifiers: NSEvent.ModifierFlags([.control, .option, .command]).rawValue,
        key: "4"
    )

    private static let modifierTable: [(flag: NSEvent.ModifierFlags, symbol: String, carbon: Int)] = [
        (.control, "⌃", controlKey), (.option, "⌥", optionKey), (.shift, "⇧", shiftKey), (.command, "⌘", cmdKey),
    ]

    private var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var display: String {
        Self.modifierTable.filter { flags.contains($0.flag) }.map(\.symbol).joined() + key.uppercased()
    }

    var carbonModifiers: UInt32 {
        Self.modifierTable.filter { flags.contains($0.flag) }.reduce(0) { $0 | UInt32($1.carbon) }
    }
}

final class HotKey: ObservableObject {
    @Published var shortcut: Shortcut {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut")
            register()
        }
    }

    private let action: () -> Void
    private var ref: EventHotKeyRef?

    init(action: @escaping () -> Void) {
        self.action = action
        shortcut = UserDefaults.standard.data(forKey: "shortcut")
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .standard
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, hotKey in
            Unmanaged<HotKey>.fromOpaque(hotKey!).takeUnretainedValue().action()
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
        register()
    }

    private func register() {
        if let ref {
            UnregisterEventHotKey(ref)
        }
        ref = nil
        let id = EventHotKeyID(signature: OSType(0x5353_4854), id: 1)
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers, id, GetApplicationEventTarget(), 0, &ref)
        if status != noErr {
            NSLog("Could not register %@ as the capture shortcut (OSStatus %d)", shortcut.display, status)
        }
    }
}
