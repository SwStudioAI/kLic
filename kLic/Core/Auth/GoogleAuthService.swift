//
//  GoogleAuthService.swift
//  kLic
//
//  Google Sign-In authentication service
//

import Foundation
import AuthenticationServices
import CryptoKit
import Combine

/// Google OAuth service using ASWebAuthenticationSession
/// No external SDK required - uses Apple's built-in authentication
@MainActor
final class GoogleAuthService: NSObject, ObservableObject {
    static let shared = GoogleAuthService()
    
    @Published private(set) var isAuthenticating = false
    
    private var authSession: ASWebAuthenticationSession?
    private var presentationAnchor: ASPresentationAnchor?
    
    private override init() {
        super.init()
    }
    
    // MARK: - Public Methods
    
    /// Start Google Sign-In flow
    func signIn() async throws -> GoogleAuthResult {
        isAuthenticating = true
        defer { isAuthenticating = false }
        
        // Generate PKCE code verifier and challenge
        let codeVerifier = generateCodeVerifier()
        let codeChallenge = generateCodeChallenge(from: codeVerifier)
        
        // Build authorization URL
        let authURL = buildAuthorizationURL(codeChallenge: codeChallenge)
        
        // Get authorization code
        let callbackURL = try await startAuthSession(url: authURL)
        
        // Extract authorization code from callback
        guard let code = extractAuthorizationCode(from: callbackURL) else {
            throw GoogleAuthError.invalidResponse
        }
        
        // Exchange code for tokens
        let tokens = try await exchangeCodeForTokens(code: code, codeVerifier: codeVerifier)
        
        // Get user info
        let userInfo = try await fetchUserInfo(accessToken: tokens.accessToken)
        
        return GoogleAuthResult(
            idToken: tokens.idToken,
            accessToken: tokens.accessToken,
            email: userInfo.email,
            name: userInfo.name,
            pictureURL: userInfo.picture
        )
    }
    
    /// Sign in with Google and authenticate with backend
    func signInAndAuthenticate() async throws {
        let result = try await signIn()
        
        // Send ID token to your backend for verification
        try await AuthService.shared.loginWithGoogle(idToken: result.idToken)
    }
    
    // MARK: - Private Methods
    
    private func buildAuthorizationURL(codeChallenge: String) -> URL {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        
        components.queryItems = [
            URLQueryItem(name: "client_id", value: AppConfig.Google.clientID),
            URLQueryItem(name: "redirect_uri", value: "\(AppConfig.Google.urlScheme):/oauth2callback"),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "select_account")
        ]
        
        return components.url!
    }
    
    private func startAuthSession(url: URL) async throws -> URL {
        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: AppConfig.Google.urlScheme
            ) { callbackURL, error in
                if let error = error {
                    if (error as NSError).code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        continuation.resume(throwing: GoogleAuthError.cancelled)
                    } else {
                        continuation.resume(throwing: GoogleAuthError.authenticationFailed(error))
                    }
                    return
                }
                
                guard let callbackURL = callbackURL else {
                    continuation.resume(throwing: GoogleAuthError.invalidResponse)
                    return
                }
                
                continuation.resume(returning: callbackURL)
            }
            
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            
            self.authSession = session
            
            DispatchQueue.main.async {
                session.start()
            }
        }
    }
    
    private func extractAuthorizationCode(from url: URL) -> String? {
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        return components?.queryItems?.first(where: { $0.name == "code" })?.value
    }
    
    private func exchangeCodeForTokens(code: String, codeVerifier: String) async throws -> GoogleTokens {
        let url = URL(string: "https://oauth2.googleapis.com/token")!
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        let body = [
            "client_id": AppConfig.Google.clientID,
            "code": code,
            "code_verifier": codeVerifier,
            "grant_type": "authorization_code",
            "redirect_uri": "\(AppConfig.Google.urlScheme):/oauth2callback"
        ]
        
        request.httpBody = body
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" }
            .joined(separator: "&")
            .data(using: .utf8)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw GoogleAuthError.tokenExchangeFailed
        }
        
        let tokenResponse = try JSONDecoder().decode(GoogleTokenResponse.self, from: data)
        
        return GoogleTokens(
            accessToken: tokenResponse.accessToken,
            idToken: tokenResponse.idToken,
            refreshToken: tokenResponse.refreshToken
        )
    }
    
    private func fetchUserInfo(accessToken: String) async throws -> GoogleUserInfo {
        let url = URL(string: "https://www.googleapis.com/oauth2/v2/userinfo")!
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw GoogleAuthError.userInfoFailed
        }
        
        return try JSONDecoder().decode(GoogleUserInfo.self, from: data)
    }
    
    // MARK: - PKCE Helpers
    
    private func generateCodeVerifier() -> String {
        var buffer = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, buffer.count, &buffer)
        return Data(buffer).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    
    private func generateCodeChallenge(from verifier: String) -> String {
        let data = Data(verifier.utf8)
        let hash = SHA256.hash(data: data)
        return Data(hash).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - ASWebAuthenticationPresentationContextProviding

extension GoogleAuthService: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else {
            return ASPresentationAnchor()
        }
        return window
    }
}

// MARK: - Models

struct GoogleAuthResult {
    let idToken: String
    let accessToken: String
    let email: String
    let name: String?
    let pictureURL: String?
}

struct GoogleTokens {
    let accessToken: String
    let idToken: String
    let refreshToken: String?
}

private struct GoogleTokenResponse: Decodable {
    let accessToken: String
    let idToken: String
    let refreshToken: String?
    let expiresIn: Int
    let tokenType: String
    
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case idToken = "id_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case tokenType = "token_type"
    }
}

private struct GoogleUserInfo: Decodable {
    let id: String
    let email: String
    let name: String?
    let picture: String?
    let verifiedEmail: Bool?
    
    enum CodingKeys: String, CodingKey {
        case id, email, name, picture
        case verifiedEmail = "verified_email"
    }
}

// MARK: - Errors

enum GoogleAuthError: LocalizedError {
    case cancelled
    case authenticationFailed(Error)
    case invalidResponse
    case tokenExchangeFailed
    case userInfoFailed
    
    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Sign in was cancelled"
        case .authenticationFailed(let error):
            return "Authentication failed: \(error.localizedDescription)"
        case .invalidResponse:
            return "Invalid response from Google"
        case .tokenExchangeFailed:
            return "Failed to exchange authorization code"
        case .userInfoFailed:
            return "Failed to fetch user information"
        }
    }
}
