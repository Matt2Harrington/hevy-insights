import Foundation
import HevyKit
import Security

/// One value in the Keychain: encrypted, out of backups to other devices, and readable only
/// after the phone has been unlocked once since it started.
struct KeychainItem<Value: Codable & Sendable>: Sendable {
    let service: String
    let account: String

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    func load() throws -> Value? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw KeychainError(status: status) }
        // A value written by an older build that no longer decodes is treated as missing.
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    func save(_ value: Value) throws {
        let data = try JSONEncoder().encode(value)
        let update = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw KeychainError(status: update) }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }
}

public struct KeychainError: Error, Equatable {
    public let status: OSStatus
}

/// Keeps the tokens from "Connect with Hevy".
public struct KeychainTokenStore: TokenStore {
    private let item: KeychainItem<TokenSet>

    public init(service: String = "HevyConnect") {
        item = KeychainItem(service: service, account: "hevy-oauth")
    }

    public func load() async throws -> TokenSet? { try item.load() }
    public func save(_ tokens: TokenSet) async throws { try item.save(tokens) }
    public func clear() async throws { try item.clear() }
}

/// A personal API key the person pasted in, and whose it is.
struct SavedAPIKey: Codable, Sendable {
    let key: String
    let username: String
}
