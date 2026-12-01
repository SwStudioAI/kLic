//
//  APIClient.swift
//  kLic
//
//  Network layer with async/await and automatic token refresh
//

import Foundation

// MARK: - API Errors

enum APIError: Error, LocalizedError {
    case invalidURL
    case invalidResponse
    case httpError(statusCode: Int, data: Data?)
    case decodingError(Error)
    case networkError(Error)
    case unauthorized
    case tokenRefreshFailed
    case noData
    case conflict
    
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid URL"
        case .invalidResponse: return "Invalid response from server"
        case .httpError(let code, _): return "HTTP Error: \(code)"
        case .decodingError(let error): return "Decoding error: \(error.localizedDescription)"
        case .networkError(let error): return "Network error: \(error.localizedDescription)"
        case .unauthorized: return "Unauthorized"
        case .tokenRefreshFailed: return "Token refresh failed"
        case .noData: return "No data received"
        case .conflict: return "Resource already exists"
        }
    }
}

// MARK: - HTTP Method

enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
    case patch = "PATCH"
}

// MARK: - API Endpoint

struct APIEndpoint {
    let path: String
    let method: HTTPMethod
    let queryItems: [URLQueryItem]?
    let body: Data?
    let requiresAuth: Bool
    
    init(
        path: String,
        method: HTTPMethod = .get,
        queryItems: [URLQueryItem]? = nil,
        body: Data? = nil,
        requiresAuth: Bool = true
    ) {
        self.path = path
        self.method = method
        self.queryItems = queryItems
        self.body = body
        self.requiresAuth = requiresAuth
    }
}

// MARK: - API Client

@MainActor
final class APIClient {
    static let shared = APIClient()
    
    private let baseURL: String
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    
    // Token refresh state
    private var isRefreshing = false
    private var pendingRequests: [CheckedContinuation<Void, Never>] = []
    
    private init() {
        // TODO: Replace with actual base URL from configuration
        self.baseURL = "https://api.k-lic.com"
        
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)
        
        self.decoder = JSONDecoder()
        self.decoder.keyDecodingStrategy = .convertFromSnakeCase
        self.decoder.dateDecodingStrategy = .iso8601
        
        self.encoder = JSONEncoder()
        self.encoder.keyEncodingStrategy = .convertToSnakeCase
        self.encoder.dateEncodingStrategy = .iso8601
    }
    
    // MARK: - Public API
    
    /// Perform a request and decode the response
    func request<T: Decodable>(_ endpoint: APIEndpoint) async throws -> T {
        let data = try await performRequest(endpoint)
        
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decodingError(error)
        }
    }
    
    /// Perform a request without expecting a response body
    func requestVoid(_ endpoint: APIEndpoint) async throws {
        _ = try await performRequest(endpoint)
    }
    
    /// Perform a request and return raw data
    func requestData(_ endpoint: APIEndpoint) async throws -> Data {
        return try await performRequest(endpoint)
    }
    
    // MARK: - Private Methods
    
    private func performRequest(_ endpoint: APIEndpoint, isRetry: Bool = false) async throws -> Data {
        let request = try await buildRequest(for: endpoint)
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw APIError.invalidResponse
            }
            
            // Handle 401 Unauthorized
            if httpResponse.statusCode == 401 && endpoint.requiresAuth && !isRetry {
                // Try to refresh token
                try await refreshTokenIfNeeded()
                // Retry the request
                return try await performRequest(endpoint, isRetry: true)
            }
            
            // Check for successful status code
            guard (200...299).contains(httpResponse.statusCode) else {
                // Log error body for debugging
                if let errorBody = String(data: data, encoding: .utf8) {
                    print("❌ HTTP \(httpResponse.statusCode) Error: \(errorBody)")
                }
                
                // Handle 409 Conflict
                if httpResponse.statusCode == 409 {
                    throw APIError.conflict
                }
                
                throw APIError.httpError(statusCode: httpResponse.statusCode, data: data)
            }
            
            return data
            
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.networkError(error)
        }
    }
    
    private func buildRequest(for endpoint: APIEndpoint) async throws -> URLRequest {
        guard var components = URLComponents(string: baseURL + endpoint.path) else {
            throw APIError.invalidURL
        }
        
        if let queryItems = endpoint.queryItems {
            components.queryItems = queryItems
        }
        
        guard let url = components.url else {
            throw APIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        // Add authorization header if required
        if endpoint.requiresAuth {
            if let token = TokenStore.shared.accessToken {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
        }
        
        if let body = endpoint.body {
            request.httpBody = body
        }
        
        return request
    }
    
    // MARK: - Token Refresh
    
    private func refreshTokenIfNeeded() async throws {
        // If already refreshing, wait for it to complete
        if isRefreshing {
            await withCheckedContinuation { continuation in
                pendingRequests.append(continuation)
            }
            return
        }
        
        isRefreshing = true
        defer {
            isRefreshing = false
            // Resume all pending requests
            for continuation in pendingRequests {
                continuation.resume()
            }
            pendingRequests.removeAll()
        }
        
        guard let refreshToken = TokenStore.shared.refreshToken else {
            throw APIError.unauthorized
        }
        
        // Build refresh request
        let body = try encoder.encode(["refresh_token": refreshToken])
        let endpoint = APIEndpoint(
            path: "/api/v1/auth/refresh",
            method: .post,
            body: body,
            requiresAuth: false
        )
        
        do {
            let response: AuthTokenResponse = try await request(endpoint)
            TokenStore.shared.saveTokens(
                accessToken: response.accessToken,
                refreshToken: response.refreshToken
            )
        } catch {
            // Clear tokens on refresh failure
            TokenStore.shared.clearTokens()
            throw APIError.tokenRefreshFailed
        }
    }
}

// MARK: - Convenience Extensions

extension APIClient {
    /// Encode an Encodable object to JSON Data
    func encode<T: Encodable>(_ value: T) throws -> Data {
        return try encoder.encode(value)
    }
}

// MARK: - Auth Token Response

struct AuthTokenResponse: Codable {
    let accessToken: String
    let refreshToken: String
}


