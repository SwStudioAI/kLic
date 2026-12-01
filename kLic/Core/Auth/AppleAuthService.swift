//
//  AppleAuthService.swift
//  kLic
//
//  Apple Sign-In authentication service
//

import Foundation
import AuthenticationServices
import Combine

/// Apple Sign-In service using AuthenticationServices framework
@MainActor
final class AppleAuthService: NSObject, ObservableObject {
    static let shared = AppleAuthService()
    
    @Published private(set) var isAuthenticating = false
    
    private var continuation: CheckedContinuation<AppleAuthResult, Error>?
    
    private override init() {
        super.init()
    }
    
    // MARK: - Public Methods
    
    /// Start Apple Sign-In flow
    func signIn() async throws -> AppleAuthResult {
        isAuthenticating = true
        defer { isAuthenticating = false }
        
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            
            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            request.requestedScopes = [.fullName, .email]
            
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }
    
    /// Sign in with Apple and authenticate with backend
    func signInAndAuthenticate() async throws {
        let result = try await signIn()
        
        // Send ID token to backend for verification
        try await AuthService.shared.loginWithApple(
            idToken: result.idToken,
            authorizationCode: result.authorizationCode
        )
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension AppleAuthService: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            continuation?.resume(throwing: AppleAuthError.invalidCredential)
            continuation = nil
            return
        }
        
        guard let idTokenData = credential.identityToken,
              let idToken = String(data: idTokenData, encoding: .utf8) else {
            continuation?.resume(throwing: AppleAuthError.missingIdToken)
            continuation = nil
            return
        }
        
        var authorizationCode: String?
        if let authCodeData = credential.authorizationCode {
            authorizationCode = String(data: authCodeData, encoding: .utf8)
        }
        
        let result = AppleAuthResult(
            idToken: idToken,
            authorizationCode: authorizationCode,
            userIdentifier: credential.user,
            email: credential.email,
            fullName: credential.fullName
        )
        
        continuation?.resume(returning: result)
        continuation = nil
    }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        if let authError = error as? ASAuthorizationError {
            switch authError.code {
            case .canceled:
                continuation?.resume(throwing: AppleAuthError.cancelled)
            case .failed:
                continuation?.resume(throwing: AppleAuthError.failed(error))
            case .invalidResponse:
                continuation?.resume(throwing: AppleAuthError.invalidResponse)
            case .notHandled:
                continuation?.resume(throwing: AppleAuthError.notHandled)
            case .unknown:
                continuation?.resume(throwing: AppleAuthError.unknown(error))
            case .notInteractive:
                continuation?.resume(throwing: AppleAuthError.notInteractive)
            @unknown default:
                continuation?.resume(throwing: AppleAuthError.unknown(error))
            }
        } else {
            continuation?.resume(throwing: AppleAuthError.unknown(error))
        }
        continuation = nil
    }
}

// MARK: - ASAuthorizationControllerPresentationContextProviding

extension AppleAuthService: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else {
            return ASPresentationAnchor()
        }
        return window
    }
}

// MARK: - Models

struct AppleAuthResult {
    let idToken: String
    let authorizationCode: String?
    let userIdentifier: String
    let email: String?
    let fullName: PersonNameComponents?
    
    var displayName: String? {
        guard let fullName = fullName else { return nil }
        var components: [String] = []
        if let givenName = fullName.givenName {
            components.append(givenName)
        }
        if let familyName = fullName.familyName {
            components.append(familyName)
        }
        return components.isEmpty ? nil : components.joined(separator: " ")
    }
}

// MARK: - Errors

enum AppleAuthError: LocalizedError {
    case cancelled
    case failed(Error)
    case invalidResponse
    case notHandled
    case notInteractive
    case unknown(Error)
    case invalidCredential
    case missingIdToken
    
    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Sign in was cancelled"
        case .failed(let error):
            return "Sign in failed: \(error.localizedDescription)"
        case .invalidResponse:
            return "Invalid response from Apple"
        case .notHandled:
            return "Sign in request was not handled"
        case .notInteractive:
            return "Sign in requires user interaction"
        case .unknown(let error):
            return "Unknown error: \(error.localizedDescription)"
        case .invalidCredential:
            return "Invalid credential received"
        case .missingIdToken:
            return "Missing identity token"
        }
    }
}
