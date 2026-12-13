import AppKit
import SwiftUI
import XKCDPassCore

/// Hides passphrases and other secrets while the screen may be broadcast or
/// recorded. Watches app launches and quits, so it switches on as soon as
/// OBS (or another watched app) starts.
@MainActor
@Observable
final class StreamerMode {
    var setting: StreamerModeSetting {
        didSet {
            defaults.set(setting.rawValue, forKey: SettingsKeys.streamerMode)
            update()
        }
    }

    /// Automatic mode reacts to the screen being captured or shared.
    var detectsCapture: Bool {
        didSet {
            defaults.set(detectsCapture, forKey: SettingsKeys.streamerDetectCapture)
            update()
        }
    }

    var watchedApps: Set<String> {
        didSet {
            defaults.set(Array(watchedApps).sorted(), forKey: SettingsKeys.streamerApps)
            update()
        }
    }

    private(set) var status = StreamerStatus(active: false, captured: false, apps: [])
    var isActive: Bool { status.active }
    /// The watched apps running now (automatic mode).
    var detected: [CaptureApp] { status.apps }
    /// macOS reports whether the screen is being captured.
    let canDetectCapture = StreamerDetection.isScreenBeingCaptured != nil

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        detectsCapture = defaults.object(forKey: SettingsKeys.streamerDetectCapture) as? Bool ?? true
        setting = defaults.string(forKey: SettingsKeys.streamerMode).flatMap(StreamerModeSetting.init) ?? .automatic
        watchedApps = (defaults.array(forKey: SettingsKeys.streamerApps) as? [String]).map(Set.init) ?? CaptureApp.defaultWatched
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            })
        }
        // New windows (Settings, sheets) get the capture exclusion as they open.
        observers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applySharingToAllWindows() }
        })
        // Screen capture has no notification, and Screen Sharing isn't an
        // app: check every second.
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        update()
    }

    /// The status line: "Streamer mode is on: OBS Studio is running."
    var reason: String {
        switch setting {
        case .always: "Streamer mode is on."
        case .never: "Streamer mode is off."
        case .automatic:
            status.active
                ? "Streamer mode is on: \(status.reason)."
                : "Streamer mode switches on when the screen is shared or recorded, or a watched app starts."
        }
    }

    func isWatched(_ app: CaptureApp) -> Bool { watchedApps.contains(app.bundleID) }

    func setWatched(_ app: CaptureApp, _ on: Bool) {
        if on { watchedApps.insert(app.bundleID) } else { watchedApps.remove(app.bundleID) }
    }

    private func update() {
        // Listing processes is the costly part: only for apps that need it.
        let needsProcesses = setting == .automatic
            && CaptureApp.known.contains { !$0.processNames.isEmpty && watchedApps.contains($0.bundleID) }
        let apps = setting == .automatic
            ? StreamerDetection.detect(
                watched: watchedApps, runningIDs: StreamerDetection.runningBundleIDs,
                processNames: needsProcesses ? StreamerDetection.runningProcessNames : [])
            : []
        let next = StreamerStatus.evaluate(
            setting: setting, detectsCapture: detectsCapture,
            captured: StreamerDetection.isScreenBeingCaptured, apps: apps)
        if next != status { status = next }
        applySharingToAllWindows()
    }

    private func applySharingToAllWindows() {
        NSApp?.windows.forEach(applySharing)
    }

    /// Asks macOS to leave our windows out of screenshots and capture.
    /// Recent macOS versions don't always honour this for full-screen
    /// capture, so the masking in the views is what really protects.
    private func applySharing(to window: NSWindow) {
        let wanted: NSWindow.SharingType = isActive ? .none : .readOnly
        if window.sharingType != wanted { window.sharingType = wanted }
    }
}

// MARK: - Masking

private struct SecretsHiddenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while streamer mode is on: views showing secrets mask them.
    var secretsHidden: Bool {
        get { self[SecretsHiddenKey.self] }
        set { self[SecretsHiddenKey.self] = newValue }
    }
}

/// Stands in for a secret while streamer mode is on.
struct HiddenSecret: View {
    var label = "Hidden while streaming"
    var size: CGFloat = 13

    var body: some View {
        Label(label, systemImage: "eye.slash")
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// The banner at the top of the window while streamer mode is on.
struct StreamerBanner: View {
    let streamer: StreamerMode

    var body: some View {
        if streamer.isActive {
            HStack(spacing: 8) {
                Image(systemName: "dot.radiowaves.left.and.right")
                Text(streamer.reason)
                Spacer()
                Text("Copy and Save still work.")
                    .foregroundStyle(.white.opacity(0.8))
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Color.purple.gradient)
        }
    }
}
