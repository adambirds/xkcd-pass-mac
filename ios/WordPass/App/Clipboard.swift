import UIKit
import UniformTypeIdentifiers

/// Copies secrets with an expiry date, so iOS clears them on time even
/// when WordPass isn't running, and keeps them off other devices.
@MainActor
enum Clipboard {
    static func options(clearAfter seconds: Int, shareWithDevices: Bool, now: Date = .now)
        -> [UIPasteboard.OptionsKey: Any]
    {
        var options: [UIPasteboard.OptionsKey: Any] = [.localOnly: !shareWithDevices]
        if seconds > 0 { options[.expirationDate] = now.addingTimeInterval(Double(seconds)) }
        return options
    }

    static func copy(_ text: String, clearAfter seconds: Int, shareWithDevices: Bool) {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: text]],
            options: options(clearAfter: seconds, shareWithDevices: shareWithDevices))
    }
}
