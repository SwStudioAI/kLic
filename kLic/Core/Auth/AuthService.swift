//
//  AuthService.swift
//  kLic
//
//  Authentication service for login/logout operations
//

import Foundation
import Combine

// MARK: - Auth Models

struct LoginRequest: Encodable {
    let emailOrUsername: String
    let password: String
    
    enum CodingKeys: String, CodingKey {
        case emailOrUsername = "email_or_username"
        case password
    }
}

struct RegisterRequest: Encodable {
    let email: String
    let username: String
    let password: String
    let displayName: String
    
    enum CodingKeys: String, CodingKey {
        case email, username, password
        case displayName = "display_name"
    }
}

struct TokenResponse: Decodable {
    let accessToken: String
    let refreshToken: String
    let tokenType: String
}

struct RefreshRequest: Encodable {
    let refreshToken: String
    
    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

struct LogoutRequest: Encodable {
    let refreshToken: String
    
    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

// MARK: - Password Reset Models

struct PasswordResetRequestBody: Encodable {
    let email: String
}

struct PasswordResetConfirmBody: Encodable {
    let token: String
    let newPassword: String
    
    enum CodingKeys: String, CodingKey {
        case token
        case newPassword = "new_password"
    }
}

struct PasswordChangeBody: Encodable {
    let currentPassword: String
    let newPassword: String
    
    enum CodingKeys: String, CodingKey {
        case currentPassword = "current_password"
        case newPassword = "new_password"
    }
}

struct MessageResponse: Decodable {
    let message: String
    let success: Bool?
}

// MARK: - User Model

struct User: Codable, Identifiable {
    let id: String
    let username: String
    let email: String?
    let displayName: String
    let avatarUrl: String?
    let bio: String?
    let isPrivate: Bool
    let isVerified: Bool
    let createdAt: Date
    
    // Stats (optional, may come from profile endpoint)
    var followersCount: Int?
    var followingCount: Int?
    var postsCount: Int?
    var reelsCount: Int?
    var likesReceived: Int?
}

// MARK: - Auth Service

@MainActor
final class AuthService: ObservableObject {
    static let shared = AuthService()
    
    @Published private(set) var currentUser: User?
    @Published private(set) var isAuthenticated: Bool
    
    private let apiClient = APIClient.shared
    
    private init() {
        self.isAuthenticated = TokenStore.shared.isLoggedIn
    }
    
    // MARK: - Authentication
    
    /// Login with email/username and password
    func login(email: String, password: String) async throws {
        let body = try apiClient.encode(LoginRequest(emailOrUsername: email, password: password))
        
        let endpoint = APIEndpoint(
            path: "/api/v1/auth/login",
            method: .post,
            body: body,
            requiresAuth: false
        )
        
        let response: TokenResponse = try await apiClient.request(endpoint)
        
        // Save tokens securely
        TokenStore.shared.saveTokens(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken
        )
        
        // Fetch user profile
        try await fetchCurrentUser()
        
        isAuthenticated = true
    }
    
    /// Login with Google ID token
    func loginWithGoogle(idToken: String, displayName: String? = nil, avatarUrl: String? = nil) async throws {
        // API expects only id_token and provider (snake_case)
        struct SocialAuthRequest: Encodable {
            let idToken: String
            let provider: String
            
            enum CodingKeys: String, CodingKey {
                case idToken = "id_token"
                case provider
            }
        }
        
        print("🔐 Preparing Google login request to backend...")
        
        let request = SocialAuthRequest(idToken: idToken, provider: "google")
        let body = try JSONEncoder().encode(request)
        
        print("🔐 Request body: \(String(data: body, encoding: .utf8) ?? "")")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/auth/social/google",
            method: .post,
            body: body,
            requiresAuth: false
        )
        
        // Retry logic for server errors (500)
        var lastError: Error?
        for attempt in 1...3 {
            do {
                if attempt > 1 {
                    print("🔄 Retry attempt \(attempt)...")
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000) // Wait 1-3 seconds
                }
                
                let response: TokenResponse = try await apiClient.request(endpoint)
                print("✅ Backend returned tokens successfully")
                
                // Save tokens securely
                TokenStore.shared.saveTokens(
                    accessToken: response.accessToken,
                    refreshToken: response.refreshToken
                )
                
                // Fetch user profile
                try await fetchCurrentUser()
                
                isAuthenticated = true
                return // Success, exit the function
                
            } catch let error as APIError {
                lastError = error
                print("❌ API Error (attempt \(attempt)): \(error)")
                if case .httpError(let code, let data) = error {
                    if let data = data, let body = String(data: data, encoding: .utf8) {
                        print("❌ Error body: \(body)")
                    }
                    print("❌ HTTP Status: \(code)")
                    
                    // Only retry on 500 errors (server issues)
                    if code >= 500 && attempt < 3 {
                        continue
                    }
                }
                throw error
            } catch {
                lastError = error
                print("❌ Backend error: \(error)")
                throw error
            }
        }
        
        // If we get here, all retries failed
        if let lastError = lastError {
            throw lastError
        }
    }
    
    /// Login with Apple ID token
    func loginWithApple(idToken: String, authorizationCode: String? = nil) async throws {
        // API expects only id_token and provider (snake_case)
        struct SocialAuthRequest: Encodable {
            let idToken: String
            let provider: String
            
            enum CodingKeys: String, CodingKey {
                case idToken = "id_token"
                case provider
            }
        }
        
        print("🔐 Preparing Apple login request to backend...")
        
        let request = SocialAuthRequest(idToken: idToken, provider: "apple")
        let body = try JSONEncoder().encode(request)
        
        print("🔐 Request body: \(String(data: body, encoding: .utf8) ?? "")")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/auth/social/apple",
            method: .post,
            body: body,
            requiresAuth: false
        )
        
        do {
            let response: TokenResponse = try await apiClient.request(endpoint)
            print("✅ Backend returned tokens successfully")
            
            // Save tokens securely
            TokenStore.shared.saveTokens(
                accessToken: response.accessToken,
                refreshToken: response.refreshToken
            )
            
            // Fetch user profile
            try await fetchCurrentUser()
            
            isAuthenticated = true
        } catch let error as APIError {
            print("❌ API Error: \(error)")
            if case .httpError(let code, let data) = error {
                if let data = data, let body = String(data: data, encoding: .utf8) {
                    print("❌ Error body: \(body)")
                }
                print("❌ HTTP Status: \(code)")
            }
            throw error
        } catch {
            print("❌ Backend error: \(error)")
            throw error
        }
    }
    
    /// Logout and clear all tokens
    func logout() {
        Task {
            if let refreshToken = TokenStore.shared.refreshToken {
                let body = try? apiClient.encode(LogoutRequest(refreshToken: refreshToken))
                let endpoint = APIEndpoint(
                    path: "/api/v1/auth/logout",
                    method: .post,
                    body: body,
                    requiresAuth: false
                )
                try? await apiClient.requestVoid(endpoint)
            }
            
            TokenStore.shared.clearTokens()
            currentUser = nil
            isAuthenticated = false
        }
    }
    
    /// Fetch current user profile
    func fetchCurrentUser() async throws {
        let endpoint = APIEndpoint(path: "/api/v1/users/me")
        currentUser = try await apiClient.request(endpoint)
    }
    
    /// Register a new account
    func register(email: String, username: String, password: String, displayName: String? = nil) async throws {
        let body = try apiClient.encode(RegisterRequest(
            email: email,
            username: username,
            password: password,
            displayName: displayName ?? username
        ))
        
        let endpoint = APIEndpoint(
            path: "/api/v1/auth/register",
            method: .post,
            body: body,
            requiresAuth: false
        )
        
        try await apiClient.requestVoid(endpoint)
        
        // Now login with the new credentials
        try await login(email: email, password: password)
    }
    
    // MARK: - Password Reset
    
    /// Request password reset email
    func requestPasswordReset(email: String) async throws {
        let body = try apiClient.encode(PasswordResetRequestBody(email: email))
        
        let endpoint = APIEndpoint(
            path: "/api/v1/auth/password-reset/request",
            method: .post,
            body: body,
            requiresAuth: false
        )
        
        let _: MessageResponse = try await apiClient.request(endpoint)
    }
    
    /// Confirm password reset with token from email
    func confirmPasswordReset(token: String, newPassword: String) async throws {
        let body = try apiClient.encode(PasswordResetConfirmBody(
            token: token,
            newPassword: newPassword
        ))
        
        let endpoint = APIEndpoint(
            path: "/api/v1/auth/password-reset/confirm",
            method: .post,
            body: body,
            requiresAuth: false
        )
        
        let _: MessageResponse = try await apiClient.request(endpoint)
    }
    
    /// Change password (authenticated user)
    func changePassword(currentPassword: String, newPassword: String) async throws {
        let body = try apiClient.encode(PasswordChangeBody(
            currentPassword: currentPassword,
            newPassword: newPassword
        ))
        
        let endpoint = APIEndpoint(
            path: "/api/v1/auth/password/change",
            method: .post,
            body: body,
            requiresAuth: true
        )
        
        try await apiClient.requestVoid(endpoint)
    }
}
