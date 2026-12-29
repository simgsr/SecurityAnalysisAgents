import Foundation
import Security

/// macOS Keychain storage for provider API keys.
///
/// The service name is app-specific. Accounts are the provider environment
/// variable names (for example `GOOGLE_API_KEY`), which makes the mapping
/// obvious and keeps provider keys separate.
enum KeychainStore {
    static let service = "com.simgsr.SecurityAnalysisAgents"

    static func read(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ value: String, account: String) -> Bool {
        saveResult(value, account: account) == errSecSuccess
    }

    /// Writes and reports the raw OSStatus so callers can explain a failure.
    static func saveResult(_ value: String, account: String) -> OSStatus {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        delete(account: account)
        guard !trimmed.isEmpty else { return errSecSuccess }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: trimmed.data(using: .utf8) ?? Data(),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        return SecItemAdd(query as CFDictionary, nil)
    }

    static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    static func errorMessage(for status: OSStatus) -> String {
        if let message = SecCopyErrorMessageString(status, nil) as String? {
            return "Keychain error \(status): \(message)"
        }
        return "Keychain error \(status)"
    }
}
