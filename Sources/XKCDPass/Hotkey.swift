import Carbon.HIToolbox

/// A system-wide shortcut, registered with Carbon's RegisterEventHotKey,
/// which needs no Accessibility permission. Unregisters when released.
@MainActor
final class Hotkey {
    struct Combo {
        let keyCode: UInt32
        let modifiers: UInt32
        let display: String

        /// ⌃⌥⌘G: generate a passphrase and copy it.
        static let generateAndCopy = Combo(
            keyCode: UInt32(kVK_ANSI_G), modifiers: UInt32(controlKey | optionKey | cmdKey), display: "⌃⌥⌘G")
    }

    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: @MainActor () -> Void

    /// Nil when macOS or another app already owns the combination.
    init?(combo: Combo, action: @escaping @MainActor () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let hotkey = Unmanaged<Hotkey>.fromOpaque(context).takeUnretainedValue()
                // Carbon delivers hotkey events on the main thread.
                MainActor.assumeIsolated { hotkey.action() }
                return noErr
            }, 1, &spec, context, &handler)
        let id = EventHotKeyID(signature: OSType(0x58_4B_43_44), id: 1)  // "XKCD"
        let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, id, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, ref != nil else {
            if let handler { RemoveEventHandler(handler) }
            return nil
        }
    }

    isolated deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
