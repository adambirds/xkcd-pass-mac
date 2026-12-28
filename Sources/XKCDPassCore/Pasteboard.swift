#if os(macOS)
import AppKit

public enum ConcealedPasteboard {
    /// nspasteboard.org markers that clipboard managers (Maccy, Alfred,
    /// Raycast, Paste…) honour: don't store or show this item.
    static let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    /// Puts a secret on the general pasteboard and returns its change count.
    @discardableResult
    public static func copy(_ text: String) -> Int {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.declareTypes([.string, concealed, transient], owner: nil)
        pasteboard.setString(text, forType: .string)
        pasteboard.setData(Data(), forType: concealed)
        pasteboard.setData(Data(), forType: transient)
        return pasteboard.changeCount
    }
}
#endif
