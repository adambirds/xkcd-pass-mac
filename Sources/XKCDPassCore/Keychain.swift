import Foundation
import Security

/// What to save a passphrase as.
public struct KeychainSaveRequest: Sendable {
    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        /// A generic password, found by its name: Wi-Fi, a disk image, an app…
        case named
        /// An internet password for a website, found by its address.
        case website

        public var id: String { rawValue }
    }

    public var kind: Kind = .named
    public var name = ""
    public var website = ""
    public var account = ""
    public var notes = ""

    public init() {}

    /// "github.com", "https://github.com/login", "http://nas.local:5000".
    public var websiteURL: URL? {
        let trimmed = website.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let withScheme = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: withScheme), let host = url.host(), !host.isEmpty, host.contains(".") || host == "localhost"
        else { return nil }
        return url
    }

    public var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    public var isValid: Bool {
        switch kind {
        case .named: !trimmedName.isEmpty
        case .website: websiteURL != nil
        }
    }
}

/// A Keychain item this app saved.
public struct KeychainItem: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable { case named, website }

    public let kind: Kind
    /// Generic: the service; website: the label (defaults to the host).
    public let name: String
    public let account: String
    public let server: String?
    public let scheme: String?
    public let port: Int?
    public let notes: String?
    public let created: Date?
    public let modified: Date?

    public var id: String { "\(kind)|\(server ?? name)|\(port ?? 0)|\(account)" }

    public var websiteURL: URL? {
        guard let server else { return nil }
        var parts = URLComponents()
        parts.scheme = scheme ?? "https"
        parts.host = server
        parts.port = port
        return parts.url
    }
}

public enum KeychainError: LocalizedError, Equatable {
    case duplicate
    case notFound
    case cancelled
    case status(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .duplicate: "There's already a Keychain item with that name and account."
        case .notFound: "That item is no longer in the Keychain."
        case .cancelled: "Keychain access was cancelled."
        case .status(let status):
            (SecCopyErrorMessageString(status, nil) as String?) ?? "Keychain error \(status)."
        }
    }

    init(_ status: OSStatus) {
        switch status {
        case errSecDuplicateItem: self = .duplicate
        case errSecItemNotFound: self = .notFound
        case errSecUserCanceled, errSecAuthFailed: self = .cancelled
        default: self = .status(status)
        }
    }
}

/// The user's login keychain. Items the app saves carry its creator code,
/// so it can list them without touching anything else in the keychain.
public enum Keychain {
    /// 'XKCD': marks items saved from the app.
    static let creator: FourCharCode = 0x58_4B_43_44
    static let description = "XKCDPass passphrase"
    static let webDescription = "Web form password"

    // MARK: Saving

    public static func save(_ request: KeychainSaveRequest, password: String, replacing: Bool) throws {
        let query = try primaryKey(for: request)
        if replacing {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status) }
        }
        var attributes = query
        attributes[kSecValueData as String] = Data(password.utf8)
        attributes[kSecAttrCreator as String] = creator
        let notes = request.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty { attributes[kSecAttrComment as String] = notes }
        switch request.kind {
        case .named:
            attributes[kSecAttrLabel as String] = request.trimmedName
            attributes[kSecAttrDescription as String] = description
        case .website:
            let host = request.websiteURL?.host() ?? ""
            attributes[kSecAttrLabel as String] = request.trimmedName.isEmpty ? host : request.trimmedName
            attributes[kSecAttrDescription as String] = webDescription
        }
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status) }
    }

    /// The attributes that make an item unique.
    private static func primaryKey(for request: KeychainSaveRequest) throws -> [String: Any] {
        let account = request.account.trimmingCharacters(in: .whitespaces)
        switch request.kind {
        case .named:
            return [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: request.trimmedName,
                kSecAttrAccount as String: account,
            ]
        case .website:
            guard let url = request.websiteURL, let host = url.host() else { throw KeychainError.status(errSecParam) }
            var key: [String: Any] = [
                kSecClass as String: kSecClassInternetPassword,
                kSecAttrServer as String: host,
                kSecAttrAccount as String: account,
                kSecAttrProtocol as String: url.scheme == "http" ? kSecAttrProtocolHTTP : kSecAttrProtocolHTTPS,
            ]
            if let port = url.port { key[kSecAttrPort as String] = port }
            return key
        }
    }

    // MARK: Listing, reading and deleting

    public static func items() throws -> [KeychainItem] {
        try items(of: kSecClassGenericPassword) + items(of: kSecClassInternetPassword)
    }

    private static func items(of itemClass: CFString) throws -> [KeychainItem] {
        let query: [String: Any] = [
            kSecClass as String: itemClass,
            kSecAttrCreator as String: creator,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let rows = result as? [[String: Any]] else { throw KeychainError(status) }
        return rows.map { row in
            let isWeb = itemClass == kSecClassInternetPassword
            let server = row[kSecAttrServer as String] as? String
            let proto = row[kSecAttrProtocol as String] as? String
            let port = (row[kSecAttrPort as String] as? Int).flatMap { $0 == 0 ? nil : $0 }
            return KeychainItem(
                kind: isWeb ? .website : .named,
                name: (isWeb ? row[kSecAttrLabel as String] : row[kSecAttrService as String]) as? String ?? server ?? "",
                account: row[kSecAttrAccount as String] as? String ?? "",
                server: isWeb ? server : nil,
                scheme: isWeb ? (proto == (kSecAttrProtocolHTTP as String) ? "http" : "https") : nil,
                port: port,
                notes: row[kSecAttrComment as String] as? String,
                created: row[kSecAttrCreationDate as String] as? Date,
                modified: row[kSecAttrModificationDate as String] as? Date)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func query(for item: KeychainItem) -> [String: Any] {
        var query: [String: Any] = [
            kSecAttrAccount as String: item.account,
            kSecAttrCreator as String: creator,
        ]
        switch item.kind {
        case .named:
            query[kSecClass as String] = kSecClassGenericPassword
            query[kSecAttrService as String] = item.name
        case .website:
            query[kSecClass as String] = kSecClassInternetPassword
            query[kSecAttrServer as String] = item.server ?? ""
            if let port = item.port { query[kSecAttrPort as String] = port }
        }
        return query
    }

    /// May ask the user to allow access (for example after a rebuild changed
    /// the app's signature).
    public static func password(for item: KeychainItem) throws -> String {
        var query = query(for: item)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data, let text = String(data: data, encoding: .utf8)
        else { throw KeychainError(status) }
        return text
    }

    public static func delete(_ item: KeychainItem) throws {
        let status = SecItemDelete(query(for: item) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status) }
    }

    // MARK: Private app data

    /// Reads a blob the app keeps in the keychain (the history). No creator
    /// code, so it never shows in the app's own list of saved items.
    public static func readData(service: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "data",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    public static func writeData(_ data: Data?, service: String) {
        let key: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "data",
        ]
        guard let data else {
            SecItemDelete(key as CFDictionary)
            return
        }
        let update = SecItemUpdate(key as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if update == errSecItemNotFound {
            var add = key
            add[kSecValueData as String] = data
            add[kSecAttrLabel as String] = service
            add[kSecAttrDescription as String] = "XKCDPass history"
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}
