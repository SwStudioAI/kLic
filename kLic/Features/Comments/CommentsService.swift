//
//  CommentsService.swift
//  kLic
//
//  Service for handling comments on posts/reels
//

import Foundation

@MainActor
final class CommentsService {
    static let shared = CommentsService()
    
    private let apiClient = APIClient.shared
    
    private init() {}
    
    // MARK: - Fetch Comments
    
    /// Fetch comments for a post
    func fetchComments(postId: String, cursor: String? = nil, limit: Int = 20) async throws -> CommentsResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        if let cursor = cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/comments",
            queryItems: queryItems,
            requiresAuth: true
        )
        
        print("💬 [CommentsService] Fetching comments for post: \(postId)")
        
        let data = try await apiClient.requestData(endpoint)
        print("💬 [CommentsService] Raw response: \(String(data: data, encoding: .utf8) ?? "no data")")
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        do {
            let response = try decoder.decode(CommentsResponse.self, from: data)
            print("💬 [CommentsService] Decoded \(response.items.count) comments")
            return response
        } catch {
            print("💬 [CommentsService] Decoding error: \(error)")
            throw error
        }
    }
    
    // MARK: - Create Comment
    
    /// Create a new comment on a post
    func createComment(postId: String, text: String, parentId: String? = nil) async throws -> CreateCommentResponse {
        let request = CreateCommentRequest(text: text, parentId: parentId)
        
        let encoder = JSONEncoder()
        let body = try encoder.encode(request)
        
        print("💬 [CommentsService] Creating comment on post: \(postId)")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/comments",
            method: .post,
            body: body,
            requiresAuth: true
        )
        
        let data = try await apiClient.requestData(endpoint)
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        let response = try decoder.decode(CreateCommentResponse.self, from: data)
        print("💬 [CommentsService] Comment created with ID: \(response.id)")
        
        return response
    }
    
    // MARK: - Delete Comment
    
    /// Delete a comment
    func deleteComment(postId: String, commentId: String) async throws {
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/comments/\(commentId)",
            method: .delete,
            requiresAuth: true
        )
        
        try await apiClient.requestVoid(endpoint)
        print("💬 [CommentsService] Comment deleted: \(commentId)")
    }
    
    // MARK: - Like Comment
    
    /// Like a comment
    func likeComment(postId: String, commentId: String) async throws {
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/comments/\(commentId)/like",
            method: .post,
            requiresAuth: true
        )
        
        try await apiClient.requestVoid(endpoint)
        print("💬 [CommentsService] Comment liked: \(commentId)")
    }
    
    /// Unlike a comment
    func unlikeComment(postId: String, commentId: String) async throws {
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/comments/\(commentId)/like",
            method: .delete,
            requiresAuth: true
        )
        
        try await apiClient.requestVoid(endpoint)
        print("💬 [CommentsService] Comment unliked: \(commentId)")
    }
    
    // MARK: - Fetch Replies
    
    /// Fetch replies for a comment
    func fetchReplies(postId: String, commentId: String, cursor: String? = nil, limit: Int = 10) async throws -> CommentsResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        if let cursor = cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        
        let endpoint = APIEndpoint(
            path: "/api/v1/posts/\(postId)/comments/\(commentId)/replies",
            queryItems: queryItems,
            requiresAuth: true
        )
        
        let data = try await apiClient.requestData(endpoint)
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        return try decoder.decode(CommentsResponse.self, from: data)
    }
}
