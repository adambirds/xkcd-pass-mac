import LocalAuthentication
import Observation
import SwiftUI
import UIKit

/// Covers the app in the app switcher and locks it behind Face ID, Touch ID
/// or the passcode. The cover is its own window, so it also hides sheets,
/// alerts and menus.
@MainActor
@Observable
final class PrivacyGuard {
    private(set) var requiresUnlock: Bool
    private(set) var isLocked: Bool
    private(set) var problem: String?

    /// Called each time the app is active and unlocked.
    @ObservationIgnored var onReady: () -> Void = {}

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var window: UIWindow?
    @ObservationIgnored private var isAuthenticating = false
    // Ask automatically once per lock: a cancelled prompt makes the app
    // active again, which would otherwise ask forever.
    @ObservationIgnored private var shouldPrompt = true

    private static let key = "requireUnlock"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let required = defaults.bool(forKey: Self.key)
        requiresUnlock = required
        isLocked = required
        observe(UIApplication.willResignActiveNotification) { $0.showCover() }
        observe(UIApplication.didEnterBackgroundNotification) { $0.enteredBackground() }
        observe(UIApplication.didBecomeActiveNotification) { $0.becameActive() }
    }

    private func observe(_ name: Notification.Name, _ action: @escaping @MainActor (PrivacyGuard) -> Void) {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
    }

    /// Turning the lock on or off needs a successful unlock first.
    func setRequiresUnlock(_ on: Bool) async {
        guard on != requiresUnlock else { return }
        guard await authenticate(reason: on ? "Turn on the WordPass lock" : "Turn off the WordPass lock") else { return }
        requiresUnlock = on
        defaults.set(on, forKey: Self.key)
    }

    func unlock() async {
        guard isLocked else { return }
        shouldPrompt = false
        guard await authenticate(reason: "Unlock your passphrases") else { return }
        isLocked = false
        if UIApplication.shared.applicationState == .active { becameActive() }
    }

    /// Calls `onReady` now if the app is on screen and unlocked; otherwise
    /// it runs when that next happens.
    func runWhenReady() {
        if !isLocked, UIApplication.shared.applicationState == .active { onReady() }
    }

    func enteredBackground() {
        showCover()
        guard requiresUnlock else { return }
        isLocked = true
        shouldPrompt = true
    }

    private func becameActive() {
        if isLocked {
            showCover()
            if shouldPrompt { Task { await unlock() } }
        } else {
            window?.isHidden = true
            window = nil
            onReady()
        }
    }

    private func authenticate(reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        problem = nil
        do {
            return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch LAError.passcodeNotSet {
            problem = "Set a passcode in the Settings app to use the lock."
        } catch LAError.userCancel, LAError.appCancel, LAError.systemCancel {
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
        return false
    }

    private func showCover() {
        guard window == nil,
            let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        scene.windows.forEach { $0.endEditing(true) }
        let cover = UIWindow(windowScene: scene)
        cover.windowLevel = .alert + 1
        cover.rootViewController = UIHostingController(rootView: CoverView(privacy: self))
        cover.isHidden = false
        window = cover
    }
}

private struct CoverView: View {
    let privacy: PrivacyGuard

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 64))
            Text(privacy.isLocked ? "WordPass is locked" : "WordPass")
                .font(.title2.bold())
            if privacy.isLocked {
                if let problem = privacy.problem {
                    Text(problem).font(.callout).multilineTextAlignment(.center)
                }
                Button("Unlock") { Task { await privacy.unlock() } }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundStyle(Color(red: 0.05, green: 0.35, blue: 0.58))
                    .controlSize(.large)
            }
        }
        .foregroundStyle(.white)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.53, blue: 0.85), Color(red: 0.05, green: 0.35, blue: 0.58)],
                startPoint: .top, endPoint: .bottom
            ).ignoresSafeArea())
    }
}
