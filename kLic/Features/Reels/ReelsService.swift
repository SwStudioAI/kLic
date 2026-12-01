//
//  ReelsService.swift
//  kLic
//
//  Service for Reels API operations
//

import Foundation

@MainActor
final class ReelsService {
    static let shared = ReelsService()
    
    private let apiClient = APIClient.shared
    
    private init() {}
    
    // MARK: - Feed
    
    /// Fetch reels feed with pagination
    func fetchFeed(cursor: String? = nil, limit: Int = 5) async throws -> ReelsFeedResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        if let cursor = cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        
        let endpoint = APIEndpoint(
            path: "/api/v1/reels",
            queryItems: queryItems
        )
        
        // Get raw data for debugging
        let data = try await apiClient.requestData(endpoint)
        print("📺 [ReelsService] Raw feed response: \(String(data: data, encoding: .utf8) ?? "no data")")
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        let response = try decoder.decode(ReelsFeedResponse.self, from: data)
        
        // Log video info
        for (index, reel) in response.items.enumerated() {
            print("📺 [ReelsService] Reel \(index): playbackURL=\(reel.video.masterPlaylistUrl ?? "nil"), size=\(reel.video.width ?? 0)x\(reel.video.height ?? 0)")
        }
        
        return response
    }
    
    /// Fetch mock reels for testing (videos de prueba)
    func fetchMockReels() async throws -> ReelsFeedResponse {
        let endpoint = APIEndpoint(
            path: "/api/v1/reels/mock",
            method: .get,
            requiresAuth: false
        )
        
        return try await apiClient.request(endpoint)
    }
    
    // MARK: - User Reels
    
    /// Fetch reels for a specific user
    func fetchUserReels(userId: String, cursor: String? = nil, limit: Int = 20) async throws -> ReelsFeedResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        if let cursor = cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        
        let endpoint = APIEndpoint(
            path: "/api/v1/users/\(userId)/reels",
            queryItems: queryItems
        )
        
        return try await apiClient.request(endpoint)
    }
    
    /// Fetch reels for current user (my reels)
    func fetchMyReels(cursor: String? = nil, limit: Int = 20) async throws -> ReelsFeedResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        if let cursor = cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        
        let endpoint = APIEndpoint(
            path: "/api/v1/users/me/reels",
            queryItems: queryItems
        )
        
        return try await apiClient.request(endpoint)
    }
    
    /// Fetch saved reels for current user
    func fetchSavedReels(cursor: String? = nil, limit: Int = 20) async throws -> ReelsFeedResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        if let cursor = cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        
        let endpoint = APIEndpoint(
            path: "/api/v1/users/me/saved",
            queryItems: queryItems
        )
        
        return try await apiClient.request(endpoint)
    }
    
    // MARK: - Events
    
    /// Send a reel event (view_start, view_end, skip, replay, etc)
    func sendEvent(postId: String, event: ReelEventType, watchMs: Int, completionPercent: Int? = nil) async throws {
        let body = try apiClient.encode(ReelEventRequest(
            event: event,
            watchMs: watchMs,
            completionPercent: completionPercent
        ))
        
        let endpoint = APIEndpoint(
            path: "/api/v1/reels/\(postId)/events",
            method: .post,
            body: body
        )
        
        let _: ReelEventResponse = try await apiClient.request(endpoint)
    }
    
    // MARK: - Reactions
    
    /// Add a like reaction to a reel (post)
    func likeReel(postId: String) async throws {
        let body = try apiClient.encode(CreateReactionRequest(type: "like"))
        
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/reactions",
            method: .post,
            body: body
        )
        
        try await apiClient.requestVoid(endpoint)
    }
    
    /// Remove like from a reel (post)
    func unlikeReel(postId: String) async throws {
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/reactions/like",
            method: .delete
        )
        
        try await apiClient.requestVoid(endpoint)
    }
    
    /// Save/bookmark a reel
    func saveReel(postId: String) async throws {
        let body = try apiClient.encode(CreateReactionRequest(type: "save"))
        
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/reactions",
            method: .post,
            body: body
        )
        
        try await apiClient.requestVoid(endpoint)
    }
    
    /// Remove save/bookmark from a reel
    func unsaveReel(postId: String) async throws {
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/reactions/save",
            method: .delete
        )
        
        try await apiClient.requestVoid(endpoint)
    }
}
