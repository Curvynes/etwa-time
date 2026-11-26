import Foundation
import Security

/// Abstraction for secure token/credential persistence so services remain unit-testable.
protocol KeychainStoring: Sendable {
    func saveData(_ data: Data, for key: String) throws
    func loadData(for key: String) throws -> Data?
    func deleteValue(for key: String) throws
}

enum KeychainError: LocalizedError, Equatable {
    case unexpectedStatus(OSStatus)
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                return "Keychain error (\(status)): \(message)"
            }
            return "Keychain operation failed with status \(status)."
        case .encodingFailed:
            return "Failed to encode value for Keychain storage."
        }
    }
}

/// Persists sensitive session tokens on-device using Apple's iOS Keychain.
final class KeychainStore: KeychainStoring, @unchecked Sendable {
    /// Required accessibility so `BGAppRefreshTask` can read tokens while the device is locked after first unlock.
    static var defaultAccessibility: CFString {
        kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    }

    static let backgroundAccessibilityValue: String = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String

    private let service: String
    private let lock = NSLock()

    init(service: String = "ch.bbcag.student.keychain") {
        self.service = service
    }

    func saveData(_ data: Data, for key: String) throws {
        lock.lock()
        defer { lock.unlock() }

        let query = baseQuery(for: key)
        let attributes = Self.saveAttributes(data: data)

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            try addItem(data: data, for: key)
            return
        }

        // Handle legacy items whose accessibility attribute cannot be updated in-place via SecItemUpdate
        // by backing up any readable payload before replacing and restoring if re-add fails.
        let backupData = copyExistingDataWithoutMigration(for: key)
        let deleteStatus = SecItemDelete(query as CFDictionary)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(updateStatus)
        }

        do {
            try addItem(data: data, for: key)
        } catch {
            if let backupData {
                var restoreQuery = query
                restoreQuery[kSecValueData as String] = backupData
                _ = SecItemAdd(restoreQuery as CFDictionary, nil)
            }
            throw error
        }
    }

    func loadData(for key: String) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }

        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            if let attributes = item as? [String: Any],
               let data = attributes[kSecValueData as String] as? Data {
                let currentAccess = attributes[kSecAttrAccessible as String] as? String
                if currentAccess != Self.backgroundAccessibilityValue {
                    migrateAccessibilityIfNeeded(for: key, data: data)
                }
                return data
            }
            return item as? Data
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func deleteValue(for key: String) throws {
        lock.lock()
        defer { lock.unlock() }

        let status = SecItemDelete(baseQuery(for: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    static func saveAttributes(data: Data) -> [String: Any] {
        [
            kSecValueData as String: data,
            kSecAttrAccessible as String: defaultAccessibility
        ]
    }

    private func baseQuery(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }

    private func addItem(data: Data, for key: String) throws {
        var addQuery = baseQuery(for: key)
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = Self.defaultAccessibility

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecSuccess {
            return
        }
        if addStatus == errSecDuplicateItem {
            let retryStatus = SecItemUpdate(
                baseQuery(for: key) as CFDictionary,
                Self.saveAttributes(data: data) as CFDictionary
            )
            guard retryStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(retryStatus)
            }
            return
        }
        throw KeychainError.unexpectedStatus(addStatus)
    }

    private func copyExistingDataWithoutMigration(for key: String) -> Data? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else {
            return nil
        }
        return item as? Data
    }

    private func migrateAccessibilityIfNeeded(for key: String, data: Data) {
        let query = baseQuery(for: key)
        let attributes: [String: Any] = [
            kSecAttrAccessible as String: Self.defaultAccessibility
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess || updateStatus == errSecItemNotFound {
            return
        }

        let deleteStatus = SecItemDelete(query as CFDictionary)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            return
        }
        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = Self.defaultAccessibility
        if SecItemAdd(addQuery as CFDictionary, nil) != errSecSuccess {
            var restoreQuery = query
            restoreQuery[kSecValueData as String] = data
            _ = SecItemAdd(restoreQuery as CFDictionary, nil)
        }
    }
}

extension KeychainStoring {
    func saveCodable<T: Encodable>(_ value: T, for key: String) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        try saveData(data, for: key)
    }

    func loadCodable<T: Decodable>(_ type: T.Type, for key: String) throws -> T? {
        guard let data = try loadData(for: key) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }
}
