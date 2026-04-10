// KeychainManager.swift
// AIAgentTestbed
// Created by Preet Singh on 2026-03-01
//
// Provides a thin, type-safe Swift wrapper around the iOS Keychain (SecItem API).
// Used to store the Claude API key securely instead of UserDefaults.
//
// Why Keychain?
//   - Data is encrypted at rest using device hardware keys
//   - Items excluded from unencrypted device backups
//   - Automatically wiped when app is uninstalled (unlike UserDefaults on some configs)
//
// How the SecItem API works:
//   Every Keychain operation takes a CFDictionary "query" that describes:
//     - kSecClass         → what kind of secret (generic password, cert, key, etc.)
//     - kSecAttrAccount   → a unique string name for this item (like a dictionary key)
//     - kSecAttrService   → optional namespace / grouping (we use the bundle ID)
//     - kSecValueData     → the actual secret bytes (only on save)
//     - kSecReturnData    → whether to return bytes on load
//   The functions return an OSStatus code (0 = success).

import Foundation
import Security

enum KeychainManager {

    // MARK: - Constants

    /// The service namespace for all items stored by this app.
    /// Using the bundle ID is conventional — it prevents collisions if multiple apps
    /// share the same Keychain group (e.g., via App Groups for extensions).
    private static let service = "com.asgaahu.AIAgentTestbed"

    // MARK: - Public Interface

    /// Saves or overwrites a secret string in the Keychain.
    ///
    /// - Parameters:
    ///   - value: The plaintext secret (e.g., "sk-ant-api03-...").
    ///   - account: A stable identifier for this item (e.g., "claudeAPIKey").
    /// - Throws: `KeychainError.saveFailed(status:)` if the SecItem call fails.
    static func save(value: String, account: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.invalidData
        }

        // Always delete first to avoid errSecDuplicateItem on update.
        // SecItemDelete silently ignores errSecItemNotFound, so this is safe
        // even if no prior item exists.
        delete(account: account)

        // Build the "add" query dictionary.
        //   kSecAttrAccessibleAfterFirstUnlock  → item is accessible after first
        //     device unlock, even when app is backgrounded. Good balance between
        //     security and usability for API keys.
        //   kSecAttrSynchronizable = false      → do NOT sync to iCloud Keychain.
        //     API keys are device-specific; syncing could expose them to other devices.
        let query: [CFString: Any] = [
            kSecClass:                   kSecClassGenericPassword,
            kSecAttrService:             service,
            kSecAttrAccount:             account,
            kSecValueData:               data,
            kSecAttrAccessible:          kSecAttrAccessibleAfterFirstUnlock,
            kSecAttrSynchronizable:      false
        ]

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.saveFailed(status: status)
        }
    }

    /// Loads a secret string from the Keychain.
    ///
    /// - Parameter account: The identifier used when saving.
    /// - Returns: The decrypted value, or `nil` if no item exists for this account.
    static func load(account: String) -> String? {
        // kSecReturnData: true   → return the raw bytes in the result
        // kSecMatchLimit: one    → stop after the first match (there should only be one)
        let query: [CFString: Any] = [
            kSecClass:           kSecClassGenericPassword,
            kSecAttrService:     service,
            kSecAttrAccount:     account,
            kSecReturnData:      true,
            kSecMatchLimit:      kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        return value
    }

    /// Deletes a Keychain item. Safe to call even if the item doesn't exist.
    ///
    /// - Parameter account: The identifier of the item to remove.
    @discardableResult
    static func delete(account: String) -> Bool {
        let query: [CFString: Any] = [
            kSecClass:       kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        // errSecItemNotFound is fine — deletion is idempotent
        return status == errSecSuccess || status == errSecItemNotFound
    }

    /// Returns `true` if an item exists in the Keychain for the given account.
    /// Does NOT decrypt or return the value — useful for showing a "key saved" badge.
    static func exists(account: String) -> Bool {
        let query: [CFString: Any] = [
            kSecClass:       kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData:  false,     // don't decrypt — we just want existence check
            kSecMatchLimit:  kSecMatchLimitOne
        ]
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess
    }

    // MARK: - Account Constants

    /// Stable account name for the Claude API key.
    /// Lives here so all callers use the exact same string without copy-paste errors.
    static let claudeAPIKeyAccount = "claudeAPIKey"
}

// MARK: - Errors

enum KeychainError: LocalizedError {
    case invalidData                        // string → Data conversion failed
    case saveFailed(status: OSStatus)       // SecItemAdd returned non-zero
    case loadFailed(status: OSStatus)       // SecItemCopyMatching returned non-zero (unexpected)

    var errorDescription: String? {
        switch self {
        case .invalidData:
            return "Could not convert the value to storable data."
        case .saveFailed(let status):
            // SecCopyErrorMessageString is a Keychain utility that turns OSStatus codes
            // into human-readable strings — handy for debugging.
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "Unknown error"
            return "Keychain save failed (\(status)): \(message)"
        case .loadFailed(let status):
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "Unknown error"
            return "Keychain load failed (\(status)): \(message)"
        }
    }
}
