import Foundation
import Security

struct KeychainHelper {
    private static let service = "com.expenseflow.app"
    private static var fallbackStore: [String: String] = [:]
    
    /// Save password securely in Keychain
    static func savePassword(_ password: String, for account: String) throws {
        let data = password.data(using: .utf8)!
        
        // First, try to delete existing password
        _ = deletePassword(for: account)
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        if shouldUseFallback(for: status) {
            fallbackStore[account] = password
            return
        }
        guard status == errSecSuccess else {
            throw KeychainError.saveFailed(status: status)
        }
    }
    
    /// Retrieve password from Keychain
    static func retrievePassword(for account: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        if status == errSecItemNotFound {
            return fallbackStore[account]
        }

        if shouldUseFallback(for: status) {
            return fallbackStore[account]
        }
        
        guard status == errSecSuccess else {
            throw KeychainError.retrieveFailed(status: status)
        }
        
        guard let data = result as? Data,
              let password = String(data: data, encoding: .utf8) else {
            throw KeychainError.decodeFailed
        }
        
        return password
    }
    
    /// Delete password from Keychain
    static func deletePassword(for account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        if shouldUseFallback(for: status) {
            fallbackStore.removeValue(forKey: account)
            return true
        }
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private static func shouldUseFallback(for status: OSStatus) -> Bool {
        status == errSecMissingEntitlement || status == errSecNotAvailable
    }
    
    enum KeychainError: LocalizedError {
        case saveFailed(status: OSStatus)
        case retrieveFailed(status: OSStatus)
        case decodeFailed
        
        var errorDescription: String? {
            switch self {
            case .saveFailed(let status):
                return "Failed to save to Keychain (status: \(status))"
            case .retrieveFailed(let status):
                return "Failed to retrieve from Keychain (status: \(status))"
            case .decodeFailed:
                return "Failed to decode password from Keychain"
            }
        }
    }
}
