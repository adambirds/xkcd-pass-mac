import AppKit
import Foundation

/// Links /usr/local/bin/xkcdpass to the command-line tool inside the app
/// bundle, so app updates update the command too.
@MainActor
@Observable
final class CommandLineTool {
    static let linkPath = "/usr/local/bin/xkcdpass"

    private(set) var isInstalled = false
    /// Another file is at the link path (not our link).
    private(set) var isBlocked = false
    private(set) var problem: String?

    /// The tool in this app's bundle, if it's there (not under `swift run`).
    var toolURL: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/xkcdpass")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    init() { refresh() }

    func refresh() {
        let fm = FileManager.default
        let destination = try? fm.destinationOfSymbolicLink(atPath: Self.linkPath)
        isInstalled = destination != nil && destination == toolURL?.path
        isBlocked = !isInstalled && fm.fileExists(atPath: Self.linkPath) && destination == nil
    }

    func install() {
        guard let tool = toolURL else {
            problem = "This build has no command-line tool. Use a build made with scripts/build-app.sh."
            return
        }
        run("mkdir -p /usr/local/bin && ln -sfn \(Self.quote(tool.path)) \(Self.quote(Self.linkPath))") {
            try? FileManager.default.createDirectory(atPath: "/usr/local/bin", withIntermediateDirectories: true)
            try? FileManager.default.removeItem(atPath: Self.linkPath)
            try FileManager.default.createSymbolicLink(atPath: Self.linkPath, withDestinationPath: tool.path)
        }
    }

    func uninstall() {
        run("rm -f \(Self.quote(Self.linkPath))") {
            try FileManager.default.removeItem(atPath: Self.linkPath)
        }
    }

    /// Tries without privileges first; /usr/local/bin is often root-owned,
    /// so it then asks for an administrator password.
    private func run(_ shell: String, direct: () throws -> Void) {
        problem = nil
        do {
            try direct()
        } catch {
            let script = "do shell script \"\(shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\" with administrator privileges"
            var errorInfo: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&errorInfo)
            if let errorInfo, (errorInfo[NSAppleScript.errorNumber] as? Int) != -128 {
                problem = errorInfo[NSAppleScript.errorMessage] as? String ?? "Couldn't change \(Self.linkPath)."
            }
        }
        refresh()
    }

    /// Single-quotes a path for the shell.
    static func quote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
