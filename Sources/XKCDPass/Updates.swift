import AppKit
import Sparkle
import SwiftUI

/// The released app (`app.xkcdpass.mac`) and local dev builds
/// (`app.xkcdpass.mac.dev`, "XKCDPass Dev") are separate apps.
enum AppFlavour {
    static let devID = "app.xkcdpass.mac.dev"

    static var isDev: Bool { Bundle.main.bundleIdentifier == devID }
    static var name: String { isDev ? "XKCDPass Dev" : "XKCDPass" }
}

/// Sparkle updates from the GitHub releases' appcast. Only release builds
/// carry a feed URL (`SUFeedURL`), so dev builds never update themselves.
@MainActor
@Observable
final class Updates {
    @ObservationIgnored private let controller: SPUStandardUpdaterController?
    private(set) var canCheck = false
    @ObservationIgnored private var observation: NSKeyValueObservation?

    init() {
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else {
            controller = nil
            return
        }
        let controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        observation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, change in
            let can = change.newValue ?? false
            Task { @MainActor in self?.canCheck = can }
        }
    }

    var isAvailable: Bool { controller != nil }

    var automaticallyUpdates: Bool {
        get { controller?.updater.automaticallyDownloadsUpdates ?? false }
        set { controller?.updater.automaticallyDownloadsUpdates = newValue }
    }

    func checkForUpdates() { controller?.checkForUpdates(nil) }

    static var versionText: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info["CFBundleVersion"] as? String ?? ""
        return build.isEmpty || build == version ? version : "\(version) (\(build))"
    }
}

/// "Check for Updates…" under the app menu's About item.
struct UpdateCommands: Commands {
    let updates: Updates

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            if updates.isAvailable {
                Button("Check for Updates…") { updates.checkForUpdates() }
                    .disabled(!updates.canCheck)
            }
        }
    }
}
