import Domain
import Foundation
import Security

/// Persists the session tokens. Live: Keychain. Tests and previews: in memory.
public protocol TokenStore: Sendable {
    func load() throws -> TokenPair?
    func save(_ tokens: TokenPair) throws
    func clear() throws
}

public enum TokenStoreError: Error, Equatable {
    case keychain(OSStatus)
    case corruptData
}

/// Keychain-backed token store (05 §3.3). One generic-password item holds the JSON-encoded `TokenPair`.
/// Accessibility: `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` — usable for background refresh after the
/// first unlock, never migrated to another device or into backups.
public struct KeychainTokenStore: TokenStore {
    public let service: String
    public let account: String

    public init(service: String, account: String = "session-tokens") {
        self.service = service
        self.account = account
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    public func load() throws -> TokenPair? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { throw TokenStoreError.corruptData }
            do {
                return try APIJSON.makeDecoder().decode(TokenPair.self, from: data)
            } catch {
                throw TokenStoreError.corruptData
            }
        case errSecItemNotFound:
            return nil
        default:
            throw TokenStoreError.keychain(status)
        }
    }

    public func save(_ tokens: TokenPair) throws {
        let data = try APIJSON.makeEncoder().encode(tokens)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else { throw TokenStoreError.keychain(updateStatus) }
        let addQuery = baseQuery.merging(attributes) { _, new in new }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw TokenStoreError.keychain(addStatus) }
    }

    public func clear() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw TokenStoreError.keychain(status) }
    }
}

/// Non-persistent store for previews and tests.
public final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var tokens: TokenPair?

    public init(tokens: TokenPair? = nil) {
        self.tokens = tokens
    }

    public func load() throws -> TokenPair? { lock.withLock { tokens } }
    public func save(_ tokens: TokenPair) throws { lock.withLock { self.tokens = tokens } }
    public func clear() throws { lock.withLock { tokens = nil } }
}
