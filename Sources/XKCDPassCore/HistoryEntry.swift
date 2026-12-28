import Foundation
import PassphraseKit

/// A passphrase the user copied or saved. The history lives in the
/// keychain (encrypted), never in a plain file.
public struct HistoryEntry: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let parts: [Passphrase.Part]
    public let bits: Double
    public let created: Date
    public var lastUsed: Date
    public var copied = false
    /// Names of Keychain items it was saved as.
    public var savedAs: [String] = []

    public init(_ passphrase: Passphrase, at date: Date) {
        id = passphrase.id
        parts = passphrase.parts
        bits = passphrase.entropy.bits
        created = date
        lastUsed = date
    }

    public var passphrase: Passphrase { Passphrase(id: id, parts: parts, entropy: Entropy(bits: bits)) }
    public var text: String { parts.map(\.text).joined() }
}
