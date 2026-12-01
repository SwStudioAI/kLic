//
//  TokenStore.swift
//  kLic
//
//  Secure token storage using Keychain
//

import Foundation
import Security

final class TokenStore {
    static let shared = TokenStore()
    
    private let service = "com.klic.app"
    private let accessTokenKey = "accessToken"
    private let refreshTokenKey = "refreshToken"
    private let userIdKey = "userId"
    
    private init() {}
    
    // MARK: - Public Properties
    
    var accessToken: String? {
        return read(key: accessTokenKey)
    }
    
    var refreshToken: String? {
        return read(key: refreshTokenKey)
    }
    
    var userId: String? {
        return read(key: userIdKey)
    }
    
    var isLoggedIn: Bool {
        return accessToken != nil && refreshToken != nil
    }
    
    // MARK: - Public Methods
    
    /// Save both tokens to Keychain
    func saveTokens(accessToken: String, refreshToken: String) {
        save(key: accessTokenKey, value: accessToken)
        save(key: refreshTokenKey, value: refreshToken)
    }
    
    /// Save user ID
    func saveUserId(_ userId: String) {
        save(key: userIdKey, value: userId)
    }
    
    /// Clear all tokens from Keychain
    func clearTokens() {
        delete(key: accessTokenKey)
        delete(key: refreshTokenKey)
        delete(key: userIdKey)
    }
    
    // MARK: - Private Keychain Operations
    
    private func save(key: String, value: String) {
        guard let data = value.data(using: .utf8) else { return }
        
        // Delete existing item first
        delete(key: key)
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        
        if status != errSecSuccess {
            // Log error without revealing sensitive data
            print("⚠️ TokenStore: Failed to save key '\(key)' - Status: \(status)")
        }
    }
    
    private func read(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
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
    
    private func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        
        SecItemDelete(query as CFDictionary)
    }
}
