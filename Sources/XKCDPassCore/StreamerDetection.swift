#if os(macOS)
import AppKit
import Darwin

/// When to hide passphrases and other secrets on screen.
public enum StreamerModeSetting: String, CaseIterable, Codable, Sendable, Identifiable {
    /// While the screen is being captured or shared, or a watched app is running.
    case automatic
    case always
    case never

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .automatic: "While the screen is shared or recorded"
        case .always: "Always"
        case .never: "Never"
        }
    }
}

/// An app whose running means the screen may be broadcast, recorded or
/// viewed by someone else.
public struct CaptureApp: Identifiable, Hashable, Sendable {
    public enum Category: String, CaseIterable, Sendable {
        case streaming = "Streaming and recording"
        case remote = "Remote access and screen sharing"
        case calls = "Calls and chat"
        case screenshots = "Screenshots"
    }

    public let name: String
    /// A bundle identifier, or a prefix of one ending in "*" for apps whose
    /// identifier carries a version (Camtasia 2024, ScreenFlow 10…).
    public let bundleID: String
    /// For background services that aren't apps: process names to look for.
    public let processNames: [String]
    public let category: Category
    /// Watched unless the user turns it off. Apps that run all day without
    /// sharing anything (TeamViewer, Zoom, Discord, CleanShot) start off:
    /// screen capture detection catches them when they do share.
    public let watchedByDefault: Bool

    public var id: String { bundleID }

    init(_ name: String, _ bundleID: String, _ category: Category, on: Bool = true, processes: [String] = []) {
        self.name = name
        self.bundleID = bundleID
        self.category = category
        watchedByDefault = on
        processNames = processes
    }

    public func matches(_ identifier: String) -> Bool {
        bundleID.hasSuffix("*") ? identifier.hasPrefix(bundleID.dropLast()) : identifier == bundleID
    }

    public static let known: [CaptureApp] = [
        // Streaming and recording.
        CaptureApp("OBS Studio", "com.obsproject.obs-studio", .streaming),
        CaptureApp("Streamlabs Desktop", "com.streamlabs.slobs", .streaming),
        CaptureApp("Ecamm Live", "com.ecamm.EcammLive", .streaming),
        CaptureApp("Twitch Studio", "tv.twitch.studio", .streaming),
        CaptureApp("Screen Studio", "com.timpler.screenstudio", .streaming),
        CaptureApp("Loom", "com.loom.desktop", .streaming),
        CaptureApp("Camtasia", "com.techsmith.camtasia*", .streaming),
        CaptureApp("ScreenFlow", "net.telestream.screenflow*", .streaming),
        CaptureApp("Kap", "com.wulkano.kap", .streaming),
        CaptureApp("QuickTime Player", "com.apple.QuickTimePlayerX", .streaming, on: false),
        // Remote access: someone else may be looking at the screen.
        CaptureApp("macOS Screen Sharing", "com.apple.screensharing.server", .remote, processes: ["screensharingd"]),
        CaptureApp("TeamViewer", "com.teamviewer.TeamViewer", .remote, on: false),
        CaptureApp("TeamViewer QuickSupport", "com.teamviewer.TeamViewerQS", .remote, on: false),
        CaptureApp("AnyDesk", "com.philandro.anydesk", .remote, on: false),
        CaptureApp("RustDesk", "com.carriez.rustdesk", .remote, on: false),
        CaptureApp("Splashtop Streamer", "com.splashtop.Splashtop-Streamer", .remote, on: false),
        CaptureApp("Parsec", "tv.parsec.www", .remote, on: false),
        CaptureApp("Jump Desktop Connect", "com.p5sys.jump.connect", .remote, on: false),
        CaptureApp("ConnectWise ScreenConnect", "com.screenconnect.client*", .remote, on: false),
        CaptureApp("GoTo Resolve / LogMeIn", "com.logmein.*", .remote, on: false),
        CaptureApp("Chrome Remote Desktop", "com.google.chromeremotedesktop*", .remote, on: false,
                   processes: ["remoting_me2me_host", "ChromeRemoteDesktopHost"]),
        // Calls and chat: often running without sharing the screen.
        CaptureApp("Zoom", "us.zoom.xos", .calls, on: false),
        CaptureApp("Microsoft Teams", "com.microsoft.teams2", .calls, on: false),
        CaptureApp("Webex", "Cisco-Systems.Spark", .calls, on: false),
        CaptureApp("Slack", "com.tinyspeck.slackmacgap", .calls, on: false),
        CaptureApp("Discord", "com.hnc.Discord", .calls, on: false),
        // Screenshot tools that can also record.
        CaptureApp("CleanShot X", "pl.maketheweb.cleanshotx", .screenshots, on: false),
    ]

    public static var defaultWatched: Set<String> {
        Set(known.filter(\.watchedByDefault).map(\.bundleID))
    }
}

public enum StreamerDetection {
    private typealias WatcherFunction = @convention(c) () -> Bool

    /// SkyLight's private SLSIsScreenWatcherPresent: true while any process
    /// is capturing the screen (OBS display capture, TeamViewer and Screen
    /// Sharing sessions, Zoom shares, recordings), the same state behind
    /// macOS's purple recording indicator. Looked up at run time, so a
    /// macOS without it gives nil instead of crashing.
    private nonisolated(unsafe) static let watcherFunction: WatcherFunction? = {
        for path in [
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
            "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
        ] {
            guard let handle = dlopen(path, RTLD_LAZY) else { continue }
            for name in ["SLSIsScreenWatcherPresent", "CGSIsScreenWatcherPresent"] {
                if let symbol = dlsym(handle, name) { return unsafeBitCast(symbol, to: WatcherFunction.self) }
            }
        }
        return nil
    }()

    /// Whether the screen is being captured right now; nil if macOS can't say.
    public static var isScreenBeingCaptured: Bool? { watcherFunction?() }

    /// The watched apps among the running apps and processes.
    public static func detect(
        watched: Set<String>, runningIDs: [String], processNames: Set<String> = runningProcessNames
    ) -> [CaptureApp] {
        CaptureApp.known.filter { app in
            watched.contains(app.bundleID)
                && (runningIDs.contains { app.matches($0) } || app.processNames.contains { processNames.contains($0) })
        }
    }

    /// Names of every running process, for services that aren't apps
    /// (screensharingd only runs while someone is connected).
    public static var runningProcessNames: Set<String> {
        let capacity = proc_listallpids(nil, 0)
        guard capacity > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(capacity) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard count > 0 else { return [] }
        var names = Set<String>()
        var buffer = [CChar](repeating: 0, count: 256)
        for pid in pids.prefix(Int(count)) where pid > 0 {
            if proc_name(pid, &buffer, UInt32(buffer.count)) > 0 { names.insert(String(cString: buffer)) }
        }
        return names
    }

    public static var runningBundleIDs: [String] {
        NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
    }
}

extension SavedSettings {
    public var streamerMode: StreamerModeSetting {
        defaults.string(forKey: SettingsKeys.streamerMode).flatMap(StreamerModeSetting.init) ?? .automatic
    }

    /// Whether automatic mode reacts to the screen being captured.
    public var streamerDetectsCapture: Bool {
        defaults.object(forKey: SettingsKeys.streamerDetectCapture) as? Bool ?? true
    }

    public var streamerWatchedApps: Set<String> {
        (defaults.array(forKey: SettingsKeys.streamerApps) as? [String]).map(Set.init) ?? CaptureApp.defaultWatched
    }

    /// Whether the app's streamer mode is on right now, and why.
    public func streamerModeStatus(
        runningIDs: [String] = StreamerDetection.runningBundleIDs,
        captured: Bool? = StreamerDetection.isScreenBeingCaptured
    ) -> StreamerStatus {
        StreamerStatus.evaluate(
            setting: streamerMode, detectsCapture: streamerDetectsCapture, captured: captured,
            apps: StreamerDetection.detect(watched: streamerWatchedApps, runningIDs: runningIDs))
    }
}

/// Streamer mode's state and the reasons for it.
public struct StreamerStatus: Equatable, Sendable {
    public var active: Bool
    /// The screen is being captured or shared (automatic mode).
    public var captured: Bool
    /// Watched apps that are running (automatic mode).
    public var apps: [CaptureApp]

    public init(active: Bool, captured: Bool, apps: [CaptureApp]) {
        self.active = active
        self.captured = captured
        self.apps = apps
    }

    public static func evaluate(
        setting: StreamerModeSetting, detectsCapture: Bool, captured: Bool?, apps: [CaptureApp]
    ) -> StreamerStatus {
        switch setting {
        case .never: return StreamerStatus(active: false, captured: false, apps: [])
        case .always: return StreamerStatus(active: true, captured: false, apps: [])
        case .automatic:
            let isCaptured = detectsCapture && captured == true
            return StreamerStatus(active: isCaptured || !apps.isEmpty, captured: isCaptured, apps: apps)
        }
    }

    /// "the screen is being shared" / "OBS Studio is running".
    public var reason: String {
        var parts: [String] = []
        if captured { parts.append("the screen is being shared or recorded") }
        if !apps.isEmpty {
            let names = ListFormatter.localizedString(byJoining: apps.map(\.name))
            parts.append("\(names) \(apps.count == 1 ? "is" : "are") running")
        }
        return ListFormatter.localizedString(byJoining: parts)
    }
}
#endif
