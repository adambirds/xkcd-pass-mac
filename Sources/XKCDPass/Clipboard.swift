import AppKit

/// Copies passphrases so clipboard managers leave them out of their
/// history, and clears them again after a while.
@MainActor
final class Clipboard {
    /// nspasteboard.org markers that clipboard managers (Maccy, Alfred,
    /// Raycast, Paste…) honour: don't store or show this item.
    private static let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    private static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private let pasteboard = NSPasteboard.general
    private var ownedChangeCount: Int?
    private var clearTask: Task<Void, Never>?

    func copy(_ text: String, clearAfter seconds: Int) {
        pasteboard.clearContents()
        pasteboard.declareTypes([.string, Self.concealed, Self.transient], owner: nil)
        pasteboard.setString(text, forType: .string)
        pasteboard.setData(Data(), forType: Self.concealed)
        pasteboard.setData(Data(), forType: Self.transient)
        let changeCount = pasteboard.changeCount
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
