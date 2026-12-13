import XKCDPassCore
import AppKit

/// Copies passphrases so clipboard managers leave them out of their
/// history, and clears them again after a while.
@MainActor
final class Clipboard {
    private let pasteboard = NSPasteboard.general
    private var ownedChangeCount: Int?
    private var clearTask: Task<Void, Never>?

    func copy(_ text: String, clearAfter seconds: Int) {
        let changeCount = ConcealedPasteboard.copy(text)
        ownedChangeCount = changeCount

        clearTask?.cancel()
        guard seconds > 0 else { return }
        clearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.clearIfOurs()
        }
    }

    /// Clears the clipboard only if nothing else has been copied since.
    func clearIfOurs() {
        guard let ownedChangeCount, pasteboard.changeCount == ownedChangeCount else { return }
        pasteboard.clearContents()
        self.ownedChangeCount = nil
    }
}
